import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import '../../../theme/presentation/palette_view_model.dart';
import '../domain/store.dart';
import 'store_view_model.dart';

class ProductCatalog extends StatelessWidget {
  const ProductCatalog({super.key, required this.model, required this.details});

  final StoreViewModel model;
  final ValueChanged<Product> details;

  @override
  Widget build(BuildContext context) {
    final matches = model.products;
    const size = StoreViewModel.pageSize;
    final products = matches?.skip(model.page * size).take(size).toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1420),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 1024
                ? 4
                : width >= 768
                ? 3
                : width < 300
                ? 1
                : 2;
            final gap = width >= 640 ? 24.0 : 14.0;
            final inset = width >= 640 ? 24.0 : 16.0;
            return RefreshIndicator(
              onRefresh: () async {
                final palette = context.read<PaletteViewModel?>();
                await Future.wait([
                  model.refresh(),
                  if (palette != null) palette.refresh(),
                ]);
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(inset, 24, inset, gap + 6),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Nuestros Productos',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontSize: width < 640 ? 27 : 32,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                          ),
                          const SizedBox(height: 22),
                          if (model.failed)
                            TextButton.icon(
                              onPressed: model.refresh,
                              icon: const Icon(Icons.refresh),
                              label: const Text(
                                'No se pudo cargar. Reintentar',
                              ),
                            )
                          else if (products == null)
                            const LinearProgressIndicator(),
                          if (matches != null)
                            _CatalogControls(
                              model: model,
                              count: matches.length,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (products != null && products.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            const Text('Sin productos para mostrar.'),
                            TextButton(
                              onPressed: model.resetFilters,
                              child: const Text('Limpiar filtros'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (products != null)
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      sliver: SliverList.builder(
                        itemCount: (products.length + columns - 1) ~/ columns,
                        itemBuilder: (context, row) {
                          final start = row * columns;
                          return Padding(
                            padding: EdgeInsets.only(bottom: gap),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var i = 0; i < columns; i++) ...[
                                  if (i > 0) SizedBox(width: gap),
                                  Expanded(
                                    child: start + i < products.length
                                        ? _ProductCard(
                                            product: products[start + i],
                                            details: details,
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  if (matches != null && matches.length > size)
                    SliverToBoxAdapter(
                      child: Builder(
                        builder: (context) {
                          void go(int next) {
                            model.changePage(next);
                            Scrollable.of(context).position.jumpTo(0);
                          }

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: 'Anterior',
                                  onPressed: model.page > 0
                                      ? () => go(model.page - 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                Text(
                                  'Página ${model.page + 1} de ${(matches.length / size).ceil()}',
                                ),
                                IconButton(
                                  tooltip: 'Siguiente',
                                  onPressed:
                                      (model.page + 1) * size < matches.length
                                      ? () => go(model.page + 1)
                                      : null,
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.details});
  final Product product;
  final ValueChanged<Product> details;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 640;
    final uri = product.image;
    const placeholder = Center(child: Icon(Icons.image_outlined, size: 34));
    return Material(
      color: colors.surfaceContainerHighest,
      textStyle: TextStyle(color: colors.onSurfaceVariant),
      child: InkWell(
        onTap: () => details(product),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 0.82,
              child: ColoredBox(
                color: colors.surfaceContainerHighest,
                child: uri == null
                    ? placeholder
                    : Image.network(
                        uri.toString(),
                        fit: BoxFit.cover,
                        cacheWidth: 720,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => placeholder,
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 18,
                compact ? 14 : 24,
                compact ? 8 : 18,
                16,
              ),
              child: Column(
                children: [
                  Text(
                    product.category.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      letterSpacing: 0.65,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    product.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 15 : 18,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    product.description,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 11 : 13,
                      height: 1.38,
                      letterSpacing: 0,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    product.price,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: compact ? 16 : 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogControls extends StatelessWidget {
  const _CatalogControls({required this.model, required this.count});
  final StoreViewModel model;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(7);
    final outline = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    final filters = Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final entry in {'': 'Todos', ...model.categories}.entries)
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(52, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: radius),
              side: BorderSide(
                color: model.category == entry.key
                    ? colors.secondary
                    : colors.outlineVariant,
              ),
              foregroundColor: model.category == entry.key
                  ? colors.onSecondary
                  : colors.onSurfaceVariant,
              backgroundColor: model.category == entry.key
                  ? colors.secondary
                  : colors.surfaceContainerHighest,
              elevation: model.category == entry.key ? 2 : 0,
            ),
            onPressed: () => model.chooseCategory(entry.key),
            child: Text(entry.value),
          ),
      ],
    );
    final sort = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 6,
      children: [
        Text('Ordenar por:', style: theme.textTheme.titleSmall),
        Container(
          width: 196,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: radius,
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<CatalogOrder>(
              icon: const Icon(Icons.keyboard_arrow_down, size: 18),
              isExpanded: true,
              value: model.order,
              style: theme.textTheme.bodyMedium,
              onChanged: (value) {
                if (value != null) model.sortBy(value);
              },
              items: [
                for (final order in CatalogOrder.values)
                  DropdownMenuItem(value: order, child: Text(order.label)),
              ],
            ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Buscar productos', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 635),
          child: TextField(
            key: ValueKey(model.resetVersion),
            onChanged: model.search,
            textInputAction: TextInputAction.search,
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 21),
              hintText: 'Busca por nombre o descripción...',
              isDense: true,
              fillColor: colors.surface,
              enabledBorder: outline,
              focusedBorder: outline.copyWith(
                borderSide: BorderSide(color: colors.primary),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          count == 1 ? '1 producto encontrado' : '$count productos encontrados',
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 940) {
              return Row(
                children: [
                  Expanded(child: filters),
                  const SizedBox(width: 16),
                  sort,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [filters, const SizedBox(height: 12), sort],
            );
          },
        ),
      ],
    );
  }
}
