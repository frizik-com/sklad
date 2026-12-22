window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;display:flex;flex-direction:column;align-items:center;justify-content:center';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video>' +
    '<div style="position:absolute;top:50%;left:15%;width:70%;height:150px;transform:translateY(-50%);border:2px solid #00e676;border-radius:12px;pointer-events:none"></div>' +
    '<button style="position:absolute;bottom:40px;left:20%;width:60%;padding:16px;font-size:18px;border-radius:16px;border:0;background:#fff;color:#000;font-weight:bold">Закрыть</button>';
  document.body.appendChild(box);

  const video = box.querySelector('video');
  const status = document.createElement('div');
  status.style.cssText = 'position:absolute;top:60px;width:90%;text-align:center;color:#fff;font:16px sans-serif;background:rgba(0,0,0,0.7);padding:10px;border-radius:10px';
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
      video: {
        facingMode: { ideal: 'environment' },
        width: { ideal: 1920 },
        height: { ideal: 1080 }
      },
      audio: false
    });
    if (!open) return stream.getTracks().forEach((t) => t.stop());

    // Включаем 2x зум (для мелких этикеток 2x1.8 см) и автофокус
    const track = stream.getVideoTracks()[0];
    const caps = track.getCapabilities ? track.getCapabilities() : {};
    const adv = [];
    if (caps.focusMode && caps.focusMode.includes('continuous')) adv.push({ focusMode: 'continuous' });
    if (caps.zoom) {
      const targetZoom = Math.min(2.2, caps.zoom.max || 1);
      if (targetZoom > 1) adv.push({ zoom: targetZoom });
    }
    if (adv.length) {
      try { await track.applyConstraints({ advanced: adv }); } catch (_) {}
    }

    video.srcObject = stream;
    await video.play();

    status.textContent = 'Загружаю распознавание…';
    let DetectorClass = window.BarcodeDetector;
    if (!DetectorClass) {
      if (!window.BarcodeDetectionAPI) {
        await new Promise((ok, fail) => {
          const s = document.createElement('script');
          const host = ['https:/', 'cdn.jsdelivr.net', 'npm', 'barcode-detector@2.2.11', 'dist', 'iife', 'pure.js'].join('/');
          s.src = host;
          s.onload = ok;
          s.onerror = () => fail(new Error('Не удалось загрузить библиотеку сканера'));
          document.head.appendChild(s);
        });
      }
      DetectorClass = window.BarcodeDetectionAPI.BarcodeDetector;
    }

    const detector = new DetectorClass();

    status.textContent = 'Держите этикетку в 15 см от камеры';
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d', { willReadFrequently: true });

    while (open) {
      if (video.readyState >= 2 && video.videoWidth > 0) {
        const vw = video.videoWidth;
        const vh = video.videoHeight;
        // Вырезаем центральную область 60%x40% в полном разрешении для мелких этикеток
        const cropW = Math.round(vw * 0.65);
        const cropH = Math.round(vh * 0.4);
        const sx = Math.round((vw - cropW) / 2);
        const sy = Math.round((vh - cropH) / 2);

        canvas.width = cropW;
        canvas.height = cropH;
        ctx.drawImage(video, sx, sy, cropW, cropH, 0, 0, cropW, cropH);

        try {
          const found = await detector.detect(canvas);
          if (found && found.length > 0 && found[0].rawValue) {
            return finish(found[0].rawValue);
          }
        } catch (_) {}
      }
      await new Promise((r) => setTimeout(r, 300));
    }
  } catch (e) {
    alert('Ошибка камеры: ' + e.message);
    finish(null);
  }
});
