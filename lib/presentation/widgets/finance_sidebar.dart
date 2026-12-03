import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../navigation/sidebar_destination.dart';
import 'sidebar_button.dart';
import 'fin_control_brand.dart';
import '../../domain/production_section.dart';

class FinanceSidebar extends StatelessWidget {
  const FinanceSidebar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.destination,
    required this.onDestinationSelected,
    required this.tablesExpanded,
    required this.onToggleTables,
    required this.showDevelopmentTools,
    required this.recordIndex,
    required this.onRecordSelected,
    this.collapsed = false,
    this.onToggleCollapsed,
  });
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;
  final bool showDevelopmentTools;
  final int recordIndex;
  final ValueChanged<int> onRecordSelected;
  final SidebarDestination destination;
  final ValueChanged<SidebarDestination> onDestinationSelected;
  final bool tablesExpanded;
  final VoidCallback onToggleTables;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 8 : 16,
            vertical: 16,
          ),
          child: Row(
            children: [
              if (!collapsed) ...[
                const FinControlMark(size: 28),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Fin Control',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
              if (onToggleCollapsed != null)
                IconButton(
                  tooltip: collapsed ? 'Expandir menu' : 'Recolher menu',
                  onPressed: onToggleCollapsed,
                  icon: const PhosphorIcon(PhosphorIconsRegular.sidebarSimple),
                ),
            ],
          ),
        ),
        if (!collapsed)
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              'GESTÃO FINANCEIRA',
              style: TextStyle(fontSize: 11, letterSpacing: 1.5),
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              SidebarButton(
                compact: collapsed,
                label: 'Painel',
                icon: PhosphorIconsDuotone.squaresFour,
                selected: destination == SidebarDestination.dashboard,
                onTap: () =>
                    onDestinationSelected(SidebarDestination.dashboard),
              ),
              SidebarButton(
                compact: collapsed,
                label: 'Importar documentos',
                icon: PhosphorIconsDuotone.uploadSimple,
                selected: destination == SidebarDestination.imports,
                onTap: () => onDestinationSelected(SidebarDestination.imports),
              ),
              SidebarButton(
                compact: collapsed,
                label: 'Folhas de pagamento',
                icon: PhosphorIconsDuotone.wallet,
                selected: destination == SidebarDestination.payroll,
                onTap: () => onDestinationSelected(SidebarDestination.payroll),
              ),
              for (var index = 0; index < productionSections.length; index++)
                SidebarButton(
                  compact: collapsed,
                  label: productionSections[index].title,
                  icon: productionSections[index].icon,
                  selected:
                      destination == SidebarDestination.records &&
                      recordIndex == index,
                  onTap: () => onRecordSelected(index),
                ),
              if (showDevelopmentTools) ...[
                const Divider(),
                if (!collapsed)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(28, 12, 20, 8),
                    child: Text(
                      'DESENVOLVIMENTO',
                      style: TextStyle(fontSize: 11, letterSpacing: 1.5),
                    ),
                  ),
                SidebarButton(
                  compact: collapsed,
                  label: 'Tabela',
                  icon: PhosphorIconsDuotone.table,
                  selected: destination == SidebarDestination.tables,
                  trailing: PhosphorIcon(
                    tablesExpanded
                        ? PhosphorIconsRegular.caretUp
                        : PhosphorIconsRegular.caretDown,
                  ),
                  onTap: onToggleTables,
                ),
                if (tablesExpanded)
                  for (var index = 0; index < financeModules.length; index++)
                    SidebarButton(
                      compact: collapsed,
                      label: financeModules[index].name,
                      icon: financeModules[index].icon,
                      indented: true,
                      selected:
                          destination == SidebarDestination.tables &&
                          selectedIndex == index,
                      onTap: () => onSelected(index),
                    ),
              ],
              SidebarButton(
                compact: collapsed,
                label: 'Lixeira',
                icon: PhosphorIconsDuotone.trash,
                selected: destination == SidebarDestination.trash,
                onTap: () => onDestinationSelected(SidebarDestination.trash),
              ),
              SidebarButton(
                compact: collapsed,
                label: 'Configurações',
                icon: PhosphorIconsDuotone.gearSix,
                selected: destination == SidebarDestination.settings,
                onTap: () => onDestinationSelected(SidebarDestination.settings),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
