import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import '../application/document_extraction.dart';
import '../application/import_enrichment.dart';
import '../application/statement_import.dart';
import '../application/finance_store.dart';

@JS('FormData')
extension type _FormData._(JSObject _) implements JSObject {
  external factory _FormData();
  external void append(String name, JSAny value, [String filename]);
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts);
}

extension type _Request._(JSObject _) implements JSObject {
  external factory _Request({String method, JSAny body, JSAny headers});
}

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSString> text();
}

@JS('fetch')
external JSPromise<_Response> _fetch(String url, _Request options);

Future<DocumentExtraction> extractDocument(
  SelectedImportFile file,
  String kind, {
  String password = '',
}) async {
  final bytes = file.bytes;
  if (bytes == null) {
    throw const FormatException(
      'Selecione novamente o documento para leitura.',
    );
  }
  final form = _FormData();
  form.append('file', _Blob(<JSAny>[bytes.toJS].toJS), file.name);
  form.append('kind', kind.toJS);
  if (password.isNotEmpty) {
    form.append('password', password.toJS);
  }
  const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  try {
    final response = await _fetch(
      '$base/documents/extract',
      _Request(method: 'POST', body: form),
    ).toDart.timeout(const Duration(minutes: 5));
    final decoded = jsonDecode(
      (await response.text().toDart).toDart,
    ) as Map<String, dynamic>;
    if (decoded['code'] == 'password_required') {
      throw PasswordRequiredException(
        decoded['detail'] is String
            ? decoded['detail'] as String
            : 'Este documento está protegido por senha.',
      );
    }
    if (!response.ok) {
      throw FormatException(
        decoded['detail'] is String
            ? decoded['detail'] as String
            : 'Não foi possível processar este documento.',
      );
    }
    return DocumentExtraction.fromJson(decoded);
  } on FormatException {
    rethrow;
  } on PasswordRequiredException {
    rethrow;
  } on TimeoutException {
    throw const FormatException(
      'A leitura demorou demais. Tente um arquivo menor.',
    );
  } catch (_) {
    throw const FormatException(
      'Não foi possível conectar ao serviço local de importação. Verifique se o backend está em execução na porta 8000.',
    );
  }
}

Future<ImportEnrichment> enrichImportLines(
  List<ImportLine> lines, {
  String context = '',
  FinanceStore? store,
  void Function(int completed, int total)? onProgress,
}) async {
  if (lines.isEmpty) return ImportEnrichment(lines: lines);
  if (onProgress != null || lines.length > 25) {
    final enrichedLines = <ImportLine>[];
    final warnings = <String>[];
    for (var start = 0; start < lines.length; start += 25) {
      final end = (start + 25).clamp(0, lines.length);
      final batch = await enrichImportLines(
        lines.sublist(start, end),
        context: context,
        store: store,
      );
      enrichedLines.addAll(batch.lines);
      warnings.addAll(batch.warnings);
      onProgress?.call(end, lines.length);
    }
    return ImportEnrichment(
      lines: enrichedLines,
      warnings: warnings.toSet().toList(),
    );
  }
  const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  try {
    final response = await _fetch(
      '$base/transactions/enrich',
      _Request(
        method: 'POST',
        headers: {'Content-Type': 'application/json'}.jsify()!,
        body: jsonEncode({
          'lines': [
            for (final line in lines)
              {
                'line': line.line,
                'type': line.type,
                'description': line.description.substring(
                  0,
                  line.description.length.clamp(0, 4000),
                ),
                'raw_text': line.rawText.substring(
                  0,
                  line.rawText.length.clamp(0, 8000),
                ),
              },
          ],
          'context': context.substring(0, context.length.clamp(0, 12000)),
          'categories': [
            for (final category
                in store?.rows('categories') ?? <FinanceRecord>[])
              {
                'id': category['id'],
                'name': category['name'],
                'parent_id': category['parent_id'] ?? '',
                'type': category['type'],
              },
          ],
          'counterparties': [
            for (final counterparty
                in store?.rows('counterparties') ?? <FinanceRecord>[])
              {
                'name': counterparty['name'],
                'aliases': [
                  for (final alias
                      in store?.rows('counterparty_aliases') ??
                          <FinanceRecord>[])
                    if (alias['counterparty_id'] == counterparty['id'])
                      alias['alias'],
                ],
                'category_path': [
                  for (final category
                      in store?.categoryPath(
                            counterparty['default_category_id'],
                          ) ??
                          <FinanceRecord>[])
                    category['name'],
                ],
                'type':
                    (store?.categoryPath(counterparty['default_category_id']) ??
                            <FinanceRecord>[])
                        .firstOrNull?['type'] ??
                    '',
              },
          ],
        }).toJS,
      ),
    ).toDart.timeout(const Duration(minutes: 5));
    if (!response.ok) {
      throw FormatException(
        'O backend rejeitou o lote de enriquecimento (HTTP ${response.status}). '
        'Essas linhas não foram analisadas pela DeepSeek.',
      );
    }
    final decoded = jsonDecode(
      (await response.text().toDart).toDart,
    ) as Map<String, dynamic>;
    final suggestions = <int, Map<String, dynamic>>{
      for (final row in decoded['lines'] as List)
        (row as Map<String, dynamic>)['line'] as int: row,
    };
    return ImportEnrichment(
      lines: [
        for (final line in lines)
          suggestions.containsKey(line.line)
              ? line.withDetails(suggestions[line.line]!)
              : line,
      ],
      warnings: (decoded['warnings'] as List).cast<String>(),
    );
  } on FormatException catch (error) {
    return ImportEnrichment(lines: lines, warnings: [error.message.toString()]);
  } catch (_) {
    return ImportEnrichment(
      lines: lines,
      warnings: const [
        'Não foi possível preencher os detalhes com a DeepSeek. Revise os lançamentos e preencha os campos manualmente.',
      ],
    );
  }
}

Future<bool> rememberConfirmedLines(
  List<FinanceRecord> lines,
  List<List<String>> paths,
) async {
  const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  try {
    final response = await _fetch(
      '$base/knowledge/confirm',
      _Request(
        method: 'POST',
        headers: {'Content-Type': 'application/json'}.jsify()!,
        body: jsonEncode({
          'lines': [
            for (var i = 0; i < lines.length; i++)
              {...lines[i], 'category_path': paths[i]},
          ],
        }).toJS,
      ),
    ).toDart.timeout(const Duration(seconds: 15));
    return response.ok;
  } catch (_) {
    return false;
  }
}

Future<List<Map<String, dynamic>>> loadKnownCounterparties() async {
  const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  try {
    final response = await _fetch(
      '$base/knowledge/counterparties',
      _Request(method: 'GET'),
    ).toDart.timeout(const Duration(seconds: 10));
    if (!response.ok) return [];
    final data = jsonDecode(
      (await response.text().toDart).toDart,
    ) as Map<String, dynamic>;
    return (data['counterparties'] as List).cast<Map<String, dynamic>>();
  } catch (_) {
    return [];
  }
}

const _payrollBase = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:8000');

Future<Map<String, dynamic>> payrollRequest(String path, {SelectedImportFile? file, Map<String, dynamic>? review, Map<String, dynamic>? update}) async {
  final form = file == null ? null : _FormData();
  if (file != null) {
    form!.append('file', _Blob(<JSAny>[file.bytes!.toJS].toJS), file.name);
    if (review != null) form.append('review', jsonEncode(review).toJS);
  }
  final options = update != null
      ? _Request(method: 'PUT', headers: {'Content-Type':'application/json'}.jsify()!, body: jsonEncode(update).toJS)
      : form != null ? _Request(method:'POST', body: form) : _Request(method:'GET');
  final res = await _fetch('$_payrollBase/payroll$path', options).toDart.timeout(const Duration(minutes: 3));
  final body = jsonDecode((await res.text().toDart).toDart) as Map<String, dynamic>;
  if (!res.ok) throw FormatException(body['detail']?.toString() ?? 'Falha ao carregar a folha.');
  return body;
}

@JS('window.open')
external JSAny? _openPayroll(String url, String target, String features);

void openPayrollPdf(int id) {
  _openPayroll('$_payrollBase/payroll/$id/pdf', '_blank', 'noopener,noreferrer');
}
