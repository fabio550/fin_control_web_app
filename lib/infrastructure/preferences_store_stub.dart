import '../application/preferences_store.dart';

/// Persistência de preferências em memória (testes/VM).
class LocalPreferencesStore implements PreferencesStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}
