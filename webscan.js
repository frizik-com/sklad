window.skladScan = () => new Promise(async (done) => {
  const box = document.createElement('div');
  box.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000';
  box.innerHTML = '<video playsinline muted autoplay style="width:100%;height:100%;object-fit:cover"></video><button style="position:absolute;bottom:40px;left:20%;width:60%;padding:16px;font-size:18px;border-radius:16px;border:0">Закрыть</button>';
  document.body.appendChild(box);
  const video = box.querySelector('video');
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
    stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment', width: { ideal: 1920 }, height: { ideal: 1080 } } });
    if (!open) return stream.getTracks().forEach((t) => t.stop());
    video.srcObject = stream;
    await video.play();
    const detector = new BarcodeDetectionAPI.BarcodeDetector({ formats: ['ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_128', 'code_39', 'qr_code'] });
    while (open) {
      const found = await detector.detect(video);
      if (found.length) return finish(found[0].rawValue);
      await new Promise((r) => setTimeout(r, 150));
    }
  } catch (e) {
    alert('Не удалось запустить сканер: ' + e.message);
    finish(null);
  }
});
