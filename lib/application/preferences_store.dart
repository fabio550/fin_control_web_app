/// Contrato de persistência de preferências do dashboard (§15 Fase 2).
///
/// Preferências de visualização e filtros relevantes são persistidos no
/// navegador (localStorage); não fazem parte do *document store* financeiro.
abstract interface class PreferencesStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);
}
