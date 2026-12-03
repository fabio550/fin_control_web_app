import '../presentation/theme/app_icons.dart';

class ProductionSection {
  const ProductionSection(
    this.table,
    this.title,
    this.singular,
    this.description,
    this.icon,
    this.fields,
  );
  final String table;
  final String title;
  final String singular;
  final String description;
  final Object icon;
  final List<String> fields;
}

const productionSections = [
  ProductionSection(
    'transactions',
    'Movimentações',
    'movimentação',
    'Acompanhe suas receitas e despesas.',
    PhosphorIconsDuotone.arrowsLeftRight,
    [
      'description',
      'counterparty_name',
      'payment_method',
      'product_name',
      'type',
      'amount_cents',
      'date',
      'account_id',
      'category_id',
      'invoice_id',
    ],
  ),
  ProductionSection(
    'accounts',
    'Contas e cartões',
    'conta',
    'Organize onde seu dinheiro fica e os cartões que você usa.',
    PhosphorIconsDuotone.wallet,
    ['name', 'type', 'initial_balance_cents', 'currency'],
  ),
  ProductionSection(
    'invoices',
    'Faturas',
    'fatura',
    'Confira os períodos, vencimentos e pagamentos dos cartões.',
    PhosphorIconsDuotone.receipt,
    ['account_id', 'reference_month', 'closing_date', 'due_date'],
  ),
  ProductionSection(
    'budgets',
    'Orçamentos',
    'orçamento',
    'Defina quanto pretende gastar por categoria e período.',
    PhosphorIconsDuotone.piggyBank,
    [
      'category_id',
      'amount_limit_cents',
      'period_type',
      'period_start',
      'include_subcategories',
      'alert_threshold_percent',
    ],
  ),
  ProductionSection(
    'recurring_transactions',
    'Recorrentes e parceladas',
    'recorrência',
    'Organize recorrências e compras parceladas.',
    PhosphorIconsDuotone.calendarDots,
    [
      'description',
      'type',
      'amount_cents',
      'account_id',
      'category_id',
      'frequency',
      'next_due_date',
      'end_date',
      'is_active',
    ],
  ),
  ProductionSection(
    'loan_contracts',
    'Empréstimos',
    'empréstimo',
    'Acompanhe seus contratos de empréstimos e financiamentos.',
    PhosphorIconsDuotone.handshake,
    [
      'name',
      'bank_name',
      'account_id',
      'total_amount_cents',
      'total_installments',
      'interest_rate',
      'interest_type',
      'start_date',
      'type',
    ],
  ),
  ProductionSection(
    'categories',
    'Categorias',
    'categoria',
    'Agrupe receitas e despesas para entender seus hábitos.',
    PhosphorIconsDuotone.shapes,
    ['name', 'type'],
  ),
  ProductionSection(
    'counterparties',
    'Pessoas e estabelecimentos',
    'pessoa ou estabelecimento',
    'Cadastre pessoas e estabelecimentos com quem você movimenta dinheiro.',
    PhosphorIconsDuotone.storefront,
    ['name', 'default_category_id'],
  ),
  ProductionSection(
    'tags',
    'Etiquetas',
    'etiqueta',
    'Crie marcadores para organizar suas movimentações.',
    PhosphorIconsDuotone.tag,
    ['name'],
  ),
  ProductionSection(
    'products',
    'Produtos',
    'produto',
    'Organize os produtos encontrados nas suas notas fiscais.',
    PhosphorIconsDuotone.package,
    ['name', 'brand', 'category_id', 'unit_of_measure', 'barcode'],
  ),
];

Map<String, String> fieldOptions(String table, String key) {
  if (table == 'transactions' && key == 'status') {
    return {'confirmed': 'Confirmada', 'pending': 'Pendente'};
  }
  if (key == 'type') {
    return switch (table) {
      'accounts' => {
        'checking': 'Conta corrente',
        'credit_card': 'Cartão de crédito',
        'cash': 'Dinheiro',
        'investment': 'Investimento',
        'payroll': 'Folha de pagamento',
      },
      'loan_contracts' => {
        'personal_loan': 'Empréstimo pessoal',
        'consigned_loan': 'Consignado',
        'car_financing': 'Financiamento de veículo',
        'other': 'Outro',
      },
      // Transfers require an atomic pair of entries and are not entered here.
      _ => {'expense': 'Despesa', 'income': 'Receita'},
    };
  }
  return switch (key) {
    'frequency' => {
      'monthly': 'Mensal',
      'weekly': 'Semanal',
      'yearly': 'Anual',
    },
    'period_type' ||
    'interest_type' => {'monthly': 'Mensal', 'yearly': 'Anual'},
    'currency' => {'BRL': 'Real (R\$)'},
    'unit_of_measure' => {
      'un': 'Unidade',
      'kg': 'Quilograma',
      'L': 'Litro',
      'ml': 'Mililitro',
      'g': 'Grama',
    },
    'status' => {'open': 'Aberta', 'closed': 'Fechada', 'paid': 'Paga'},
    _ => {},
  };
}
