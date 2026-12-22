import 'dart:js_interop';

@JS('skladScan')
external JSPromise<JSString?> _scan();

Future<String?> scanWeb() async => (await _scan().toDart)?.toDart;
