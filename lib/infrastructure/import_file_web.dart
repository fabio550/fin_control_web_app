import 'dart:async';
import 'dart:js_interop';

import '../application/document_extraction.dart';

@JS('document.createElement')
external JSObject _createElement(JSString tag);

extension type _Input(JSObject _) implements JSObject {
  external set type(String value);
  external set accept(String value);
  external set onchange(JSFunction value);
  external set oncancel(JSFunction value);
  external JSObject? get files;
  external void click();
}

extension type _FileList(JSObject _) implements JSObject {
  external int get length;
  external _File? item(int index);
}

extension type _File(JSObject _) implements JSObject {
  external String get name;
  external int get size;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// The browser returns FileList, which is array-like but is not a JS Array.
Future<SelectedImportFile?> readImportFileList(JSObject? object) async {
  if (object == null) return null;
  final files = _FileList(object);
  if (files.length == 0) return null;
  final file = files.item(0);
  if (file == null) return null;
  if (file.size > 20 * 1024 * 1024) {
    throw const FormatException('Selecione um arquivo de até 20 MB.');
  }
  final name = file.name;
  return SelectedImportFile(
    name: name,
    bytes: (await file.arrayBuffer().toDart).toDart.asUint8List(),
  );
}

Future<SelectedImportFile?> chooseImportFile() {
  final result = Completer<SelectedImportFile?>();
  final input = _Input(_createElement('input'.toJS));
  input.type = 'file';
  input.accept = '.csv,.ofx,.pdf,.png,.jpg,.jpeg';
  input.oncancel = (() {
    if (!result.isCompleted) result.complete(null);
  }).toJS;
  input.onchange = (() {
    readImportFileList(input.files)
        .then(result.complete, onError: result.completeError);
  }).toJS;
  input.click();
  return result.future;
}
