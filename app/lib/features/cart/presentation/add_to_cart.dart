import 'package:material_ui/material_ui.dart';

import '../domain/cart.dart';
import 'cart_view_model.dart';

class AddToCart extends StatefulWidget {
  const AddToCart({
    super.key,
    required this.cart,
    required this.productId,
    required this.shades,
  });
  final CartViewModel cart;
  final String productId;
  final List<Shade> shades;
  @override
  State<AddToCart> createState() => _AddToCartState();
}

class _AddToCartState extends State<AddToCart> {
  int quantity = 1;
  late Shade? shade = widget.shades.length == 1 ? widget.shades.first : null;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.cart,
    builder: (context, _) {
      final vm = widget.cart;
      final ready = !vm.busy && (widget.shades.isEmpty || shade != null);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          if (widget.shades.isNotEmpty) ...[
            const Text('Elige un tono'),
            Wrap(
              spacing: 8,
              children: [
                for (final option in widget.shades)
                  ChoiceChip(
                    label: Text(option.name),
                    selected: shade == option,
                    onSelected: vm.busy
                        ? null
                        : (_) => setState(() => shade = option),
                  ),
              ],
            ),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Disminuir cantidad',
                onPressed: vm.busy || quantity == 1
                    ? null
                    : () => setState(() => quantity--),
                icon: const Icon(Icons.remove),
              ),
              Text('$quantity', style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                tooltip: 'Aumentar cantidad',
                onPressed: vm.busy ? null : () => setState(() => quantity++),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (vm.error != null) ...[
            Text(
              vm.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            OutlinedButton(
              onPressed: vm.busy ? null : vm.refresh,
              child: const Text('Actualizar carrito'),
            ),
          ] else
            FilledButton.icon(
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(vm.busy ? 'Actualizando…' : 'Agregar al carrito'),
              onPressed: !ready
                  ? null
                  : () async {
                      final added = await vm.add(
                        widget.productId,
                        quantity,
                        shade,
                      );
                      if (!context.mounted || !added) return;
                      final messenger = ScaffoldMessenger.of(context);
                      Navigator.pop(context);
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Producto agregado al carrito.'),
                        ),
                      );
                    },
            ),
        ],
      );
    },
  );
}
