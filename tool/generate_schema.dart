// Regenera `lib/domain/schema.g.dart` a partir do DBML.
//
// Uso: dart run tool/generate_schema.dart   (a partir da raiz do projeto)
//
// A função `renderSchemaDart` é pura e também é usada pelo teste
// `test/schema_generation_test.dart` para garantir que o arquivo gerado está
// sempre em sincronia com o DBML.
import 'dart:io';

const _type =
    r'(integer|bigint|varchar(?:\(\d+\))?|timestamp|date|boolean|text|decimal\(\d+,\d+\))';

String _escape(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll("'", r"\'")
    .replaceAll(r'$', r'\$');

String? _defaultValue(String settings) {
  final match = RegExp(r'default:\s*([^,\]]+)').firstMatch(settings);
  if (match == null) return null;
  var value = match.group(1)!.trim();
  if ((value.startsWith("'") && value.endsWith("'")) ||
      (value.startsWith('`') && value.endsWith('`'))) {
    value = value.substring(1, value.length - 1);
  }
  return value;
}

String renderSchemaDart(String schema) {
  final tables = <String, List<List<String>>>{}; // table -> [key, type, settings]
  final tableRe = RegExp(r'Table (\w+) \{([\s\S]*?)\n\}');
  for (final table in tableRe.allMatches(schema)) {
    final name = table.group(1)!;
    tables[name] = <List<String>>[];
    final columnRe = RegExp(
      '^  (\\w+) $_type[ \\t]*(\\[[^\\]]*\\])?',
      multiLine: true,
    );
    for (final column in columnRe.allMatches(table.group(2)!)) {
      tables[name]!.add([
        column.group(1)!,
        column.group(2)!,
        column.group(3) ?? '',
      ]);
    }
  }

  final references = <String, String>{};
  final refRe = RegExp(
    r'Ref:\s*(\w+)\.(\w+)\s+(?:>|-)\s+(\w+)\.(\w+)',
  );
  for (final ref in refRe.allMatches(schema)) {
    references['${ref.group(1)}.${ref.group(2)}'] =
        '${ref.group(3)}.${ref.group(4)}';
  }

  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: database/financas_schema_v2.dbml')
    ..writeln('// Regenerate with: dart run tool/generate_schema.dart')
    ..writeln('// ignore_for_file: directives_ordering')
    ..writeln()
    ..writeln('class SchemaColumn {')
    ..writeln('  const SchemaColumn({')
    ..writeln('    required this.key,')
    ..writeln('    required this.type,')
    ..writeln('    required this.required,')
    ..writeln('    this.defaultValue,')
    ..writeln('  });')
    ..writeln('  final String key;')
    ..writeln('  final String type;')
    ..writeln('  final bool required;')
    ..writeln('  final String? defaultValue;')
    ..writeln('}')
    ..writeln()
    ..writeln('const schemaTables = <String, List<SchemaColumn>>{');

  for (final entry in tables.entries) {
    buffer.writeln("  '${entry.key}': <SchemaColumn>[");
    for (final column in entry.value) {
      final key = column[0];
      final type = column[1];
      final settings = column[2];
      final required =
          settings.contains('[not null') || settings.contains('[primary key');
      final defaultValue = _defaultValue(settings);
      final defaultValueArg = defaultValue == null
          ? ''
          : ", defaultValue: '${_escape(defaultValue)}'";
      buffer.writeln(
        "    SchemaColumn(key: '$key', type: '$type', required: $required$defaultValueArg),",
      );
    }
    buffer.writeln('  ],');
  }

  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const schemaReferences = <String, String>{');
  for (final entry in references.entries) {
    buffer.writeln("  '${entry.key}': '${entry.value}',");
  }
  buffer.writeln('};');

  return buffer.toString();
}

void main() {
  final root = File.fromUri(Platform.script).parent.parent;
  final schema = File('${root.path}/database/financas_schema_v2.dbml')
      .readAsStringSync();
  final output = File('${root.path}/lib/domain/schema.g.dart');
  output.writeAsStringSync(renderSchemaDart(schema));
  stdout.writeln('Gerado ${output.path}');
}
