import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../cart/domain/guest_billing.dart';
import '../../cart/presentation/datos_facturacion_invitado_modal.dart';
import '../../cart/presentation/guest_billing_view_model.dart';
import '../domain/inventory.dart';
import '../domain/manual_sale.dart';
import 'manual_sale_view_model.dart';

class ManualSale extends StatefulWidget {
  const ManualSale({
    super.key,
    required this.scope,
    required this.validate,
    required this.authorized,
  });
  final InventoryScope scope;
  final Future<bool> Function() validate;
  final bool Function() authorized;
  @override
  State<ManualSale> createState() => _ManualSaleState();
}

class _ManualSaleState extends State<ManualSale> {
  late final vm = ManualSaleViewModel(
    RegisterSale(context.read<ManualSalesRepository>(), widget.scope),
    widget.validate,
    widget.authorized,
  )..load();
  SaleProduct? selected;
  String? color;
  final units = TextEditingController(text: '1');
  final cash = TextEditingController();
  @override
  void dispose() {
    vm.dispose();
    cash.dispose();
    units.dispose();
    super.dispose();
  }

  Future<void> billing() async {
    final form = GuestBillingViewModel.forThirdParty(
      context.read<GuestBillingRepository>(),
      initial: vm.customer,
    );
    try {
      final result = await DatosFacturacionInvitadoModal.show(context, form);
      if (mounted && result != null) setState(() => vm.customer = result);
    } finally {
      form.dispose();
    }
  }

  void add() {
    final item = selected;
    final n = int.tryParse(units.text);
    setState(() {
      if (item == null ||
          n == null ||
          n <= 0 ||
          item.colors.isNotEmpty && color == null) {
        vm.error = 'Revisa el producto, el color y la cantidad.';
        return;
      }
      vm.items.add((product: item, units: n, color: color));
      vm.error = null;
      selected = null;
      color = null;
      units.text = '1';
    });
  }

  Future<bool> confirm(SaleQuote quote) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Confirmar venta'),
          content: SingleChildScrollView(
            child: Text(
              [
                vm.customer!.name,
                vm.payment!.label,
                for (final line in vm.items)
                  '${line.units} × ${line.product.label} ${line.color ?? ""}',
                'Subtotal · ${quote.subtotal}',
                'Impuestos · ${quote.taxes}',
                'Total · ${quote.total}',
                if (vm.payment!.cash)
                  'Recibido · ${cash.text}'
                else
                  'El pago quedará pendiente hasta la aprobación.',
              ].join('\n'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Registrar venta'),
            ),
          ],
        ),
      ) ??
      false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: vm,
    builder: (c, _) {
      final catalog = vm.catalog;
      final receipt = vm.receipt;
      return PopScope(
        canPop: !vm.busy,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: AbsorbPointer(
            absorbing: vm.busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Text(
                  'Venta manual',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (vm.busy) const LinearProgressIndicator(),
                if (receipt != null) ...[
                  SelectableText('Venta registrada · ${receipt.reference}'),
                  if (receipt.change.isNotEmpty)
                    Text('Cambio · ${receipt.change}'),
                  if (!vm.payment!.cash)
                    SelectableText(
                      receipt.link.isEmpty
                          ? 'Consulta el pedido para verificar el enlace de pago.'
                          : 'Enlace de pago\n${receipt.link}',
                    ),
                ] else if (catalog != null && !vm.uncertain) ...[
                  if (catalog.products.isEmpty)
                    const Text('Sin productos disponibles para vender.'),
                  DropdownButtonFormField<SaleProduct>(
                    key: ValueKey(vm.items.length),
                    isExpanded: true,
                    initialValue: selected,
                    decoration: const InputDecoration(
                      labelText: 'Producto y disponibilidad',
                    ),
                    items: [
                      for (final product in catalog.products)
                        DropdownMenuItem(
                          value: product,
                          child: Text(
                            '${product.available} · ${product.label}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (p) => setState(() {
                      selected = p;
                      color = null;
                    }),
                  ),
                  if (selected?.colors.isNotEmpty ?? false)
                    DropdownButtonFormField<String>(
                      key: ValueKey(selected!.id),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Color'),
                      items: [
                        for (final entry in selected!.colors.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      onChanged: (v) => color = v,
                    ),
                  TextField(
                    controller: units,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Cantidad'),
                  ),
                  OutlinedButton(
                    onPressed: add,
                    child: const Text('Agregar producto'),
                  ),
                  for (final (index, item) in vm.items.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${item.units} × ${item.product.label} ${item.color ?? ""}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Quitar',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () =>
                            setState(() => vm.items.removeAt(index)),
                      ),
                    ),
                  DropdownButtonFormField<SalePayment>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Medio de pago',
                    ),
                    items: [
                      for (final method in catalog.payments)
                        DropdownMenuItem(
                          value: method,
                          child: Text(
                            method.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (m) => setState(() => vm.payment = m),
                  ),
                  if (vm.payment?.cash ?? false)
                    TextField(
                      controller: cash,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Efectivo recibido',
                      ),
                    ),
                  OutlinedButton(
                    onPressed: billing,
                    child: Text(vm.customer?.name ?? 'Datos de facturación'),
                  ),
                  FilledButton(
                    onPressed: vm.items.isEmpty
                        ? null
                        : () => vm.checkout(cash.text, confirm),
                    child: const Text('Calcular y revisar'),
                  ),
                ] else if (!vm.busy && !vm.uncertain)
                  OutlinedButton(
                    onPressed: vm.load,
                    child: const Text('Reintentar'),
                  ),
                if (vm.error != null)
                  Text(
                    vm.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, receipt != null || vm.uncertain),
                  child: const Text('Cerrar'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
