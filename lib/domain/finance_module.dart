import '../presentation/theme/app_icons.dart';
import 'schema.g.dart';

/// Metadata matching database/financas_schema_v2.dbml.
///
/// A estrutura (tabelas, colunas, tipos, `not null`, defaults e referências) é
/// gerada por `tool/generate_schema.dart` em `schema.g.dart`. Aqui ficam apenas
/// os atributos de UI — rótulos, descrições, ícones e a flag `managed` — que
/// não existem no DBML.
class FinanceField {
  const FinanceField(
    this.key,
    this.label,
    this.type, {
    this.required = false,
    this.managed = false,
    this.defaultValue,
    this.references,
  });
  final String key;
  final String label;
  final String type;
  final bool required;
  final bool managed;
  final String? defaultValue;
  final String? references;

  String get displayLabel => required ? label : '$label (opcional)';
}

class FinanceModule {
  const FinanceModule(
    this.tableName,
    this.name,
    this.description,
    this.icon,
    this.columns,
  );
  final String tableName;
  final String name;
  final String description;
  final Object icon;
  final List<FinanceField> columns;

  List<FinanceField> get editableFields => [
    for (final field in columns)
      if (!field.managed) field,
  ];
  List<String> get fields => [
    for (final field in editableFields) field.displayLabel,
  ];
}

class _ModuleUi {
  const _ModuleUi(this.name, this.description, this.icon);
  final String name;
  final String description;
  final Object icon;
}

class _FieldUi {
  const _FieldUi(this.label, {this.managed = false});
  final String label;
  final bool managed;
}

const _moduleUi = <String, _ModuleUi>{
  'users': _ModuleUi(
    'Usuários',
    'Pessoas que utilizam o aplicativo',
    PhosphorIconsDuotone.users,
  ),
  'accounts': _ModuleUi(
    'Contas',
    'Contas correntes, cartões, dinheiro e investimentos',
    PhosphorIconsDuotone.wallet,
  ),
  'credit_card_details': _ModuleUi(
    'Detalhes de cartão',
    'Fechamento, vencimento e limite dos cartões',
    PhosphorIconsDuotone.creditCard,
  ),
  'invoices': _ModuleUi(
    'Faturas',
    'Faturas e pagamentos de cartões de crédito',
    PhosphorIconsDuotone.receipt,
  ),
  'counterparties': _ModuleUi(
    'Pessoas e estabelecimentos',
    'Pessoas e estabelecimentos e categorias sugeridas',
    PhosphorIconsDuotone.storefront,
  ),
  'counterparty_aliases': _ModuleUi(
    'Nomes alternativos de pessoas e estabelecimentos',
    'Variações de nomes identificados nas importações',
    PhosphorIconsDuotone.identificationBadge,
  ),
  'categories': _ModuleUi(
    'Categorias',
    'Categorias e subcategorias de receitas e despesas',
    PhosphorIconsDuotone.shapes,
  ),
  'tags': _ModuleUi(
    'Etiquetas',
    'Etiquetas para organizar transações',
    PhosphorIconsDuotone.tag,
  ),
  'categorization_rules': _ModuleUi(
    'Regras de categorização',
    'Regras automáticas por padrão ou pessoa ou estabelecimento',
    PhosphorIconsDuotone.listChecks,
  ),
  'import_batches': _ModuleUi(
    'Lotes de importação',
    'Origem e rastreamento dos arquivos importados',
    PhosphorIconsDuotone.uploadSimple,
  ),
  'transactions': _ModuleUi(
    'Transações',
    'Receitas, despesas, transferências e compras parceladas',
    PhosphorIconsDuotone.arrowsLeftRight,
  ),
  'transaction_tags': _ModuleUi(
    'Etiquetas das transações',
    'Vínculos entre transações e etiquetas',
    PhosphorIconsDuotone.link,
  ),
  'loan_contracts': _ModuleUi(
    'Contratos de empréstimo',
    'Empréstimos e financiamentos',
    PhosphorIconsDuotone.handshake,
  ),
  'loan_installments': _ModuleUi(
    'Parcelas de empréstimo',
    'Parcelas, juros, amortização e pagamentos',
    PhosphorIconsDuotone.calendarBlank,
  ),
  'products': _ModuleUi(
    'Produtos',
    'Produtos, marcas e unidades de medida',
    PhosphorIconsDuotone.package,
  ),
  'transaction_items': _ModuleUi(
    'Itens das transações',
    'Itens detalhados das notas fiscais',
    PhosphorIconsDuotone.listBullets,
  ),
  'budgets': _ModuleUi(
    'Orçamentos',
    'Limites por categoria e período',
    PhosphorIconsDuotone.piggyBank,
  ),
  'recurring_transactions': _ModuleUi(
    'Transações recorrentes',
    'Assinaturas e lançamentos recorrentes',
    PhosphorIconsDuotone.calendarDots,
  ),
  'installment_purchases': _ModuleUi(
    'Compras parceladas',
    'Compras com parcelas e repasses a outra pessoa',
    PhosphorIconsDuotone.calendarDots,
  ),
  'purchase_installments': _ModuleUi(
    'Parcelas de compras',
    'Vencimentos e pagamentos das compras parceladas',
    PhosphorIconsDuotone.calendarBlank,
  ),
  'alert_rules': _ModuleUi(
    'Regras de alerta',
    'Regras de alertas financeiros do dashboard',
    PhosphorIconsDuotone.bellRinging,
  ),
  'alert_occurrences': _ModuleUi(
    'Ocorrências de alerta',
    'Alertas financeiros detectados pelo avaliador central',
    PhosphorIconsDuotone.warning,
  ),
  'asset_valuation': _ModuleUi(
    'Avaliações de ativos',
    'Avaliações datadas de investimentos, veículos, imóveis e outros ativos',
    PhosphorIconsDuotone.house,
  ),
};

const _fieldUi = <String, Map<String, _FieldUi>>{
  'users': {
    'id': _FieldUi('Identificador', managed: true),
    'name': _FieldUi('Nome'),
    'email': _FieldUi('E-mail'),
    'created_at': _FieldUi('Criado em', managed: true),
  },
  'accounts': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'name': _FieldUi('Nome'),
    'bank_code': _FieldUi('Código do banco'),
    'bank_ispb': _FieldUi('ISPB do banco'),
    'bank_name': _FieldUi('Banco'),
    'bank_logo_url': _FieldUi('Logo do banco'),
    'bank_logo_asset': _FieldUi('Ícone local do banco'),
    'type': _FieldUi('Tipo'),
    'initial_balance_cents': _FieldUi('Saldo inicial (centavos)'),
    'currency': _FieldUi('Moeda'),
    'is_archived': _FieldUi('Arquivada'),
    'is_emergency_reserve': _FieldUi('Reserva de emergência'),
    'tracking_start_date': _FieldUi('Início do acompanhamento'),
    'created_at': _FieldUi('Criado em', managed: true),
    'updated_at': _FieldUi('Atualizado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'credit_card_details': {
    'account_id': _FieldUi('Conta'),
    'closing_day': _FieldUi('Dia de fechamento'),
    'due_day': _FieldUi('Dia de vencimento'),
    'credit_limit_cents': _FieldUi('Limite de crédito (centavos)'),
    'tracking_start_date': _FieldUi('Início do acompanhamento'),
  },
  'invoices': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'account_id': _FieldUi('Conta'),
    'reference_month': _FieldUi('Mês de referência'),
    'closing_date': _FieldUi('Data de fechamento'),
    'due_date': _FieldUi('Vencimento'),
    'total_cents': _FieldUi('Total (centavos)'),
    'payment_transaction_id': _FieldUi('Transação de pagamento'),
    'status': _FieldUi('Situação'),
    'created_at': _FieldUi('Criado em', managed: true),
    'updated_at': _FieldUi('Atualizado em', managed: true),
  },
  'counterparties': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'name': _FieldUi('Nome'),
    'logo_url': _FieldUi('URL do logotipo'),
    'default_category_id': _FieldUi('Categoria sugerida'),
    'created_at': _FieldUi('Criado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'counterparty_aliases': {
    'id': _FieldUi('Identificador', managed: true),
    'counterparty_id': _FieldUi('Pessoa ou estabelecimento'),
    'alias': _FieldUi('Nome alternativo'),
  },
  'categories': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'name': _FieldUi('Nome'),
    'parent_id': _FieldUi('Categoria pai'),
    'type': _FieldUi('Tipo'),
    'color_hex': _FieldUi('Cor hexadecimal'),
    'icon': _FieldUi('Ícone'),
    'created_at': _FieldUi('Criado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'tags': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'name': _FieldUi('Nome'),
    'color_hex': _FieldUi('Cor hexadecimal'),
  },
  'categorization_rules': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'match_type': _FieldUi('Tipo de correspondência'),
    'pattern': _FieldUi('Padrão'),
    'counterparty_id': _FieldUi('Pessoa ou estabelecimento'),
    'category_id': _FieldUi('Categoria'),
    'priority': _FieldUi('Prioridade'),
    'is_active': _FieldUi('Ativa'),
    'created_at': _FieldUi('Criado em', managed: true),
  },
  'import_batches': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'account_id': _FieldUi('Conta'),
    'source_origin': _FieldUi('Origem'),
    'file_name': _FieldUi('Nome do arquivo'),
    'file_hash': _FieldUi('Hash do arquivo'),
    'imported_at': _FieldUi('Importado em', managed: true),
  },
  'transactions': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'date': _FieldUi('Data'),
    'posted_at': _FieldUi('Lançado em'),
    'description': _FieldUi('Descrição'),
    'amount_cents': _FieldUi('Valor (centavos)'),
    'type': _FieldUi('Tipo'),
    'account_id': _FieldUi('Conta'),
    'source_account_id': _FieldUi('Conta de origem'),
    'destination_account_id': _FieldUi('Conta de destino'),
    'status': _FieldUi('Situação'),
    'category_id': _FieldUi('Categoria'),
    'counterparty_name': _FieldUi('Pessoa ou estabelecimento'),
    'payment_method': _FieldUi('Forma da transação'),
    'product_name': _FieldUi('Produto'),
    'counterparty_id': _FieldUi('Pessoa ou estabelecimento'),
    'invoice_id': _FieldUi('Fatura'),
    'refund_of_transaction_id': _FieldUi('Estorno da compra'),
    'transfer_group_id': _FieldUi('Grupo de transferência'),
    'purchase_group_id': _FieldUi('Grupo de compra'),
    'installment_number': _FieldUi('Número da parcela'),
    'installment_total': _FieldUi('Quantidade de parcelas'),
    'is_continued_service': _FieldUi('Serviço continuado'),
    'is_atypical_override': _FieldUi('Atípica (override)', managed: true),
    'recurring_id': _FieldUi('Recorrência'),
    'source_origin': _FieldUi('Origem'),
    'import_batch_id': _FieldUi('Lote de importação'),
    'external_id': _FieldUi('Identificador externo'),
    'source_description': _FieldUi('Descrição original da importação'),
    'raw_text_source': _FieldUi('Texto original'),
    'created_at': _FieldUi('Criado em', managed: true),
    'updated_at': _FieldUi('Atualizado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'transaction_tags': {
    'transaction_id': _FieldUi('Transação'),
    'tag_id': _FieldUi('Etiqueta'),
  },
  'loan_contracts': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'account_id': _FieldUi('Conta'),
    'name': _FieldUi('Nome'),
    'bank_name': _FieldUi('Banco'),
    'total_amount_cents': _FieldUi('Valor total (centavos)'),
    'total_installments': _FieldUi('Total de parcelas'),
    'interest_rate': _FieldUi('Taxa de juros'),
    'interest_type': _FieldUi('Periodicidade dos juros'),
    'start_date': _FieldUi('Data de início'),
    'type': _FieldUi('Tipo'),
    'status': _FieldUi('Situação'),
    'tracking_start_date': _FieldUi('Início do acompanhamento'),
    'created_at': _FieldUi('Criado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'loan_installments': {
    'id': _FieldUi('Identificador', managed: true),
    'loan_id': _FieldUi('Contrato de empréstimo'),
    'installment_number': _FieldUi('Número da parcela'),
    'due_date': _FieldUi('Vencimento'),
    'total_amount_cents': _FieldUi('Valor total (centavos)'),
    'principal_amount_cents': _FieldUi('Amortização (centavos)'),
    'interest_amount_cents': _FieldUi('Juros (centavos)'),
    'fees_amount_cents': _FieldUi('Encargos (centavos)'),
    'origem': _FieldUi('Origem'),
    'status': _FieldUi('Situação'),
    'transaction_id': _FieldUi('Transação'),
  },
  'products': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'name': _FieldUi('Nome'),
    'brand': _FieldUi('Marca'),
    'category_id': _FieldUi('Categoria'),
    'unit_of_measure': _FieldUi('Unidade de medida'),
    'barcode': _FieldUi('Código de barras'),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'transaction_items': {
    'id': _FieldUi('Identificador', managed: true),
    'transaction_id': _FieldUi('Transação'),
    'product_id': _FieldUi('Produto'),
    'category_id': _FieldUi('Categoria'),
    'raw_description': _FieldUi('Descrição original'),
    'quantity': _FieldUi('Quantidade'),
    'unit_price_cents': _FieldUi('Preço unitário (centavos)'),
    'total_price_cents': _FieldUi('Preço total (centavos)'),
  },
  'budgets': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'category_id': _FieldUi('Categoria'),
    'amount_limit_cents': _FieldUi('Limite (centavos)'),
    'period_type': _FieldUi('Tipo de período'),
    'period_start': _FieldUi('Início do período'),
    'include_subcategories': _FieldUi('Incluir subcategorias'),
    'alert_threshold_percent': _FieldUi('Percentual de alerta'),
  },
  'recurring_transactions': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'account_id': _FieldUi('Conta'),
    'category_id': _FieldUi('Categoria'),
    'counterparty_id': _FieldUi('Pessoa ou estabelecimento'),
    'description': _FieldUi('Descrição'),
    'amount_cents': _FieldUi('Valor (centavos)'),
    'type': _FieldUi('Tipo'),
    'frequency': _FieldUi('Frequência'),
    'next_due_date': _FieldUi('Próximo vencimento'),
    'end_date': _FieldUi('Data final'),
    'is_active': _FieldUi('Ativa'),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'installment_purchases': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'description': _FieldUi('Descrição'),
    'payer_name': _FieldUi('Pessoa a reembolsar'),
    'category_id': _FieldUi('Categoria'),
    'purchase_date': _FieldUi('Data da compra'),
    'total_amount_cents': _FieldUi('Valor total (centavos)'),
    'total_installments': _FieldUi('Total de parcelas'),
    'projection_group': _FieldUi('Grupo da projeção', managed: true),
    'created_at': _FieldUi('Criado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'purchase_installments': {
    'id': _FieldUi('Identificador', managed: true),
    'purchase_id': _FieldUi('Compra'),
    'installment_number': _FieldUi('Número da parcela'),
    'due_date': _FieldUi('Vencimento'),
    'amount_cents': _FieldUi('Valor (centavos)'),
    'status': _FieldUi('Situação'),
    'transaction_id': _FieldUi('Pagamento'),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
  'alert_rules': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'type': _FieldUi('Tipo', managed: true),
    'severity': _FieldUi('Gravidade', managed: true),
    'threshold_cents': _FieldUi('Limiar (centavos)', managed: true),
    'threshold_percent': _FieldUi('Limiar (%)', managed: true),
    'scope': _FieldUi('Escopo', managed: true),
    'enabled': _FieldUi('Ativa', managed: true),
    'created_at': _FieldUi('Criado em', managed: true),
    'updated_at': _FieldUi('Atualizado em', managed: true),
  },
  'alert_occurrences': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'rule_type': _FieldUi('Tipo da regra', managed: true),
    'severity': _FieldUi('Gravidade', managed: true),
    'entity_type': _FieldUi('Entidade', managed: true),
    'entity_id': _FieldUi('Identificador da entidade', managed: true),
    'message': _FieldUi('Mensagem', managed: true),
    'evidence': _FieldUi('Evidência', managed: true),
    'status': _FieldUi('Situação', managed: true),
    'detected_at': _FieldUi('Detectado em', managed: true),
    'resolved_at': _FieldUi('Resolvido em', managed: true),
  },
  'asset_valuation': {
    'id': _FieldUi('Identificador', managed: true),
    'user_id': _FieldUi('Usuário', managed: true),
    'account_id': _FieldUi('Conta de investimento'),
    'name': _FieldUi('Nome do ativo'),
    'asset_type': _FieldUi('Tipo de ativo'),
    'reference_date': _FieldUi('Data de referência'),
    'value_cents': _FieldUi('Valor (centavos)'),
    'source': _FieldUi('Fonte da avaliação'),
    'created_at': _FieldUi('Criado em', managed: true),
    'updated_at': _FieldUi('Atualizado em', managed: true),
    'deleted_at': _FieldUi('Excluído em', managed: true),
  },
};

/// Monta a metadata combinando a estrutura gerada do DBML com o overlay de UI.
final financeModules = <FinanceModule>[
  for (final entry in schemaTables.entries)
    FinanceModule(
      entry.key,
      _moduleUi[entry.key]!.name,
      _moduleUi[entry.key]!.description,
      _moduleUi[entry.key]!.icon,
      [
        for (final column in entry.value)
          FinanceField(
            column.key,
            _fieldUi[entry.key]![column.key]!.label,
            column.type,
            required: column.required,
            managed: _fieldUi[entry.key]![column.key]!.managed,
            defaultValue: column.defaultValue,
            references: schemaReferences['${entry.key}.${column.key}'],
          ),
      ],
    ),
];
