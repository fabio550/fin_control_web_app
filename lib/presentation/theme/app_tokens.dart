import 'package:flutter/material.dart';

/// Tokens de cor semântica do dashboard (§3.2).
///
/// Centraliza as cores financeiras e de apoio usadas por todos os gráficos,
/// KPIs e cards do dashboard, garantindo consistência entre séries e eliminando
/// valores hexadecimais hardcoded. A identidade de série não depende apenas da
/// cor: o padrão (sólido × tracejado) também é um token de identidade (§11.3).
abstract final class DashboardColors {
  // ---- Semântica financeira (§3.2) -------------------------------------

  /// Receita — verde.
  static const income = Color(0xFF16A34A);

  /// Despesa — vermelho.
  static const expense = Color(0xFFDC2626);

  /// Resultado positivo — verde.
  static const positive = Color(0xFF16A34A);

  /// Resultado negativo — vermelho.
  static const negative = Color(0xFFDC2626);

  /// Projeção — azul/roxo.
  static const projection = Color(0xFF6366F1);

  /// Informação neutra / série informativa — azul.
  static const info = Color(0xFF0EA5E9);

  /// Alerta — âmbar.
  static const alert = Color(0xFFF59E0B);

  /// Alerta em superfícies claras (ícone/texto com contraste adequado).
  static const alertStrong = Color(0xFFB45309);

  /// Superfície de banner de alerta (âmbar muito claro).
  static const alertSurface = Color(0xFFFFFBEB);

  /// Neutro — cinza/azul.
  static const neutral = Color(0xFF64748B);

  // ---- Superfícies e suporte --------------------------------------------

  /// Linha de grade discreta dos gráficos.
  static const gridLine = Color(0xFFE2E8F0);

  /// Linha de referência em y=0 (destaque de valores negativos).
  static const zeroLine = Color(0xFFF87171);

  /// Cor-semente da marca (tema do app).
  static const brandSeed = Color(0xFF2563EB);

  // ---- Paleta de séries por categoria (única e compartilhada) -----------

  /// Paleta canônica para séries de categoria/componente. A ordem é estável:
  /// a mesma categoria recebe a mesma cor em todos os gráficos (§3.2).
  static const categoryPalette = <Color>[
    Color(0xFF0EA5E9),
    Color(0xFF6366F1),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
    Color(0xFF14B8A6),
    Color(0xFFF43F5E),
    Color(0xFF64748B),
    Color(0xFF84CC16),
  ];

  /// Cor de uma série de categoria pelo índice (com rotação estável).
  static Color category(int index) =>
      categoryPalette[index % categoryPalette.length];
}
