// Сканер штрихкодов для веб-версии.
// Читает с видео сам, а если не получается, можно сфоткать код в рамке
// или сделать снимок обычной камерой телефона.
(() => {
  const ZXING_URLS = [
    'https://unpkg.com/@zxing/library@0.21.3/umd/index.min.js',
    'https://cdn.jsdelivr.net/npm/@zxing/library@0.21.3/umd/index.min.js',
  ];

  let zxingPromise;
  const loadScript = (src) => new Promise((ok, fail) => {
    const s = document.createElement('script');
    s.src = src;
    s.onload = ok;
    s.onerror = () => { s.remove(); fail(new Error('Не удалось загрузить распознавание, проверьте интернет')); };
    document.head.appendChild(s);
  });
  const loadZXing = () => {
    if (window.ZXing) return Promise.resolve();
    zxingPromise ??= loadScript(ZXING_URLS[0])
      .catch(() => loadScript(ZXING_URLS[1]))
      .catch((e) => { zxingPromise = null; throw e; });
    return zxingPromise;
  };

  // Встроенный в браузер распознаватель (есть в Chrome на Android), он быстрее и цепче.
  const nativeDetector = async () => {
    try {
      if (!window.BarcodeDetector) return null;
      const want = ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_128', 'code_39', 'itf', 'qr_code'];
      const have = await window.BarcodeDetector.getSupportedFormats();
      const formats = want.filter((f) => have.includes(f));
      return formats.length ? new window.BarcodeDetector({ formats }) : null;
    } catch (_) { return null; }
  };

  const zxingDecode = (canvas, binarizer) => {
    const Z = window.ZXing;
    const F = Z.BarcodeFormat;
    const hints = new Map([
      [Z.DecodeHintType.TRY_HARDER, true],
      [Z.DecodeHintType.POSSIBLE_FORMATS,
        [F.EAN_13, F.EAN_8, F.UPC_A, F.UPC_E, F.CODE_128, F.CODE_39, F.ITF, F.QR_CODE]],
    ]);
    try {
      const source = new Z.HTMLCanvasElementLuminanceSource(canvas);
      const bitmap = new Z.BinaryBitmap(new Z[binarizer](source));
      return new Z.MultiFormatReader().decode(bitmap, hints).getText() || null;
    } catch (_) { return null; }
  };

  // Вырезает область [x, y, w, h] из источника, при необходимости уменьшает и поворачивает.
  const render = (src, [x, y, w, h], maxSide, angle) => {
    const k = Math.min(maxSide / Math.max(w, h), 2);
    const dw = Math.max(1, Math.round(w * k));
    const dh = Math.max(1, Math.round(h * k));
    const rad = angle * Math.PI / 180;
    const cos = Math.abs(Math.cos(rad));
    const sin = Math.abs(Math.sin(rad));
    const c = document.createElement('canvas');
    c.width = Math.ceil(dw * cos + dh * sin);
    c.height = Math.ceil(dw * sin + dh * cos);
    const g = c.getContext('2d', { willReadFrequently: true });
    g.fillStyle = '#fff';
    g.fillRect(0, 0, c.width, c.height);
    g.translate(c.width / 2, c.height / 2);
    g.rotate(rad);
    g.drawImage(src, x, y, w, h, -dw / 2, -dh / 2, dw, dh);
    return c;
  };

  // Тщательный разбор снимка: разные участки, размеры и наклоны.
  const decodeStill = async (src, detector, alive) => {
    const W = src.width;
    const H = src.height;
    if (detector) {
      try {
        const found = await detector.detect(src);
        if (found.length && found[0].rawValue) return found[0].rawValue;
      } catch (_) {}
    }
    await loadZXing();
    for (const angle of [0, 90, -8, 8, -16, 16]) {
      for (const part of [1, 0.75, 0.5, 0.35]) {
        const area = [W * (1 - part) / 2, H * (1 - part) / 2, W * part, H * part];
        for (const size of [1200, 800, 1800]) {
          if (!alive()) return null;
          const c = render(src, area, size, angle);
          const text = zxingDecode(c, 'HybridBinarizer') || zxingDecode(c, 'GlobalHistogramBinarizer');
          if (text) return text;
          await new Promise((r) => setTimeout(r, 0)); // не подвешиваем экран
        }
      }
    }
    return null;
  };

  window.skladScan = () => new Promise((done) => {
    const box = document.createElement('div');
    box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;overflow:hidden;font-family:sans-serif';
    const btn = 'display:block;width:100%;padding:15px;margin-top:10px;font-size:17px;font-weight:bold;border:0;border-radius:16px;';
    box.innerHTML =
      '<video playsinline muted autoplay style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover"></video>' +
      '<div data-frame style="position:absolute;top:42%;left:7%;width:86%;height:200px;transform:translateY(-50%);border:3px solid #00e676;border-radius:12px;box-shadow:0 0 0 9999px rgba(0,0,0,0.45);pointer-events:none;overflow:hidden"></div>' +
      '<div data-status style="position:absolute;top:24px;left:5%;width:90%;box-sizing:border-box;text-align:center;color:#fff;font-size:16px;background:rgba(0,0,0,0.75);padding:10px;border-radius:10px">Запрашиваю камеру…</div>' +
      '<div style="position:absolute;bottom:24px;left:10%;width:80%">' +
        '<button data-shot style="' + btn + 'background:#00e676;color:#000">📸 Сфоткать в рамке</button>' +
        '<button data-file style="' + btn + 'background:#fff;color:#000">Снять камерой телефона</button>' +
        '<button data-close style="' + btn + 'background:#333;color:#fff">Закрыть</button>' +
      '</div>' +
      '<input data-input type="file" accept="image/*" capture="environment" style="display:none">';
    document.body.appendChild(box);

    const q = (s) => box.querySelector(s);
    const video = q('video');
    const frame = q('[data-frame]');
    const status = q('[data-status]');
    const shot = q('[data-shot]');
    const input = q('[data-input]');
    const say = (t) => { status.textContent = t; };
    const LIVE_HINT = 'Наведите штрихкод в рамку. Не читается? Нажмите «Сфоткать»';

    let stream;
    let detector = null;
    let open = true;
    let photo = false; // показан снимок или идёт разбор фото
    let job = 0;

    const finish = (v) => {
      if (!open) return;
      open = false;
      stream?.getTracks().forEach((t) => t.stop());
      box.remove();
      done(v);
    };

    // Участок видео, который на экране находится внутри рамки (с учётом object-fit: cover).
    const frameArea = (margin) => {
      const v = video.getBoundingClientRect();
      const f = frame.getBoundingClientRect();
      const vw = video.videoWidth;
      const vh = video.videoHeight;
      const k = Math.max(v.width / vw, v.height / vh);
      const mx = f.width * margin;
      const my = f.height * margin;
      const x = Math.max(0, (f.left - v.left - mx + (vw * k - v.width) / 2) / k);
      const y = Math.max(0, (f.top - v.top - my + (vh * k - v.height) / 2) / k);
      return [x, y, Math.min(vw - x, (f.width + 2 * mx) / k), Math.min(vh - y, (f.height + 2 * my) / k)];
    };

    const resume = () => {
      job++;
      photo = false;
      frame.innerHTML = '';
      shot.textContent = '📸 Сфоткать в рамке';
      if (stream) { video.play().catch(() => {}); say(LIVE_HINT); }
    };

    const recognize = async (canvas) => {
      const mine = ++job;
      photo = true;
      say('Читаю снимок…');
      try {
        const text = await decodeStill(canvas, detector, () => open && job === mine);
        if (!open || job !== mine) return;
        if (text) return finish(text);
        say('Не прочитался. Держите ровно, без бликов, код целиком, и переснимите');
      } catch (e) {
        if (job === mine) say(e.message);
      }
    };

    shot.onclick = () => {
      if (photo) return resume();
      if (!stream || !video.videoWidth) return say('Камера не готова. Нажмите «Снять камерой телефона»');
      const [x, y, w, h] = frameArea(0.08);
      const c = render(video, [x, y, w, h], Math.max(w, h), 0);
      video.pause();
      // Показываем сделанный снимок прямо в рамке.
      const preview = render(c, [0, 0, c.width, c.height], 900, 0);
      preview.style.cssText = 'width:100%;height:100%;object-fit:cover';
      frame.appendChild(preview);
      shot.textContent = '↻ Переснять';
      recognize(c);
    };

    q('[data-file]').onclick = () => { input.value = ''; input.click(); };
    input.onchange = async () => {
      const file = input.files && input.files[0];
      if (!file) return;
      resume();
      photo = true;
      shot.textContent = '↻ Переснять';
      say('Открываю фото…');
      const url = URL.createObjectURL(file);
      try {
        const img = new Image();
        img.src = url;
        await img.decode();
        const c = render(img, [0, 0, img.naturalWidth, img.naturalHeight],
          Math.min(2400, Math.max(img.naturalWidth, img.naturalHeight)), 0);
        const preview = render(c, [0, 0, c.width, c.height], 900, 0);
        preview.style.cssText = 'width:100%;height:100%;object-fit:contain;background:#000';
        frame.appendChild(preview);
        await recognize(c);
      } catch (_) {
        say('Не удалось открыть фото, попробуйте ещё раз');
      } finally {
        URL.revokeObjectURL(url);
      }
    };
    q('[data-close]').onclick = () => finish(null);

    const live = async () => {
      let last = null;
      let turn = 0;
      while (open) {
        if (!photo && video.readyState >= 2 && video.videoWidth > 0) {
          const c = render(video, frameArea(0.08), 1280, 0);
          let text = null;
          if (detector) {
            try { text = (await detector.detect(c))[0]?.rawValue || null; } catch (_) {}
          }
          if (!text && window.ZXing) {
            text = zxingDecode(c, turn++ % 2 ? 'GlobalHistogramBinarizer' : 'HybridBinarizer');
          }
          if (!open) return;
          // Два одинаковых чтения подряд, чтобы не записать неверные цифры.
          if (text && !photo) {
            if (text === last) return finish(text);
            last = text;
          }
        }
        await new Promise((r) => setTimeout(r, 150));
      }
    };

    (async () => {
      detector = await nativeDetector();
      loadZXing().catch((e) => { if (!detector) say(e.message); });
      try {
        stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: { ideal: 'environment' }, width: { ideal: 1920 }, height: { ideal: 1080 } },
          audio: false,
        });
        if (!open) return stream.getTracks().forEach((t) => t.stop());
        // Постоянная автофокусировка там, где телефон это позволяет.
        stream.getVideoTracks()[0].applyConstraints({ advanced: [{ focusMode: 'continuous' }] }).catch(() => {});
        video.srcObject = stream;
        await video.play();
        if (!photo) say(LIVE_HINT);
        live();
      } catch (e) {
        stream?.getTracks().forEach((t) => t.stop());
        stream = null;
        say('Камера недоступна (' + e.name + '). Нажмите «Снять камерой телефона»');
      }
    })();
  });
})();
