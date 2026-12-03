import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/generate_schema.dart';

void main() {
  test('Generated schema stays in sync with the DBML source', () {
    final dbml = File('database/financas_schema_v2.dbml').readAsStringSync();
    final generated = File('lib/domain/schema.g.dart').readAsStringSync();
    expect(renderSchemaDart(dbml), generated);
  });
}
