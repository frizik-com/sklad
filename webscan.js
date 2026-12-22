window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;display:flex;flex-direction:column;align-items:center;justify-content:center';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video>' +
    '<div style="position:absolute;top:50%;left:10%;width:80%;height:140px;transform:translateY(-50%);border:2px solid #00e676;border-radius:12px;pointer-events:none"></div>' +
    '<button style="position:absolute;bottom:40px;left:20%;width:60%;padding:16px;font-size:18px;border-radius:16px;border:0;background:#fff;color:#000;font-weight:bold">Закрыть</button>';
  document.body.appendChild(box);

  const video = box.querySelector('video');
  const status = document.createElement('div');
  status.style.cssText = 'position:absolute;top:60px;width:90%;text-align:center;color:#fff;font:16px sans-serif;background:rgba(0,0,0,0.6);padding:8px;border-radius:8px';
  status.textContent = 'Запрашиваю камеру…';
  box.appendChild(status);

  let stream, open = true;
  const finish = (v) => {
    if (!open) return;
    open = false;
    stream?.getTracks().forEach((t) => t.stop());
    box.remove();
    done(v);
  };
  box.querySelector('button').onclick = () => finish(null);

  try {
    stream = await navigator.mediaDevices.getUserMedia({
      video: { facingMode: 'environment', width: { ideal: 640 }, height: { ideal: 480 } },
      audio: false
    });
    if (!open) return stream.getTracks().forEach((t) => t.stop());
    video.srcObject = stream;
    await video.play();

    status.textContent = 'Загружаю сканер…';
    let DetectorClass = window.BarcodeDetector;
    if (!DetectorClass) {
      if (!window.BarcodeDetectionAPI) {
        await new Promise((ok, fail) => {
          const s = document.createElement('script');
          s.src = 'https://cdn.jsdelivr.net/npm/barcode-detector@2.2.11/dist/iife/pure.js';
          s.onload = ok;
          s.onerror = () => fail(new Error('Не удалось загрузить библиотеку сканера'));
          document.head.appendChild(s);
        });
      }
      DetectorClass = window.BarcodeDetectionAPI.BarcodeDetector;
    }

    const detector = new DetectorClass({
      formats: ['ean_13', 'ean_8', 'code_128', 'qr_code', 'upc_a']
    });

    status.textContent = 'Наведите рамку на штрихкод';
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d', { willReadFrequently: true });

    while (open) {
      if (video.readyState >= 2 && video.videoWidth > 0) {
        const vw = video.videoWidth;
        const vh = video.videoHeight;
        const targetW = 480;
        const scale = targetW / vw;
        canvas.width = targetW;
        canvas.height = Math.round(vh * scale * 0.4);

        ctx.drawImage(video, 0, vh * 0.3, vw, vh * 0.4, 0, 0, canvas.width, canvas.height);
        try {
          const found = await detector.detect(canvas);
          if (found && found.length > 0) {
            return finish(found[0].rawValue);
          }
        } catch (_) {}
      }
      await new Promise((r) => setTimeout(r, 400));
    }
  } catch (e) {
    alert('Ошибка камеры: ' + e.message);
    finish(null);
  }
});
