import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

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

/// Baixa bytes arbitrários como arquivo no navegador (§20).
void downloadBytes(String filename, Uint8List bytes, String mimeType) {
  final blob = _Blob(
    <JSAny>[bytes.toJS].toJS,
    {'type': mimeType}.jsify()!,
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
    Future<void>.delayed(
      const Duration(seconds: 1),
      () => _revokeObjectURL(url),
    );
  }
}

/// Rasteriza um `RepaintBoundary` em PNG (§20 — exportação de imagem).
Future<Uint8List> captureWidgetPng(
  GlobalKey key, {
  double pixelRatio = 2,
}) async {
  final renderObject = key.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) {
    throw StateError('O widget precisa estar dentro de um RepaintBoundary.');
  }
  final image = await renderObject.toImage(pixelRatio: pixelRatio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Não foi possível rasterizar a imagem.');
    }
    return byteData.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
