import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

export 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Menu icons keep the same symbol when switching between regular and duotone.
Object regularMenuIcon(Object icon) =>
    const <Object, Object>{
      PhosphorIconsDuotone.arrowsLeftRight:
          PhosphorIconsRegular.arrowsLeftRight,
      PhosphorIconsDuotone.calendarBlank: PhosphorIconsRegular.calendarBlank,
      PhosphorIconsDuotone.calendarDots: PhosphorIconsRegular.calendarDots,
      PhosphorIconsDuotone.caretDoubleLeft:
          PhosphorIconsRegular.caretDoubleLeft,
      PhosphorIconsDuotone.caretDoubleRight:
          PhosphorIconsRegular.caretDoubleRight,
      PhosphorIconsDuotone.caretDown: PhosphorIconsRegular.caretDown,
      PhosphorIconsDuotone.caretLeft: PhosphorIconsRegular.caretLeft,
      PhosphorIconsDuotone.caretRight: PhosphorIconsRegular.caretRight,
      PhosphorIconsDuotone.caretUp: PhosphorIconsRegular.caretUp,
      PhosphorIconsDuotone.check: PhosphorIconsRegular.check,
      PhosphorIconsDuotone.creditCard: PhosphorIconsRegular.creditCard,
      PhosphorIconsDuotone.gearSix: PhosphorIconsRegular.gearSix,
      PhosphorIconsDuotone.handshake: PhosphorIconsRegular.handshake,
      PhosphorIconsDuotone.identificationBadge:
          PhosphorIconsRegular.identificationBadge,
      PhosphorIconsDuotone.link: PhosphorIconsRegular.link,
      PhosphorIconsDuotone.listBullets: PhosphorIconsRegular.listBullets,
      PhosphorIconsDuotone.listChecks: PhosphorIconsRegular.listChecks,
      PhosphorIconsDuotone.magnifyingGlass:
          PhosphorIconsRegular.magnifyingGlass,
      PhosphorIconsDuotone.package: PhosphorIconsRegular.package,
      PhosphorIconsDuotone.piggyBank: PhosphorIconsRegular.piggyBank,
      PhosphorIconsDuotone.plus: PhosphorIconsRegular.plus,
      PhosphorIconsDuotone.receipt: PhosphorIconsRegular.receipt,
      PhosphorIconsDuotone.shapes: PhosphorIconsRegular.shapes,
      PhosphorIconsDuotone.sidebarSimple: PhosphorIconsRegular.sidebarSimple,
      PhosphorIconsDuotone.squaresFour: PhosphorIconsRegular.squaresFour,
      PhosphorIconsDuotone.storefront: PhosphorIconsRegular.storefront,
      PhosphorIconsDuotone.table: PhosphorIconsRegular.table,
      PhosphorIconsDuotone.tag: PhosphorIconsRegular.tag,
      PhosphorIconsDuotone.trash: PhosphorIconsRegular.trash,
      PhosphorIconsDuotone.uploadSimple: PhosphorIconsRegular.uploadSimple,
      PhosphorIconsDuotone.users: PhosphorIconsRegular.users,
      PhosphorIconsDuotone.wallet: PhosphorIconsRegular.wallet,
    }[icon] ??
    icon;

Object categoryIcon(String name) => switch (name.trim().toLowerCase()) {
  'alimentação' => PhosphorIconsDuotone.forkKnife,
  'moradia' => PhosphorIconsDuotone.house,
  'transporte' => PhosphorIconsDuotone.car,
  'saúde' => PhosphorIconsDuotone.firstAid,
  'educação' => PhosphorIconsDuotone.graduationCap,
  'entretenimento' => PhosphorIconsDuotone.filmSlate,
  'compras' => PhosphorIconsDuotone.shoppingBag,
  'assinaturas' => PhosphorIconsDuotone.arrowsClockwise,
  'atividade física' => PhosphorIconsDuotone.barbell,
  'cuidados pessoais' => PhosphorIconsDuotone.scissors,
  'animais de estimação' => PhosphorIconsDuotone.pawPrint,
  'família e filhos' => PhosphorIconsDuotone.users,
  'viagens' => PhosphorIconsDuotone.airplane,
  'despesas financeiras' => PhosphorIconsDuotone.bank,
  'impostos e taxas' => PhosphorIconsDuotone.receipt,
  'doações e presentes' => PhosphorIconsDuotone.gift,
  'salário' => PhosphorIconsDuotone.money,
  'trabalho autônomo' => PhosphorIconsDuotone.briefcase,
  'trabalho por aplicativo' => PhosphorIconsDuotone.car,
  'negócios' => PhosphorIconsDuotone.storefront,
  'benefícios' => PhosphorIconsDuotone.handshake,
  'aluguéis recebidos' => PhosphorIconsDuotone.house,
  'investimentos' => PhosphorIconsDuotone.trendUp,
  'outras receitas' => PhosphorIconsDuotone.plusCircle,
  '' || 'não informado' || 'sem subcategoria' => PhosphorIconsDuotone.question,
  _ => PhosphorIconsDuotone.shapes,
};

Object subcategoryIcon(String parent, String name) =>
    switch ((parent.trim().toLowerCase(), name.trim().toLowerCase())) {
      ('alimentação', 'mercado') => PhosphorIconsDuotone.shoppingCart,
      ('alimentação', 'restaurante') => PhosphorIconsDuotone.cookingPot,
      ('alimentação', 'delivery') => PhosphorIconsDuotone.moped,
      ('alimentação', 'padaria') => PhosphorIconsDuotone.bread,
      ('moradia', 'aluguel') => PhosphorIconsDuotone.key,
      ('moradia', 'condomínio') => PhosphorIconsDuotone.buildings,
      ('moradia', 'energia elétrica') => PhosphorIconsDuotone.lightning,
      ('moradia', 'água') => PhosphorIconsDuotone.drop,
      ('moradia', 'internet') => PhosphorIconsDuotone.wifiHigh,
      ('transporte', 'combustível') => PhosphorIconsDuotone.gasPump,
      ('transporte', 'transporte público') => PhosphorIconsDuotone.bus,
      ('transporte', 'estacionamento') => PhosphorIconsDuotone.letterCircleP,
      ('transporte', 'manutenção') => PhosphorIconsDuotone.wrench,
      ('transporte', 'seguro') => PhosphorIconsDuotone.shieldCheck,
      ('saúde', 'consultas') => PhosphorIconsDuotone.stethoscope,
      ('saúde', 'medicamentos') => PhosphorIconsDuotone.pill,
      ('saúde', 'exames') => PhosphorIconsDuotone.testTube,
      ('saúde', 'dentista') => PhosphorIconsDuotone.tooth,
      ('educação', 'cursos') => PhosphorIconsDuotone.chalkboardTeacher,
      ('educação', 'livros') => PhosphorIconsDuotone.bookOpen,
      ('educação', 'material escolar') => PhosphorIconsDuotone.notebook,
      ('entretenimento', 'cinema') => PhosphorIconsDuotone.popcorn,
      ('entretenimento', 'jogos') => PhosphorIconsDuotone.gameController,
      ('entretenimento', 'eventos') => PhosphorIconsDuotone.ticket,
      ('compras', 'roupas') => PhosphorIconsDuotone.tShirt,
      ('compras', 'eletrônicos') => PhosphorIconsDuotone.devices,
      ('compras', 'uso pessoal') => PhosphorIconsDuotone.handbag,
      ('assinaturas', 'streaming') => PhosphorIconsDuotone.playCircle,
      ('assinaturas', 'software') => PhosphorIconsDuotone.appWindow,
      ('assinaturas', 'serviços') => PhosphorIconsDuotone.toolbox,
      ('salário', 'salário principal') => PhosphorIconsDuotone.bank,
      ('trabalho autônomo', 'serviços') => PhosphorIconsDuotone.laptop,
      ('investimentos', 'dividendos') => PhosphorIconsDuotone.coins,
      ('investimentos', 'juros') => PhosphorIconsDuotone.percent,
      ('investimentos', 'ganhos de investimentos') =>
        PhosphorIconsDuotone.chartLineUp,
      ('outras receitas', 'outras receitas') => PhosphorIconsDuotone.gift,
      ('atividade física', 'academia') => PhosphorIconsDuotone.barbell,
      ('trabalho por aplicativo', 'uber') => PhosphorIconsDuotone.car,
      ('trabalho por aplicativo', '99') => PhosphorIconsDuotone.car,
      _ => PhosphorIconsDuotone.dotsThree,
    };

/// Compact recognizable app marks where the icon font has no brand symbols.
class CategoryGlyph extends StatelessWidget {
  const CategoryGlyph({
    super.key,
    required this.name,
    this.parent = '',
    this.size = 18,
    this.color,
  });

  final String name;
  final String parent;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final brand = parent.trim().toLowerCase() == 'trabalho por aplicativo'
        ? name.trim().toLowerCase()
        : '';
    if (brand == 'uber' || brand == '99') {
      return Container(
        width: brand == 'uber' ? size * 1.5 : size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: brand == 'uber' ? Colors.black : const Color(0xFFFFD100),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          brand == 'uber' ? 'Uber' : '99',
          style: TextStyle(
            color: brand == 'uber' ? Colors.white : Colors.black,
            fontSize: brand == 'uber' ? size * 0.48 : size * 0.58,
            fontWeight: FontWeight.bold,
            height: 1,
          ),
        ),
      );
    }
    return PhosphorIcon(
      parent.isEmpty ? categoryIcon(name) : subcategoryIcon(parent, name),
      size: size,
      color: color,
    );
  }
}
