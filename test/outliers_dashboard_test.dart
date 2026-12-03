import 'package:fin_control_web_app/application/analytics_providers.dart';
import 'package:fin_control_web_app/application/analytics_repository.dart';
import 'package:fin_control_web_app/domain/analytics_models.dart';
import 'package:fin_control_web_app/presentation/widgets/dashboard/outliers_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('modelo de outlier faz o parsing do contrato JSON (§19.1)', () {
    final outlier = OutlierTransaction.fromJson({
      'id': 6,
      'date': '2026-01-20',
      'description': 'Reforma pontual',
      'amount_cents': 100000,
      'category_id': 1,
      'category_name': 'Moradia',
      'account_name': 'Conta Corrente',
      'is_atypical_automatic': true,
      'is_atypical_override': null,
      'is_atypical': true,
      'source': 'automatico',
      'median_cents': 125.0,
      'mad_cents': 15.0,
      'modified_z_score': 2242.0,
      'annual_recurrence': false,
      'previous_year_equivalent': false,
    });
    expect(outlier.id, 6);
    expect(outlier.amountCents, 100000);
    expect(outlier.categoryId, 1);
    expect(outlier.isAtypicalAutomatic, true);
    expect(outlier.isAtypicalOverride, isNull);
    expect(outlier.isAtypical, true);
    expect(outlier.source, 'automatico');
    expect(outlier.modifiedZScore, 2242.0);

    final overridden = OutlierTransaction.fromJson({
      'id': 7,
      'date': '2026-01-21',
      'description': 'Compra manual',
      'amount_cents': 5000,
      'category_id': 2,
      'category_name': 'Impostos e taxas',
      'account_name': 'Conta Corrente',
      'is_atypical_automatic': false,
      'is_atypical_override': true,
      'is_atypical': true,
      'source': 'override',
      'median_cents': 5000.0,
      'mad_cents': 0.0,
      'modified_z_score': null,
      'annual_recurrence': false,
      'previous_year_equivalent': false,
    });
    expect(overridden.isAtypicalOverride, true);
    expect(overridden.source, 'override');
    expect(overridden.modifiedZScore, isNull);
  });

  testWidgets('painel de outliers renderiza as despesas atípicas (§19.1)',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(_OutliersRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: 800, child: OutliersSection()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Despesas atípicas'), findsOneWidget);
    expect(find.text('Reforma pontual'), findsOneWidget);
    expect(find.text('Compra manual'), findsOneWidget);
    // Sem `store`, o override é exibido como rótulo (somente leitura).
    expect(find.text('Automático'), findsOneWidget);
    expect(find.text('Atípica (manual)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('painel de outliers mostra estado vazio sem dados', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsRepositoryProvider.overrideWithValue(
            _OutliersRepository(empty: true),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: 800, child: OutliersSection()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sem despesas atípicas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _OutliersRepository implements AnalyticsRepository {
  _OutliersRepository({this.empty = false});

  final bool empty;

  @override
  Future<List<OutlierTransaction>> outliers({
    required String start,
    required String end,
    List<String> accountIds = const [],
    List<String> categoryIds = const [],
    List<String> counterpartyIds = const [],
    List<String> tagIds = const [],
    List<String> transactionTypes = const [],
  }) async {
    if (empty) return const [];
    return const [
      OutlierTransaction(
        id: 6,
        date: '2026-01-20',
        description: 'Reforma pontual',
        amountCents: 100000,
        categoryName: 'Moradia',
        accountName: 'Conta Corrente',
        isAtypicalAutomatic: true,
        isAtypicalOverride: null,
        isAtypical: true,
        source: 'automatico',
        medianCents: 125.0,
        madCents: 15.0,
        modifiedZScore: 2242.0,
      ),
      OutlierTransaction(
        id: 7,
        date: '2026-01-21',
        description: 'Compra manual',
        amountCents: 5000,
        categoryName: 'Impostos e taxas',
        accountName: 'Conta Corrente',
        isAtypicalAutomatic: false,
        isAtypicalOverride: true,
        isAtypical: true,
        source: 'override',
        medianCents: 5000.0,
        madCents: 0.0,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
