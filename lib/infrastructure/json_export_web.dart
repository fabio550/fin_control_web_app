import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, JSAny options);
}

@JS('URL.createObjectURL')
external String _createObjectURL(_Blob blob);

@JS('URL.revokeObjectURL')
external void _revokeObjectURL(String url);

@JS('document.createElement')
external JSObject _createElement(JSString tag);

@JS('document.body.appendChild')
external JSObject _appendChild(JSObject node);

extension type _Anchor(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
  external void remove();
}

void downloadJsonExport(String filename, String content) {
  final bytes = Uint8List.fromList(utf8.encode(content));
  final blob = _Blob(
    <JSAny>[bytes.toJS].toJS,
    {'type': 'application/json;charset=utf-8'}.jsify()!,
  );
  final url = _createObjectURL(blob);
  try {
    final anchor = _Anchor(_createElement('a'.toJS));
    anchor.href = url;
    anchor.download = filename;
    _appendChild(anchor);
    anchor.click();
    anchor.remove();
  } finally {
    // Keep the object URL alive until the browser has started the download.
    Future<void>.delayed(
      const Duration(seconds: 1),
      () => _revokeObjectURL(url),
    );
  }
}
