/// Stable catalog keys are scoped by their parent (e.g. subscriptions.services
/// and freelance.services). Database relations continue to use category IDs.
class DefaultCategory {
  const DefaultCategory(this.key, this.name, this.type, this.children);
  final String key;
  final String name;
  final String type;
  final Map<String, String> children;
}

const defaultCategories = [
  DefaultCategory('food', 'Alimentação', 'expense', {
    'market': 'Mercado',
    'restaurant': 'Restaurante',
    'delivery': 'Delivery',
    'bakery': 'Padaria',
    'butcher': 'Açougue',
    'coffee': 'Cafeteria',
    'snacks': 'Lanches',
  }),
  DefaultCategory('housing', 'Moradia', 'expense', {
    'rent': 'Aluguel',
    'condominium': 'Condomínio',
    'electricity': 'Energia elétrica',
    'water': 'Água',
    'internet': 'Internet',
    'gas': 'Gás',
    'repairs': 'Reparos',
    'furniture': 'Móveis e decoração',
    'cleaning': 'Limpeza doméstica',
  }),
  DefaultCategory('transportation', 'Transporte', 'expense', {
    'fuel': 'Combustível',
    'public_transport': 'Transporte público',
    'parking': 'Estacionamento',
    'maintenance': 'Manutenção',
    'insurance': 'Seguro',
    'rides': 'Uber e 99',
    'tolls': 'Pedágios',
    'taxi': 'Táxi',
    'vehicle_tax': 'IPVA e licenciamento',
  }),
  DefaultCategory('health', 'Saúde', 'expense', {
    'doctor': 'Consultas',
    'medicine': 'Medicamentos',
    'exams': 'Exames',
    'dental': 'Dentista',
    'health_plan': 'Plano de saúde',
    'therapy': 'Terapia',
    'glasses': 'Óculos e lentes',
  }),
  DefaultCategory('education', 'Educação', 'expense', {
    'courses': 'Cursos',
    'books': 'Livros',
    'materials': 'Material escolar',
    'tuition': 'Mensalidades',
    'language': 'Idiomas',
  }),
  DefaultCategory('entertainment', 'Entretenimento', 'expense', {
    'cinema': 'Cinema',
    'games': 'Jogos',
    'events': 'Eventos',
    'hobbies': 'Hobbies',
    'outings': 'Passeios',
  }),
  DefaultCategory('shopping', 'Compras', 'expense', {
    'clothing': 'Roupas',
    'electronics': 'Eletrônicos',
    'personal': 'Uso pessoal',
    'home': 'Casa e utilidades',
    'gifts': 'Presentes',
  }),
  DefaultCategory('subscriptions', 'Assinaturas', 'expense', {
    'streaming': 'Streaming',
    'software': 'Software',
    'services': 'Serviços',
    'phone': 'Celular',
    'cloud': 'Armazenamento em nuvem',
  }),
  DefaultCategory('fitness', 'Atividade física', 'expense', {
    'gym': 'Academia',
    'personal': 'Personal trainer',
    'sports': 'Esportes',
    'equipment': 'Equipamentos esportivos',
  }),
  DefaultCategory('personal_care', 'Cuidados pessoais', 'expense', {
    'hair': 'Cabelo e barbearia',
    'beauty': 'Beleza e estética',
    'cosmetics': 'Cosméticos',
  }),
  DefaultCategory('pets', 'Animais de estimação', 'expense', {
    'food': 'Ração',
    'vet': 'Veterinário',
    'grooming': 'Banho e tosa',
    'supplies': 'Acessórios',
  }),
  DefaultCategory('family', 'Família e filhos', 'expense', {
    'childcare': 'Creche e babá',
    'child_support': 'Pensão alimentícia',
    'allowance': 'Mesada',
  }),
  DefaultCategory('travel', 'Viagens', 'expense', {
    'tickets': 'Passagens',
    'lodging': 'Hospedagem',
    'travel_food': 'Alimentação em viagem',
    'travel_activities': 'Passeios e atrações',
  }),
  DefaultCategory('financial_costs', 'Despesas financeiras', 'expense', {
    'bank_fees': 'Tarifas bancárias',
    'loan_interest': 'Juros de empréstimos',
    'credit_interest': 'Juros do cartão',
    'late_fees': 'Multas e encargos',
  }),
  DefaultCategory('taxes', 'Impostos e taxas', 'expense', {
    'income_tax': 'Imposto de renda',
    'property_tax': 'IPTU',
    'other_taxes': 'Outros impostos',
  }),
  DefaultCategory('giving', 'Doações e presentes', 'expense', {
    'donations': 'Doações',
    'gift_cards': 'Presentes',
  }),
  DefaultCategory('salary', 'Salário', 'income', {
    'main': 'Salário principal',
    'bonus': 'Bônus e comissões',
    'thirteenth': '13º salário',
    'vacation': 'Férias',
    'profit_share': 'Participação nos lucros',
  }),
  DefaultCategory('freelance', 'Trabalho autônomo', 'income', {
    'services': 'Serviços',
    'projects': 'Projetos',
    'consulting': 'Consultoria',
  }),
  DefaultCategory('app_work', 'Trabalho por aplicativo', 'income', {
    'uber': 'Uber',
    '99': '99',
    'delivery': 'Entregas por aplicativo',
  }),
  DefaultCategory('business', 'Negócios', 'income', {
    'sales': 'Vendas',
    'services': 'Prestação de serviços',
  }),
  DefaultCategory('benefits', 'Benefícios', 'income', {
    'pension': 'Aposentadoria',
    'government': 'Auxílios',
    'child_support': 'Pensão recebida',
  }),
  DefaultCategory('rent_income', 'Aluguéis recebidos', 'income', {
    'property': 'Imóveis',
    'other': 'Outros aluguéis',
  }),
  DefaultCategory('investment', 'Investimentos', 'income', {
    'dividends': 'Dividendos',
    'interest': 'Juros',
    'gains': 'Ganhos de investimentos',
    'rentals': 'Rendimentos de fundos imobiliários',
  }),
  DefaultCategory('other_income', 'Outras receitas', 'income', {
    'other': 'Outras receitas',
    'refund': 'Reembolsos',
    'cashback': 'Cashback',
    'gifts': 'Presentes recebidos',
    'prizes': 'Prêmios',
  }),
];
