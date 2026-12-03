import '../application/finance_repository.dart';

class LocalFinanceRepository implements FinanceRepository {
  @override
  Future<FinanceSnapshot> load() async => throw const FormatException(
    'Abra o aplicativo no navegador para acessar o banco local.',
  );
  @override
  Future<int> save(FinanceSnapshot snapshot) async =>
      throw const FormatException(
        'O banco local está disponível pelo navegador.',
      );
  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async => throw const FormatException(
    'O banco local está disponível pelo navegador.',
  );
}
