import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/app_metrics.dart';
import '../../../widgets/brand_loader.dart';
import '../../auth/domain/login_logo.dart';
import '../domain/home.dart';
import '../domain/store.dart';
import 'home_view_model.dart';
import 'home_sections.dart';

class StoreHome extends StatefulWidget {
  const StoreHome({
    super.key,
    required this.links,
    required this.select,
    required this.details,
  });
  final List<(String, Uri)> links;
  final ValueChanged<Uri> select;
  final ValueChanged<Product> details;
  @override
  State<StoreHome> createState() => _StoreHomeState();
}

class _StoreHomeState extends State<StoreHome> {
  final _products = GlobalKey();
  late final Future<Uint8List?>? logo;

  @override
  void initState() {
    super.initState();
    // Start the logo request alongside the home sections.
    logo = context.read<LoginLogo?>()?.load().onError((_, _) => null);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.links
        .where((e) => e.$2.path.endsWith('/productos'))
        .firstOrNull;
    final theme = Theme.of(context);
    final header = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.18,
    );
    return ChangeNotifierProvider(
      create: (c) {
        final model = HomeViewModel(c.read<HomeRepository>());
        final metrics = c.read<AppMetrics?>();
        metrics?.observeScreen(
          'home',
          model,
          () => model.content != null || model.failed,
        );
        metrics?.observeScreen(
          'homeProducts',
          model,
          () =>
              (model.content != null && !model.loadingProducts) || model.failed,
        );
        return model..refresh();
      },
      child: Consumer<HomeViewModel>(
        builder: (context, vm, _) {
          final data = vm.content;
          if (data == null && !vm.failed) return const BrandLoader();
          return RefreshIndicator(
            onRefresh: vm.refresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 840),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            FutureBuilder<Uint8List?>(
                              future: logo,
                              builder: (_, snap) {
                                final bytes = snap.data;
                                if (bytes == null) {
                                  return const SizedBox(height: 48);
                                }
                                return Image.memory(
                                  bytes,
                                  width: 90,
                                  height: 48,
                                  fit: BoxFit.contain,
                                  semanticLabel: 'Logo corporativo',
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                );
                              },
                            ),
                            const Spacer(),
                            if (catalog != null)
                              TextButton.icon(
                                onPressed: () => widget.select(catalog.$2),
                                icon: const Icon(Icons.storefront_outlined),
                                label: const Text('Catálogo'),
                              ),
                          ],
                        ),
                      ),
                      if (vm.failed)
                        TextButton.icon(
                          onPressed: vm.refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text(
                            'No se pudo cargar Inicio. Reintentar',
                          ),
                        ),
                      if (data != null) ...[
                        if (data.banners.isNotEmpty)
                          HomeCarousel(
                            key: ValueKey(data.banners.first.image),
                            banners: data.banners,
                            select: widget.select,
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (data.categories.isNotEmpty) ...[
                                Text(
                                  'Soluciones a tus necesidades',
                                  style: header,
                                ),
                                const SizedBox(height: 20),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 12,
                                  runSpacing: 20,
                                  children: [
                                    for (final category in data.categories)
                                      CategoryTile(
                                        category: category,
                                        onTap: () {
                                          vm.filter(category.id);
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                                final target =
                                                    _products.currentContext;
                                                if (target != null) {
                                                  Scrollable.ensureVisible(
                                                    target,
                                                    duration: const Duration(
                                                      milliseconds: 350,
                                                    ),
                                                    curve: Curves.easeOut,
                                                  );
                                                }
                                              });
                                        },
                                      ),
                                  ],
                                ),
                              ],
                              if (data.heading.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 36),
                                  child: Text(
                                    data.heading,
                                    textAlign: TextAlign.center,
                                    style: header,
                                  ),
                                ),
                              if (data.message.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Text(
                                    data.message,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 32),
                              Text(
                                'Productos destacados',
                                key: _products,
                                style: header,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                children: [
                                  ChoiceChip(
                                    label: const Text('Todas'),
                                    selected: vm.selected == null,
                                    onSelected: (_) => vm.filter(null),
                                  ),
                                  for (final c in data.categories)
                                    ChoiceChip(
                                      label: Text(c.name),
                                      selected: vm.selected == c.id,
                                      onSelected: (_) => vm.filter(c.id),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (vm.loadingProducts)
                                const LinearProgressIndicator()
                              else
                                FeaturedGrid(
                                  key: ValueKey(vm.selected),
                                  products: vm.visible,
                                  details: widget.details,
                                ),
                              if (catalog != null)
                                Center(
                                  child: FilledButton(
                                    onPressed: () => widget.select(catalog.$2),
                                    child: const Text(
                                      'Ver todos los productos',
                                    ),
                                  ),
                                ),
                              for (final promo in data.promotions)
                                Padding(
                                  padding: const EdgeInsets.only(top: 20),
                                  child: Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        InkWell(
                                          onTap: promo.target == null
                                              ? null
                                              : () => widget.select(
                                                  promo.target!,
                                                ),
                                          child: Image.network(
                                            promo.image.toString(),
                                            fit: BoxFit.fitWidth,
                                            semanticLabel: promo.label,
                                            errorBuilder: (_, _, _) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                        if (promo.target != null &&
                                            promo.label.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: FilledButton(
                                                onPressed: () => widget.select(
                                                  promo.target!,
                                                ),
                                                child: Text(promo.label),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (widget.links.isNotEmpty)
                          ColoredBox(
                            color: theme.colorScheme.surfaceContainer,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Enlaces rápidos',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Wrap(
                                    children: [
                                      for (final (label, uri) in widget.links)
                                        TextButton(
                                          onPressed: () => widget.select(uri),
                                          child: Text(label),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
