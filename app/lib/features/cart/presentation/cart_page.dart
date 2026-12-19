import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'cart_view_model.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key, required this.back, required this.checkout});
  final VoidCallback back, checkout;
  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CartViewModel>();
    final cart = vm.cart;
    final style = Theme.of(context).textTheme;
    String money(num amount) {
      final parts = amount.toString().split('.');
      final whole = parts.first.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'),
        (m) => '${m[1]}.',
      );
      final fraction = parts.length > 1 && parts.last != '0'
          ? ',${parts.last}'
          : '';
      return '$whole$fraction ${cart?.currency ?? ''}'.trim();
    }

    return Column(
      children: [
        ListTile(
          leading: BackButton(onPressed: back),
          title: Text('Mi carrito', style: style.titleLarge),
          trailing: IconButton(
            tooltip: 'Actualizar carrito',
            onPressed: vm.busy ? null : vm.refresh,
            icon: const Icon(Icons.refresh),
          ),
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              vm.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: cart == null
              ? const SizedBox.shrink()
              : cart.lines.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.shopping_bag_outlined, size: 52),
                      const SizedBox(height: 12),
                      Text('Tu carrito está vacío', style: style.titleMedium),
                      TextButton(
                        onPressed: back,
                        child: const Text('Seguir explorando'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: cart.lines.length,
                  itemBuilder: (context, index) {
                    final line = cart.lines[index];
                    final locked = vm.busy || vm.error != null;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(line.name, style: style.titleMedium),
                            if (line.shade.isNotEmpty) Text(line.shade),
                            if (!line.available)
                              const Text('Disponibilidad insuficiente'),
                            if (line.amount != null)
                              Text(
                                money(line.amount!),
                                style: style.titleSmall,
                              ),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'Disminuir cantidad',
                                  onPressed: locked || line.quantity <= 1
                                      ? null
                                      : () =>
                                            vm.change(line, line.quantity - 1),
                                  icon: const Icon(Icons.remove),
                                ),
                                Text(
                                  '${line.quantity}',
                                  style: style.titleMedium,
                                ),
                                IconButton(
                                  tooltip: 'Aumentar cantidad',
                                  onPressed: locked || !line.canIncrease
                                      ? null
                                      : () =>
                                            vm.change(line, line.quantity + 1),
                                  icon: const Icon(Icons.add),
                                ),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'Quitar del carrito',
                                  onPressed: locked
                                      ? null
                                      : () => vm.remove(line),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (cart != null && cart.lines.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (cart.total != null)
                  Text(
                    'Total · ${money(cart.total!)}',
                    style: style.titleLarge,
                  ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: vm.busy || vm.error != null || !cart.canCheckout
                      ? null
                      : checkout,
                  child: const Text('Continuar en la web'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
