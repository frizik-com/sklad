window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;display:flex;flex-direction:column;align-items:center;justify-content:center';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video>' +
    '<div style="position:absolute;top:50%;left:8%;width:84%;height:160px;transform:translateY(-50%);border:2px solid #00e676;border-radius:12px;pointer-events:none"></div>' +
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
      video: {
        facingMode: { ideal: 'environment' },
        width: { ideal: 1280 },
        height: { ideal: 720 }
      },
      audio: false
    });
    if (!open) return stream.getTracks().forEach((t) => t.stop());

    // Включаем непрерывный автофокус, если браузер поддерживает
    const track = stream.getVideoTracks()[0];
    const caps = track.getCapabilities ? track.getCapabilities() : {};
    if (caps.focusMode && caps.focusMode.includes('continuous')) {
      try { await track.applyConstraints({ advanced: [{ focusMode: 'continuous' }] }); } catch (_) {}
    }

    video.srcObject = stream;
    await video.play();

    status.textContent = 'Загружаю сканер…';
    let DetectorClass = window.BarcodeDetector;
    if (!DetectorClass) {
      if (!window.BarcodeDetectionAPI) {
        await new Promise((ok, fail) => {
          const s = document.createElement('script');
          s.src = 'https://jsdelivr.net';
          s.onload = ok;
          s.onerror = () => fail(new Error('Не удалось загрузить библиотеку сканера'));
          document.head.appendChild(s);
        });
      }
      DetectorClass = window.BarcodeDetectionAPI.BarcodeDetector;
    }

    // Не ограничиваем форматы слишком жёстко, чтобы читались все товарные коды
    const detector = new DetectorClass();

    status.textContent = 'Наведите на штрихкод (держите в 15–20 см)';
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d', { willReadFrequently: true });

    while (open) {
      if (video.readyState >= 2 && video.videoWidth > 0) {
        const vw = video.videoWidth;
        const vh = video.videoHeight;
        // Вырезаем центральную область БЕЗ уменьшения (1:1), чтобы полоски штрихкода оставались чёткими
        const cropW = Math.min(vw, 900);
        const cropH = Math.min(Math.round(vh * 0.45), 400);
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
