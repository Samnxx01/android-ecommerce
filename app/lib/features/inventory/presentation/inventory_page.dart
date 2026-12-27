import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../admin/presentation/invoicing_page.dart' show showHistory;
import '../domain/inventory.dart';
import 'inventory_view_model.dart';
import 'inventory_editor.dart';
import 'manual_sale.dart';

class InventoryWorkspace extends StatefulWidget {
  const InventoryWorkspace({
    super.key,
    required this.scope,
    required this.back,
    required this.validate,
    required this.hub,
    required this.startSale,
  });
  final InventoryScope scope;
  final VoidCallback back;
  final Future<bool> Function() validate;
  final bool hub, startSale;
  @override
  State<InventoryWorkspace> createState() => _InventoryWorkspaceState();
}

class _InventoryWorkspaceState extends State<InventoryWorkspace> {
  late InventoryArea area = widget.scope.area;
  @override
  Widget build(BuildContext context) {
    final sections = widget.hub
        ? InventoryArea.values.where(
            (a) => a != InventoryArea.permissions && a != InventoryArea.sales,
          )
        : widget.scope.area == InventoryArea.purchases
        ? const [InventoryArea.purchases, InventoryArea.suppliers]
        : [widget.scope.area];
    return Column(
      children: [
        if (sections.length > 1)
          Material(
            child: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  spacing: 8,
                  children: [
                    for (final a in sections)
                      ChoiceChip(
                        label: Text(a.title),
                        selected: area == a,
                        onSelected: (_) => setState(() => area = a),
                      ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: sections.length > 1,
            child: InventoryPage(
              key: ValueKey(area),
              scope: InventoryScope(area, widget.scope.path),
              back: widget.back,
              validate: widget.validate,
              startSale: widget.startSale,
            ),
          ),
        ),
      ],
    );
  }
}

class InventoryPage extends StatelessWidget {
  const InventoryPage({
    super.key,
    required this.scope,
    required this.back,
    required this.validate,
    this.startSale = false,
  });
  final InventoryScope scope;
  final VoidCallback back;
  final Future<bool> Function() validate;
  final bool startSale;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) =>
        InventoryViewModel(c.read<InventoryRepository>(), scope, validate)
          ..load(),
    child: _InventoryBody(back, startSale),
  );
}

class _InventoryBody extends StatefulWidget {
  const _InventoryBody(this.back, this.startSale);
  final VoidCallback back;
  final bool startSale;
  @override
  State<_InventoryBody> createState() => _InventoryBodyState();
}

class _InventoryBodyState extends State<_InventoryBody> {
  final search = TextEditingController();
  bool launched = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> perform(InventoryAction action, [InventoryRow? row]) async {
    final vm = context.read<InventoryViewModel>();
    if (!vm.allows(action, row)) return;
    if (action == InventoryAction.manual) {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        enableDrag: false,
        isDismissible: false,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 680),
        builder: (_) => ManualSale(
          scope: vm.scope,
          validate: vm.validate,
          authorized: () => mounted && vm.allows(action),
        ),
      );
      if (mounted && saved == true) {
        search.clear();
        await vm.load(filter: '');
      }
      return;
    }
    final options = await vm.prepare(action, row);
    if (!mounted || options == null || !vm.allows(action, row)) return;
    final direct = {
      InventoryAction.issue,
      InventoryAction.resend,
      InventoryAction.approve,
      InventoryAction.remove,
      InventoryAction.confirmOrder,
      InventoryAction.reconcile,
    };
    final draft = direct.contains(action)
        ? InventoryChange(action, row: row)
        : await showModalBottomSheet<InventoryChange>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            constraints: const BoxConstraints(maxWidth: 680),
            builder: (_) => InventoryEditor(
              area: vm.area,
              action: action,
              row: row,
              options: options,
            ),
          );
    if (!mounted || draft == null) return;
    final label =
        action == InventoryAction.remove && vm.area == InventoryArea.products
        ? 'Desactivar producto'
        : action.label;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: SingleChildScrollView(
          child: Text(
            [
              vm.area.title,
              if (row != null) row.title,
              if (row != null && direct.contains(action))
                ...row.fields.entries.map((e) => '${e.key} · ${e.value}'),
              for (final e in draft.fields.entries)
                if (e.value.isNotEmpty && e.key != 'proveedorNombre')
                  '${fieldLabel(e.key)} · ${options[e.key]?[e.value] ?? e.value}',
              for (final line in draft.lines)
                line.entries
                    .where((e) => e.key != 'ordenItemIndex')
                    .map((e) => '${fieldLabel(e.key)} · ${e.value}')
                    .join(' / '),
              for (final group in draft.grants.entries)
                '${fieldLabel(group.key)} · ${group.value.isEmpty ? "Sin asignaciones" : group.value.map((id) => options[group.key]?[id] ?? id).join(", ")}',
              if (action == InventoryAction.issue) 'La configuración del servidor puede transmitir automáticamente esta factura a la DIAN.',
              if (action == InventoryAction.resend) 'Se enviará una copia al correo de facturación registrado en el pedido.',
              if (action == InventoryAction.assign)
                'Se reemplazarán las asignaciones de este formulario.',
              if (action == InventoryAction.remove)
                'Esta acción puede afectar los registros relacionados.',
              if ({
                InventoryAction.approve,
                InventoryAction.receive,
                InventoryAction.dispatch,
                InventoryAction.transfer,
                InventoryAction.delivery,
                InventoryAction.reconcile,
              }.contains(action))
                'Esta operación puede cambiar las existencias.',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) await vm.submit(draft, options);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InventoryViewModel>();
    final data = vm.data;
    final primary = ManageInventory.primary(vm.area)
        .where((action) => vm.allows(action))
        .toList();
    if (widget.startSale &&
        !launched &&
        primary.contains(InventoryAction.manual)) {
      launched = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) perform(InventoryAction.manual);
      });
    }
    final hint = switch (vm.area) {
      InventoryArea.reconciliation => 'ID de factura u orden de compra',
      InventoryArea.products => 'Nombre, SKU o código de barras',
      InventoryArea.sales => 'Buscar pedido o cliente',
      _ when vm.area.paged => 'Filtrar por SKU',
      _ => 'Buscar en ${vm.area.title.toLowerCase()}',
    };
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.back),
        title: Text(vm.area.title),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: vm.busy ? null : () => vm.load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: RefreshIndicator(
              onRefresh: () => vm.load(),
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          TextField(
                            controller: search,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (q) {
                              if (!vm.busy) vm.load(filter: q);
                            },
                            decoration: InputDecoration(
                              labelText: hint,
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: IconButton(
                                tooltip: 'Buscar',
                                onPressed: vm.busy
                                    ? null
                                    : () => vm.load(filter: search.text),
                                icon: const Icon(Icons.arrow_forward),
                              ),
                            ),
                          ),
                          if (primary.isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final action in primary)
                                  FilledButton.tonalIcon(
                                    onPressed: () => perform(action),
                                    icon: Icon(
                                      action == InventoryAction.dispatch
                                          ? Icons.remove
                                          : action == InventoryAction.transfer
                                          ? Icons.swap_horiz
                                          : Icons.add,
                                    ),
                                    label: Text(action.label),
                                  ),
                              ],
                            ),
                          if (vm.busy) const LinearProgressIndicator(),
                          if (vm.notice != null) Text(vm.notice!),
                          if (vm.error != null)
                            Text(
                              vm.error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          if (data != null)
                            Text(
                              [
                                if (data.summary.isNotEmpty) data.summary,
                                '${data.total} registros',
                                if (data.methods.isEmpty &&
                                    vm.area != InventoryArea.reconciliation)
                                  'Solo lectura',
                              ].join(' · '),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (data != null &&
                      data.rows.isEmpty &&
                      vm.area != InventoryArea.reconciliation)
                    const SliverToBoxAdapter(
                      child: Center(child: Text('Sin resultados.')),
                    ),
                  if (data != null)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      sliver: SliverList.builder(
                        itemCount: data.rows.length,
                        itemBuilder: (ctx, i) {
                          final row = data.rows[i];
                          return Card.filled(
                            child: ExpansionTile(
                              key: PageStorageKey((
                                vm.area,
                                vm.page,
                                row.id,
                                row.title,
                                i,
                              )),
                              title: Text(
                                row.title,
                                style: Theme.of(ctx).textTheme.titleMedium,
                              ),
                              subtitle: Text(
                                row.fields.entries
                                    .take(2)
                                    .map((e) => '${e.key} · ${e.value}')
                                    .join('    '),
                              ),
                              expandedCrossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              childrenPadding: const EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                14,
                              ),
                              children: [
                                for (final e in row.fields.entries.skip(2))
                                  SelectableText(
                                    '${e.key} · ${e.value}',
                                    key: PageStorageKey(e.key),
                                  ),
                                for (final line in row.lines) ...[
                                  const Divider(),
                                  Text(
                                    line.entries
                                        .map(
                                          (e) =>
                                              '${fieldLabel(e.key)} · ${e.value}',
                                        )
                                        .join('   '),
                                  ),
                                ],
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (row.value('electronicId').isNotEmpty)
                                      OutlinedButton(
                                        onPressed: vm.busy
                                            ? null
                                            : () => showHistory(
                                                context,
                                                vm.scope.path,
                                                row.value('electronicId'),
                                                row.title,
                                                vm.validate,
                                              ),
                                        child: const Text('Historial DIAN'),
                                      ),
                                    for (final action in row.actions)
                                      if (vm.allows(action, row))
                                        OutlinedButton(
                                          onPressed: () => perform(action, row),
                                          child: Text(
                                            action == InventoryAction.remove &&
                                                    vm.area ==
                                                        InventoryArea.products
                                                ? 'Desactivar'
                                                : action.label,
                                          ),
                                        ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  if (data != null &&
                      vm.area.paged &&
                      (data.total > 20 || vm.page > 1))
                    SliverToBoxAdapter(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Anterior',
                            onPressed: vm.page == 1 || vm.busy
                                ? null
                                : () => vm.load(next: vm.page - 1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Text('Página ${vm.page}'),
                          IconButton(
                            tooltip: 'Siguiente',
                            onPressed: vm.busy || vm.page * 20 >= data.total
                                ? null
                                : () => vm.load(next: vm.page + 1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
