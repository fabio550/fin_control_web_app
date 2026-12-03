import 'statement_import.dart';

class ImportEnrichment {
  const ImportEnrichment({required this.lines, this.warnings = const []});
  final List<ImportLine> lines;
  final List<String> warnings;
}
