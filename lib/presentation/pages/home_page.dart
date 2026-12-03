import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../application/finance_repository.dart';
import '../../application/finance_store.dart';
import '../../infrastructure/document_api.dart';
import '../../infrastructure/finance_repository.dart';
import '../../domain/production_section.dart';
import 'records_page.dart';
import 'import_page.dart';
import 'payroll_page.dart';
import 'invoice_page.dart';

import 'finance_module_page.dart';
import 'dashboard_page.dart';
import 'settings_page.dart';
import 'trash_page.dart';
import '../navigation/sidebar_destination.dart';
import '../widgets/finance_sidebar.dart';
import '../widgets/fin_control_brand.dart';
import '../widgets/dialogs/finance_entry_dialog.dart';
import '../widgets/dialogs/delete_selected_records.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.showDevelopmentTools = kDebugMode,
    this.repository,
  });
  final bool showDevelopmentTools;

  /// Repositório injetável; o padrão é o repositório local (web).
  /// Testes podem fornecer um repositório em memória.
  final FinanceRepository? repository;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selected = 0;
  SidebarDestination _destination = SidebarDestination.dashboard;
  bool _tablesExpanded = false;
  bool _sidebarCollapsed = false;
  final _store = FinanceStore();
  int _recordIndex = 0;
  bool get _development => kDebugMode && widget.showDevelopmentTools;

  @override
  void initState() {
    super.initState();
    _initializeDatabase();
  }

  @override
  void reassemble() {
    super.reassemble();
    if (!_store.isReady) _initializeDatabase();
  }

  Future<void> _initializeDatabase() async {
    await _store.initialize(widget.repository ?? LocalFinanceRepository());
    if (!mounted || !_store.isReady) return;
    await _restoreCounterparties();
  }

  Future<void> _restoreCounterparties() async {
    final counterparties = await loadKnownCounterparties();
    if (!mounted) return;
    for (final counterparty in counterparties) {
      final category = _store.categoryIdForPath(
        (counterparty['category_path'] as List).cast<String>(),
        counterparty['type'] as String,
      );
      final aliases = (counterparty['aliases'] as List).cast<String>();
      final existing = _store
          .rows('counterparties')
          .where(
            (row) =>
                (row['name'] ?? '').toLowerCase() ==
                (counterparty['name'] as String).toLowerCase(),
          )
          .firstOrNull;
      final name = existing?['name'] ?? counterparty['name'] as String;
      _store.upsertCounterparty(
        name,
        categoryId: existing == null ? category : '',
      );
      for (final alias in aliases) {
        _store.upsertCounterparty(
          name,
          categoryId: existing == null ? category : '',
          alias: alias,
        );
      }
    }
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  void _selectRecord(int index, {bool closeDrawer = false}) {
    setState(() {
      _recordIndex = index;
      _destination = SidebarDestination.records;
    });
    if (closeDrawer) Navigator.of(context).pop();
  }

  void _select(int index, {bool closeDrawer = false}) {
    if (!_development) return;
    setState(() {
      _selected = index;
      _destination = SidebarDestination.tables;
    });
    if (closeDrawer) Navigator.of(context).pop();
  }

  void _selectDestination(
    SidebarDestination destination, {
    bool closeDrawer = false,
  }) {
    if (destination == SidebarDestination.tables && !_development) return;
    setState(() => _destination = destination);
    if (closeDrawer) Navigator.of(context).pop();
  }

  void _toggleTables() => setState(() => _tablesExpanded = !_tablesExpanded);

  Future<void> _editModule(FinanceModule module, int index) async {
    final record = _store.rows(module.tableName)[index];
    final values = await showDialog<List<String>>(
      context: context,
      builder: (_) => FinanceEntryDialog(
        module: module,
        record: record,
        onDelete: () async {
          final deleted = await deleteSelectedRecords(
            context: context,
            store: _store,
            table: module.tableName,
            records: [record],
          );
          return deleted.contains(record['id']);
        },
      ),
    );
    if (!mounted || values == null) return;
    _store.save(module.tableName, {
      for (var index = 0; index < module.editableFields.length; index++)
        module.editableFields[index].key: values[index],
    }, id: record['id']);
    await _store.flush();
  }

  Future<void> _add(FinanceModule module) async {
    final record = await showDialog<List<String>>(
      context: context,
      builder: (context) => FinanceEntryDialog(module: module),
    );
    if (!mounted || record == null) return;
    _store.save(module.tableName, {
      for (var index = 0; index < module.editableFields.length; index++)
        module.editableFields[index].key: record[index],
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Registro adicionado.')));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1000;
      final module = financeModules[_selected];
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: wide ? null : AppBar(title: const Text('Fin Control')),
        drawer: wide
            ? null
            : Drawer(
                width: 290,
                child: FinanceSidebar(
                  showDevelopmentTools: _development,
                  recordIndex: _recordIndex,
                  onRecordSelected: (index) =>
                      _selectRecord(index, closeDrawer: !wide),
                  selectedIndex: _selected,
                  destination: _destination,
                  tablesExpanded: _tablesExpanded,
                  onToggleTables: _toggleTables,
                  onDestinationSelected: (destination) =>
                      _selectDestination(destination, closeDrawer: true),
                  onSelected: (index) => _select(index, closeDrawer: true),
                ),
              ),
        body: Row(
          children: [
            if (wide) ...[
              SizedBox(
                width: _sidebarCollapsed ? 76 : 290,
                child: Material(
                  color: Colors.white,
                  child: FinanceSidebar(
                    collapsed: _sidebarCollapsed,
                    onToggleCollapsed: () =>
                        setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                    showDevelopmentTools: _development,
                    recordIndex: _recordIndex,
                    onRecordSelected: (index) =>
                        _selectRecord(index, closeDrawer: !wide),
                    selectedIndex: _selected,
                    destination: _destination,
                    tablesExpanded: _tablesExpanded,
                    onToggleTables: _toggleTables,
                    onDestinationSelected: _selectDestination,
                    onSelected: _select,
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              child: SafeArea(
                child: ListenableBuilder(
                  listenable: _store,
                  builder: (context, _) => !_store.isReady
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FinControlLoading(
                                  message:
                                      _store.persistenceError ??
                                      'Carregando seus dados…',
                                ),
                                if (!_store.isLoading)
                                  TextButton(
                                    onPressed: _initializeDatabase,
                                    child: const Text('Tentar novamente'),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            if (_store.persistenceError != null)
                              MaterialBanner(
                                content: Text(_store.persistenceError!),
                                actions: [
                                  TextButton(
                                    onPressed: () => _store.flush(),
                                    child: const Text('Salvar novamente'),
                                  ),
                                ],
                              ),
                            if (_store.isSaving)
                              const LinearProgressIndicator(minHeight: 2),
                            Expanded(
                              child: switch (_destination) {
                                SidebarDestination.tables when _development =>
                                  FinanceModulePage(
                                    store: _store,
                                    module: module,
                                    rows: [
                                      for (final row in _store.rows(
                                        module.tableName,
                                      ))
                                        [
                                          for (final field in module.columns)
                                            row[field.key] ?? '',
                                        ],
                                    ],
                                    onAdd: () => _add(module),
                                    onEditRow: (index) =>
                                        _editModule(module, index),
                                    onDeleteSelected: (indices) async {
                                      final records = _store.rows(
                                        module.tableName,
                                      );
                                      await deleteSelectedRecords(
                                        context: context,
                                        store: _store,
                                        table: module.tableName,
                                        records: [
                                          for (final index in indices)
                                            records[index],
                                        ],
                                      );
                                    },
                                  ),
                                SidebarDestination.tables ||
                                SidebarDestination.dashboard => DashboardPage(
                                  onImport: () => _selectDestination(
                                    SidebarDestination.imports,
                                  ),
                                  store: _store,
                                ),
                                SidebarDestination.records =>
                                  productionSections[_recordIndex].table ==
                                      'invoices'
                                  ? InvoicePage(store: _store)
                                  : RecordsPage(
                                      key: ValueKey(_recordIndex),
                                      section: productionSections[_recordIndex],
                                      store: _store,
                                    ),
                                SidebarDestination.payroll => PayrollPage(store: _store),
                                SidebarDestination.imports => ImportPage(
                                  store: _store,
                                ),
                                SidebarDestination.trash => TrashPage(
                                  store: _store,
                                ),
                                SidebarDestination.settings =>
                                  const SettingsPage(),
                              },
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
