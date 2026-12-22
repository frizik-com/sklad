window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video><button style="position:absolute;bottom:40px;left:20%;width:60%;padding:16px;font-size:18px;border-radius:16px;border:0">Закрыть</button>';
  document.body.appendChild(box);
  const video = box.querySelector('video');
  const status = document.createElement('div');
  status.style.cssText = 'position:absolute;top:60px;width:100%;text-align:center;color:#fff;font:16px sans-serif';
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
    stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment', width: { ideal: 1280 }, height: { ideal: 720 } } });
    if (!open) return stream.getTracks().forEach((t) => t.stop());
    video.srcObject = stream;
    await video.play();
    status.textContent = 'Загружаю распознавание…';
    if (!window.BarcodeDetectionAPI) await new Promise((ok, fail) => {
      const s = document.createElement('script');
      s.src = 'https://cdn.jsdelivr.net/npm/barcode-detector@2.2.11/dist/iife/pure.js';
      s.onload = ok;
      s.onerror = () => fail(new Error('нет связи с jsDelivr'));
      document.head.appendChild(s);
    });
    status.textContent = 'Наведите на штрихкод';
    const canvas = document.createElement('canvas');
    const detector = new BarcodeDetectionAPI.BarcodeDetector({ formats: ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_128', 'code_39', 'qr_code'] });
    while (open) {
      const w = video.videoWidth, h = video.videoHeight;
      canvas.width = w * 0.8;
      canvas.height = h * 0.5;
      canvas.getContext('2d').drawImage(video, w * 0.1, h * 0.25, canvas.width, canvas.height, 0, 0, canvas.width, canvas.height);
      const found = await detector.detect(canvas);
      if (found.length) return finish(found[0].rawValue);
      await new Promise((r) => setTimeout(r, 350));
    }
  } catch (e) {
    alert('Не удалось запустить сканер: ' + e.message);
    finish(null);
  }
});
