import '../application/finance_store.dart';
import '../application/import_enrichment.dart';
import '../application/statement_import.dart';
import '../application/document_extraction.dart';

Future<DocumentExtraction> extractDocument(
  SelectedImportFile file,
  String kind, {
  String password = '',
}) async => throw const FormatException(
  'A leitura de documentos está disponível no navegador.',
);

Future<ImportEnrichment> enrichImportLines(
  List<ImportLine> lines, {
  String context = '',
  FinanceStore? store,
  void Function(int completed, int total)? onProgress,
}) async {
  onProgress?.call(lines.length, lines.length);
  return ImportEnrichment(lines: lines);
}

Future<bool> rememberConfirmedLines(
  List<FinanceRecord> lines,
  List<List<String>> paths,
) async => true;
Future<List<Map<String, dynamic>>> loadKnownCounterparties() async => [];

Future<Map<String, dynamic>> payrollRequest(String path, {SelectedImportFile? file, Map<String, dynamic>? review, Map<String, dynamic>? update}) async =>
  throw const FormatException('Abra o Fin Control no navegador para acessar as folhas.');
void openPayrollPdf(int id) {}
