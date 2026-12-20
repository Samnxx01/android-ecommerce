import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/app_metrics.dart';
import 'store_home.dart';
import 'contact_map.dart';
import 'product_catalog.dart';
import '../domain/store.dart';
import 'store_view_model.dart';
import '../../cart/presentation/cart_view_model.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/add_to_cart.dart';

class StorePage extends StatelessWidget {
  const StorePage({
    super.key,
    required this.path,
    required this.links,
    required this.select,
  });
  final String path;
  final List<(String, Uri)> links;
  final ValueChanged<Uri> select;
  static bool supports(Uri uri) =>
      uri.origin == 'https://mabsbygabs.com' &&
      const {
        '/public/render/home',
        '/public/render/productos',
        '/public/render/modelo-negocio',
        '/public/render/quienes-somos',
        '/public/render/contactanos',
      }.contains(uri.path.replaceFirst(RegExp(r'/$'), ''));

  @override
  Widget build(BuildContext context) {
    final normalized = path.replaceFirst(RegExp(r'/$'), '');
    if (normalized == '/public/render/home') {
      return StoreHome(
        links: links,
        select: select,
        details: (product) => _details(context, product),
      );
    }
    final catalog = normalized.endsWith('/productos');
    final business = normalized.endsWith('/modelo-negocio');
    final contact = normalized.endsWith('/contactanos');
    return ChangeNotifierProvider(
      create: (c) {
        final model = StoreViewModel(
          c.read<StoreRepository>(),
          catalog,
          business: business,
        );
        c.read<AppMetrics?>()?.observeScreen(
          catalog
              ? 'products'
              : business
              ? 'business'
              : contact
              ? 'contact'
              : 'company',
          model,
          () =>
              model.failed ||
              (catalog ? model.products != null : model.company != null),
        );
        return model..refresh();
      },
      child: Consumer<StoreViewModel>(
        builder: (context, vm, _) {
          final company = vm.company;
          if (catalog) {
            return ProductCatalog(
              model: vm,
              details: (product) => _details(context, product),
            );
          }
          final style = Theme.of(context).textTheme;
          final address = contact ? company?.address ?? '' : '';
          final sections = contact && company != null
              ? {
                  ...company.contacts,
                  if (address.isNotEmpty) 'Dirección': address,
                }
              : company?.sections;
          return RefreshIndicator(
            onRefresh: vm.refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        business
                            ? company?.title ?? 'Modelo de negocio'
                            : contact
                            ? 'Contáctanos'
                            : 'Quiénes somos',
                        style: style.headlineMedium,
                      ),
                      const SizedBox(height: 16),
                      if (vm.failed)
                        TextButton.icon(
                          onPressed: vm.refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('No se pudo cargar. Reintentar'),
                        )
                      else if (company == null)
                        const LinearProgressIndicator(),
                      if (sections != null && sections.isEmpty)
                        const Text('Sin información publicada.'),
                      if (sections != null)
                        for (final entry in sections.entries)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(entry.key, style: style.titleMedium),
                                const SizedBox(height: 6),
                                SelectableText(
                                  entry.value,
                                  style: style.bodyLarge,
                                ),
                              ],
                            ),
                          ),
                      if (address.isNotEmpty)
                        ContactMap(key: ValueKey(address), address: address),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

void _details(BuildContext context, Product product) {
  final style = Theme.of(context).textTheme;
  final cart = context.read<CartViewModel?>();
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 210, child: _Photo(product)),
            Text(product.name, style: style.headlineSmall),
            Text(product.price, style: style.titleMedium),
            const SizedBox(height: 16),
            Text(product.description),
            if (cart != null && product.id.isNotEmpty)
              AddToCart(
                cart: cart,
                productId: product.id,
                shades: [
                  for (final shade in product.shades)
                    Shade(shade.name, shade.value),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class _Photo extends StatelessWidget {
  const _Photo(this.product);
  final Product product;
  @override
  Widget build(BuildContext context) {
    const placeholder = Icon(Icons.inventory_2_outlined);
    final uri = product.image;
    if (uri == null) return placeholder;
    return Image.network(
      uri.toString(),
      fit: BoxFit.contain,
      cacheWidth: 480,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
