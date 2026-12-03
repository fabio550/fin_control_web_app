import 'dart:convert';
import 'dart:js_interop';

import '../application/finance_repository.dart';

extension type _Options._(JSObject _) implements JSObject {
  external factory _Options({String method, JSAny headers, JSAny body});
}

extension type _Response(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSString> text();
}

@JS('fetch')
external JSPromise<_Response> _fetch(String url, _Options options);

class LocalFinanceRepository implements FinanceRepository {
  static const _base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  Future<Map<String, dynamic>> _request(_Options options) async {
    final response = await _fetch(
      '$_base/finance/state',
      options,
    ).toDart.timeout(const Duration(seconds: 20));
    final body = (await response.text().toDart).toDart;
    if (!response.ok) {
      throw FormatException(_errorDetail(body));
    }
    return jsonDecode(body) as Map<String, dynamic>;
  }

  /// Lê o campo `detail` de um corpo de erro, tolerando corpos não-JSON
  /// (ex.: traceback HTML de um 500) em vez de mascarar a falha original.
  String _errorDetail(String body) {
    try {
      final data = jsonDecode(body);
      if (data is Map<String, dynamic> && data['detail'] is String) {
        return data['detail'] as String;
      }
    } on FormatException {
      // Corpo não-JSON: usa a mensagem padrão abaixo.
    }
    return 'Não foi possível acessar o banco local.';
  }

  @override
  Future<FinanceSnapshot> load() async {
    final data = await _request(_Options(method: 'GET'));
    return FinanceSnapshot(
      initialized: data['initialized'] as bool,
      nextIds: {
        for (final entry in (data['next_ids'] as Map<String, dynamic>).entries)
          entry.key: entry.value as int,
      },
      revision: data['revision'] as int,
      tables: {
        for (final entry in (data['tables'] as Map<String, dynamic>).entries)
          entry.key: [
            for (final row in entry.value as List)
              (row as Map<String, dynamic>).map(
                (key, value) => MapEntry(key, value as String),
              ),
          ],
      },
    );
  }

  @override
  Future<int> save(FinanceSnapshot snapshot) async {
    final data = await _request(
      _Options(
        method: 'PUT',
        headers: {'Content-Type': 'application/json'}.jsify()!,
        body: jsonEncode({
          'tables': snapshot.tables,
          'next_ids': snapshot.nextIds,
          'revision': snapshot.revision,
        }).toJS,
      ),
    );
    return data['revision'] as int;
  }

  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async {
    final data = await _request(
      _Options(
        method: 'PUT',
        headers: {'Content-Type': 'application/json'}.jsify()!,
        body: jsonEncode({
          'revision': revision,
          'next_ids': nextIds,
          'changes': [
            for (final change in changes)
              {
                'table': change.table,
                'id': change.id,
                'record': change.record,
              },
          ],
        }).toJS,
      ),
    );
    return data['revision'] as int;
  }
}
