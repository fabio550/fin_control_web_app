import 'dart:typed_data';

import 'statement_import.dart';

class SelectedImportFile {
  const SelectedImportFile({required this.name, this.bytes});
  final String name;
  final Uint8List? bytes;
}

/// Thrown when the backend needs a password to open an encrypted document.
class PasswordRequiredException implements Exception {
  const PasswordRequiredException(this.message);
  final String message;
  @override
  String toString() => message;
}

class DocumentExtraction {
  const DocumentExtraction({
    required this.fileHash,
    required this.text,
    required this.lines,
    required this.warnings,
    required this.ocrPages,
    this.invoice,
  });
  final String fileHash;
  final String text;
  final List<ImportLine> lines;
  final List<String> warnings;
  final int ocrPages;
  final Map<String, dynamic>? invoice;

  factory DocumentExtraction.fromJson(Map<String, dynamic> json) =>
      DocumentExtraction(
        fileHash: json['file_hash'] as String,
        text: json['text'] as String,
        ocrPages: json['ocr_pages'] as int,
        warnings: (json['warnings'] as List).cast<String>(),
        invoice: json['invoice'] is Map<String, dynamic>
            ? json['invoice'] as Map<String, dynamic>
            : null,
        lines: [
          for (final row in json['lines'] as List)
            ImportLine(
              line: row['line'] as int,
              description: row['description'] as String,
              date: row['date'] as String,
              cents: row['cents'] as int,
              type: row['type'] as String,
              rawText: row['raw_text'] as String? ?? '',
              externalId: row['external_id'] as String? ?? '',
              installmentNumber: row['installment_number'] as int? ?? 0,
              installmentTotal: row['installment_total'] as int? ?? 0,
              error: row['error'] as String?,
            ),
        ],
      );
}
