import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Baixa bytes como arquivo — disponível apenas no navegador (§20).
void downloadBytes(String filename, Uint8List bytes, String mimeType) {
  throw UnsupportedError('O download está disponível no navegador.');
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
