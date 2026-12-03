import 'dart:js_interop';

import '../application/preferences_store.dart';

@JS('localStorage')
extension type _LocalStorage._(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

@JS('window.localStorage')
external _LocalStorage get _localStorage;

/// Persistência de preferências no `localStorage` do navegador.
class LocalPreferencesStore implements PreferencesStore {
  @override
  Future<String?> read(String key) async => _localStorage.getItem(key);

  @override
  Future<void> write(String key, String value) async =>
      _localStorage.setItem(key, value);
}
