import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'web_scan_stub.dart' if (dart.library.js_interop) 'web_scan.dart';

/// Экран камеры: сканирует штрихкод в реальном времени и возвращает его цифры.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  late final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
  );
  bool _done = false;

  @override
  void initState() {
    super.initState();
  }

  Future<void> _web() async {
    final v = await scanWeb();
    if (v != null && v.isNotEmpty && mounted && !_done) {
      _done = true;
      Navigator.of(context).pop(v);
    }
  }

  @override
  void dispose() {
    if (!kIsWeb) _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) {
        _done = true;
        Navigator.of(context).pop(v);
        return;
      }
    }
  }

  Future<void> _manual() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ввести цифры вручную'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(hintText: 'Цифры под штрихкодом'),
          onSubmitted: (t) => Navigator.pop(ctx, t),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Готово')),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty && mounted && !_done) {
      _done = true;
      Navigator.of(context).pop(v.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Наведите на штрихкод'),
        actions: [
          if (!kIsWeb)
          IconButton(
            tooltip: 'Фонарик',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (kIsWeb)
            Center(child: FilledButton(onPressed: _web, child: const Text('Открыть камеру')))
          else
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error, child) => Align(
                alignment: const Alignment(0, -0.6),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Ошибка камеры: ${error.errorCode.name}\n${error.errorDetails?.message ?? ''}', textAlign: TextAlign.center),
                ),
              ),
            ),
          if (!kIsWeb) Center(
            child: Container(
              width: 280,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: FilledButton.tonal(
                onPressed: _manual,
                child: const Text('Ввести вручную'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
