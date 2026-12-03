@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:convert';

import 'package:fin_control_web_app/infrastructure/import_file_web.dart';
import 'package:flutter_test/flutter_test.dart';

@JS('DataTransfer')
extension type Transfer._(JSObject _) implements JSObject {
  external factory Transfer();
  external Items get items;
  external JSObject get files;
}

extension type Items(JSObject _) implements JSObject {
  external void add(BrowserFile file);
}

@JS('File')
extension type BrowserFile._(JSObject _) implements JSObject {
  external factory BrowserFile(JSArray<JSAny> parts, String name);
}

void main() {
  test('Real FileList yields PDF bytes without JS Array conversion', () async {
    final transfer = Transfer();
    transfer.items.add(
      BrowserFile(<JSAny>['%PDF-test'.toJS].toJS, 'extrato.pdf'),
    );
    final selected = await readImportFileList(transfer.files);
    expect(selected!.name, 'extrato.pdf');
    expect(String.fromCharCodes(selected.bytes!), '%PDF-test');
  });

  test('Real FileList sends CSV bytes to the backend', () async {
    final transfer = Transfer();
    transfer.items.add(
      BrowserFile(<JSAny>['data;descrição;valor'.toJS].toJS, 'extrato.csv'),
    );
    final selected = await readImportFileList(transfer.files);
    expect(selected!.name, 'extrato.csv');
    expect(utf8.decode(selected.bytes!), 'data;descrição;valor');
  });
}
