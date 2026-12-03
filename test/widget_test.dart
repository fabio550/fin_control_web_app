import 'package:fin_control_web_app/presentation/pages/home_page.dart';
import 'package:fin_control_web_app/presentation/pages/import_page.dart';
import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/document_extraction.dart';
import 'package:fin_control_web_app/application/statement_import.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repositório em memória para os testes de widget. `initialized: false` faz o
/// `FinanceStore` semear as categorias padrão e persistir no primeiro uso,
/// como uma primeira execução real, sem depender do backend web.
class MemoryRepository implements FinanceRepository {
  @override
  Future<FinanceSnapshot> load() async => const FinanceSnapshot(
    tables: {},
    nextIds: {},
    revision: 0,
    initialized: false,
  );

  @override
  Future<int> save(FinanceSnapshot snapshot) async => snapshot.revision + 1;

  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async => revision + 1;
}

Future<void> openMenu(WidgetTester tester, String label) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  final tile = find.widgetWithText(ListTile, label).first;
  await tester.scrollUntilVisible(
    tile,
    250,
    scrollable: find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  Future<void> start(WidgetTester tester, {bool development = true}) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: HomePage(
            showDevelopmentTools: development,
            repository: MemoryRepository(),
          ),
        ),
      ),
    );
  }

  testWidgets('Production navigation hides the development inspector', (
    tester,
  ) async {
    await start(tester, development: false);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(find.text('Tabela'), findsNothing);
    expect(find.text('DESENVOLVIMENTO'), findsNothing);
    expect(find.byType(DataTable), findsNothing);
  });

  testWidgets('Create, edit and delete an account using reais', (tester) async {
    await start(tester);
    await openMenu(tester, 'Contas e cartões');
    await tester.tap(find.byTooltip('Adicionar conta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Outra conta ou carteira'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Minha conta',
    );
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<String>, 'Tipo'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta corrente').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Saldo inicial'),
      '1.234,56',
    );
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(find.text('Minha conta'), findsOneWidget);
    expect(find.text('R\$ 1.234,56'), findsOneWidget);
    await tester.tap(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(DataTable), matching: find.byType(TextField)), 'Conta atualizada');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Conta atualizada'), findsOneWidget);
    expect(find.text('Minha conta'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(DataTable), matching: find.byType(Checkbox)).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Excluir selecionados'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(AlertDialog, 'Excluir registros selecionados?'),
        matching: find.byTooltip('Excluir'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Conta atualizada'), findsNothing);
  });

  testWidgets('Development inspector reads the same account records', (
    tester,
  ) async {
    await start(tester);
    await openMenu(tester, 'Contas e cartões');
    await tester.tap(find.byTooltip('Adicionar conta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Outra conta ou carteira'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Conta compartilhada',
    );
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<String>, 'Tipo'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinheiro').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    await openMenu(tester, 'Tabela');
    await openMenu(tester, 'Contas');
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('Conta compartilhada'), findsOneWidget);
  });

  testWidgets('Import review saves only confirmed rows and skips duplicates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FinanceStore();
    addTearDown(store.dispose);
    store.save('accounts', {'name': 'Conta de teste', 'type': 'checking'});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportPage(
            store: store,
            chooseFile: () async =>
                const SelectedImportFile(name: 'extrato.csv'),
            extractFile: (_, _, {String password = ''}) async =>
                DocumentExtraction(
              fileHash: 'csv-hash',
              text: 'CSV de teste',
              ocrPages: 0,
              warnings: const [],
              lines: [
                ImportLine(
                  line: 2,
                  description: 'Padaria',
                  date: '2026-11-13',
                  cents: 2590,
                  type: 'expense',
                ),
                ImportLine(
                  line: 3,
                  description: 'Padaria',
                  date: '2026-11-13',
                  cents: 2590,
                  type: 'expense',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta de teste').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar documento'));
    await tester.pumpAndSettle();
    expect(store.rows('transactions'), isEmpty);
    final confirm = find.text('Confirmar');
    await tester.scrollUntilVisible(
      confirm,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(store.rows('transactions'), hasLength(1));
    expect(store.rows('transactions').first['amount_cents'], '2590');
  });

  testWidgets('OCR service failures are specific and create no transactions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FinanceStore();
    addTearDown(store.dispose);
    store.save('accounts', {'name': 'Conta de teste', 'type': 'checking'});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImportPage(
            store: store,
            chooseFile: () async =>
                const SelectedImportFile(name: 'extrato.pdf'),
            extractFile: (_, _, {String password = ''}) async =>
                throw const FormatException(
              'Serviço local de OCR indisponível.',
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta de teste').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar documento'));
    await tester.pumpAndSettle();
    expect(find.text('Serviço local de OCR indisponível.'), findsOneWidget);
    expect(store.rows('transactions'), isEmpty);
  });

  testWidgets(
    'OCR candidates are reviewed before saving with file provenance',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FinanceStore();
      addTearDown(store.dispose);
      store.save('accounts', {'name': 'Conta de teste', 'type': 'checking'});
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImportPage(
              store: store,
              chooseFile: () async =>
                  const SelectedImportFile(name: 'extrato.pdf'),
              extractFile: (_, kind, {String password = ''}) async {
                expect(kind, 'statement');
                return DocumentExtraction(
                  fileHash: 'file-hash',
                  text: 'Texto do extrato',
                  ocrPages: 0,
                  warnings: ['Confira os valores.'],
                  lines: [
                    ImportLine(
                      line: 1,
                      description: 'Compra no mercado',
                      date: '2026-11-14',
                      cents: 2590,
                      type: 'expense',
                      rawText: 'Compra no mercado -R\$ 25,90',
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conta de teste').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selecionar documento'));
      await tester.pumpAndSettle();
      expect(store.rows('transactions'), isEmpty);
      expect(find.text('Ver texto extraído'), findsOneWidget);
      final confirm = find.text('Confirmar');
      await tester.scrollUntilVisible(
        confirm,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(store.rows('transactions'), hasLength(1));
      final row = store.rows('transactions').first;
      expect(row['source_origin'], 'pdf_statement');
      expect(row['raw_text_source'], contains('25,90'));
      expect(row['import_batch_id'], store.rows('import_batches').single['id']);
      expect(store.rows('import_batches').single['file_hash'], 'file-hash');
    },
  );

  testWidgets('User adds a subcategory under a default category through CRUD', (
    tester,
  ) async {
    await start(tester);
    await openMenu(tester, 'Categorias');
    await tester.tap(find.byTooltip('Adicionar subcategoria').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Nome'), 'Feira');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pesquisar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Feira');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Card, 'Feira'), findsOneWidget);
    expect(find.widgetWithText(Card, 'Alimentação'), findsOneWidget);
  });

  test('Category parent validation excludes itself and descendants', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final food = store.categoryIdForPath(['Alimentação'], 'expense');
    final market = store.categoryIdForPath([
      'Alimentação',
      'Mercado',
    ], 'expense');
    expect(food, isNotEmpty);
    expect(market, isNotEmpty);
    expect(store.canUseCategoryParent(food, food), isFalse);
    expect(store.canUseCategoryParent(food, market), isFalse);
    expect(store.canUseCategoryParent(market, food), isTrue);
  });

  testWidgets('Mobile drawer opens the import workflow', (tester) async {
    // 480px mantém o drawer (limiar em 1000px) e evita o overflow do botão
    // "Selecionar documento": a fonte de teste (Ahem) renderiza o texto mais
    // largo que uma fonte real, então 390px estoura por 54px só nos testes.
    tester.view.physicalSize = const Size(480, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: HomePage(repository: MemoryRepository())),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Importar documentos'));
    await tester.pumpAndSettle();
    expect(find.text('Extrato bancário'), findsOneWidget);
    expect(find.text('Fatura de cartão'), findsOneWidget);
    expect(find.text('Nota fiscal'), findsOneWidget);
    expect(
      find.text('Cadastre uma conta em Contas e cartões para começar.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
