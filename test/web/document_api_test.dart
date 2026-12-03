@TestOn('browser')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:fin_control_web_app/application/document_extraction.dart';
import 'package:fin_control_web_app/infrastructure/document_api_web.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List pdfFixture() {
  const content =
      'BT /F1 12 Tf 50 750 Td (14/11/2026 Compra no mercado -R\$ 25,90) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${content.length} >>\nstream\n$content\nendstream',
  ];
  var pdf = '%PDF-1.4\n';
  final offsets = <int>[0];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(pdf.length);
    pdf += '${i + 1} 0 obj\n${objects[i]}\nendobj\n';
  }
  final xref = pdf.length;
  pdf += 'xref\n0 ${objects.length + 1}\n0000000000 65535 f \n';
  for (final offset in offsets.skip(1)) {
    pdf += '${offset.toString().padLeft(10, '0')} 00000 n \n';
  }
  pdf +=
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF';
  return Uint8List.fromList(ascii.encode(pdf));
}

void main() {
  test(
    'Browser sends document bytes to local OCR and parses review response',
    () async {
      final result = await extractDocument(
        SelectedImportFile(name: 'fixture.pdf', bytes: pdfFixture()),
        'statement',
      );
      expect(result.ocrPages, 0);
      expect(result.fileHash.length, 64);
      expect(result.lines, hasLength(1));
      expect(result.lines.single.cents, 2590);
      expect(result.lines.single.date, '2026-11-14');
    },
    skip: !const bool.fromEnvironment('RUN_OCR_INTEGRATION'),
  );
}
