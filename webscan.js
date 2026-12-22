window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;display:flex;flex-direction:column;align-items:center;justify-content:center';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video>' +
    '<div style="position:absolute;top:50%;left:20%;width:60%;height:130px;transform:translateY(-50%);border:3px solid #00e676;border-radius:12px;box-shadow:0 0 0 9999px rgba(0,0,0,0.45);pointer-events:none"></div>' +
    '<button style="position:absolute;bottom:40px;left:20%;width:60%;padding:16px;font-size:18px;border-radius:16px;border:0;background:#fff;color:#000;font-weight:bold">Закрыть</button>';
  document.body.appendChild(box);

  const video = box.querySelector('video');
  const status = document.createElement('div');
  status.style.cssText = 'position:absolute;top:60px;width:90%;text-align:center;color:#fff;font:16px sans-serif;background:rgba(0,0,0,0.75);padding:10px;border-radius:10px';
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
        facingMode: 'environment',
        width: { ideal: 1920 },
        height: { ideal: 1080 }
      },
      audio: false
    });
    if (!open) return stream.getTracks().forEach((t) => t.stop());

    video.srcObject = stream;
    await video.play();

    status.textContent = 'Загружаю распознавание…';
    if (!window.ZXing) {
      await new Promise((ok, fail) => {
        const s = document.createElement('script');
        s.src = ['https:/', 'unpkg.com', '@zxing', 'library@0.21.3', 'umd', 'index.min.js'].join('/');
        s.onload = ok;
        s.onerror = () => fail(new Error('Не удалось загрузить ZXing'));
        document.head.appendChild(s);
      });
    }

    const hints = new Map();
    hints.set(window.ZXing.DecodeHintType.TRY_HARDER, true);
    const reader = new window.ZXing.BrowserMultiFormatReader(hints);

    status.textContent = 'Поместите штрихкод строго в зелёную рамку';
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d', { willReadFrequently: true });

    while (open) {
      if (video.readyState >= 2 && video.videoWidth > 0) {
        const vw = video.videoWidth;
        const vh = video.videoHeight;

        // Вырезаем небольшой центральный участок (50% ширины и 30% высоты)
        // Это работает как 2-кратный оптический зум для этикеток 2x1.8 см
        const cropW = Math.round(vw * 0.5);
        const cropH = Math.round(vh * 0.3);
        const sx = Math.round((vw - cropW) / 2);
        const sy = Math.round((vh - cropH) / 2);

        canvas.width = cropW;
        canvas.height = cropH;
        // Повышаем контрастность чёрно-белых полосок для лучшего чтения
        ctx.filter = 'contrast(1.4) grayscale(1)';
        ctx.drawImage(video, sx, sy, cropW, cropH, 0, 0, cropW, cropH);

        try {
          const result = reader.decodeFromCanvas(canvas);
          if (result && result.getText()) {
            return finish(result.getText());
          }
        } catch (_) {}
      }
      await new Promise((r) => setTimeout(r, 250));
    }
  } catch (e) {
    alert('Ошибка камеры: ' + e.message);
    finish(null);
  }
});
