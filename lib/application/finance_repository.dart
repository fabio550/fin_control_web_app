class FinanceSnapshot {
  const FinanceSnapshot({
    required this.tables,
    required this.nextIds,
    required this.revision,
    required this.initialized,
  });
  final Map<String, List<Map<String, String>>> tables;
  final Map<String, int> nextIds;
  final int revision;
  final bool initialized;
}

/// Uma mudança granular (upsert) enviada na persistência incremental.
class FinanceChange {
  const FinanceChange({
    required this.table,
    required this.id,
    required this.record,
  });
  final String table;
  final String id;
  final Map<String, String> record;
}

abstract interface class FinanceRepository {
  Future<FinanceSnapshot> load();
  Future<int> save(FinanceSnapshot snapshot);
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  );
}
