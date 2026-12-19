import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/home.dart';
import '../domain/store.dart';

class HomeCarousel extends StatefulWidget {
  const HomeCarousel({super.key, required this.banners, required this.select});
  final List<HomeBanner> banners;
  final ValueChanged<Uri> select;
  @override
  State<HomeCarousel> createState() => _HomeCarouselState();
}

class _HomeCarouselState extends State<HomeCarousel> {
  final controller = PageController();
  int index = 0;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      children: [
        AspectRatio(
          aspectRatio: 2.3,
          child: PageView.builder(
            controller: controller,
            onPageChanged: (i) => setState(() => index = i),
            itemCount: widget.banners.length,
            itemBuilder: (_, i) =>
                PromoTile(banner: widget.banners[i], select: widget.select),
          ),
        ),
        if (widget.banners.length > 1)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < widget.banners.length; i++)
                IconButton(
                  tooltip: 'Banner ${i + 1}',
                  onPressed: () => controller.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOut,
                  ),
                  icon: Icon(
                    Icons.circle,
                    size: i == index ? 13 : 9,
                    color: i == index
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

class PromoTile extends StatelessWidget {
  const PromoTile({super.key, required this.banner, required this.select});
  final HomeBanner banner;
  final ValueChanged<Uri> select;
  @override
  Widget build(BuildContext context) {
    final target = banner.target;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        alignment: Alignment.bottomLeft,
        children: [
          InkWell(
            onTap: target == null ? null : () => select(target),
            child: Image.network(
              banner.image.toString(),
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.cover,
              semanticLabel: banner.label,
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.image_outlined)),
            ),
          ),
          if (target != null && banner.label.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(10),
              child: FilledButton(
                onPressed: () => select(target),
                child: Text(
                  banner.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, required this.onTap});
  final HomeCategory category;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final size = math.min(148.0, (MediaQuery.sizeOf(context).width - 56) / 2);
    const fallback = Icon(Icons.shopping_bag_outlined, size: 36);
    return SizedBox(
      width: size,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Material(
              elevation: 3,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: SizedBox.square(
                dimension: size,
                child: category.image == null
                    ? fallback
                    : Image.network(
                        category.image.toString(),
                        fit: BoxFit.cover,
                        cacheWidth: 400,
                        errorBuilder: (_, _, _) => fallback,
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              category.name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class FeaturedGrid extends StatefulWidget {
  const FeaturedGrid({
    super.key,
    required this.products,
    required this.details,
  });
  final List<Product> products;
  final ValueChanged<Product> details;
  @override
  State<FeaturedGrid> createState() => _FeaturedGridState();
}

class _FeaturedGridState extends State<FeaturedGrid> {
  int start = 0;
  @override
  Widget build(BuildContext context) {
    final list = widget.products;
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Sin productos disponibles.'),
      );
    }
    final offset = start < list.length ? start : 0;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (_, constraints) {
        final columns = constraints.maxWidth >= 680
            ? 4
            : constraints.maxWidth < 270
            ? 1
            : 2;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Column(
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 16,
              children: [
                for (final item in list.skip(offset).take(4))
                  SizedBox(
                    width: width,
                    child: Material(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => widget.details(item),
                        child: Column(
                          children: [
                            AspectRatio(
                              aspectRatio: 0.85,
                              child: item.image == null
                                  ? const Icon(Icons.inventory_2_outlined)
                                  : Image.network(
                                      item.image.toString(),
                                      fit: BoxFit.cover,
                                      cacheWidth: 500,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.inventory_2_outlined,
                                      ),
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                              child: Column(
                                children: [
                                  Text(
                                    item.category,
                                    style: theme.textTheme.labelSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    item.name,
                                    style: theme.textTheme.titleSmall,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    item.price,
                                    style: theme.textTheme.titleMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                  TextButton(
                                    onPressed: () => widget.details(item),
                                    child: const Text('Ver detalles'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (list.length > 4)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Anteriores',
                    onPressed: offset > 0
                        ? () => setState(() => start = offset - 4)
                        : null,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Text('${offset ~/ 4 + 1} / ${(list.length / 4).ceil()}'),
                  IconButton(
                    tooltip: 'Siguientes',
                    onPressed: offset + 4 < list.length
                        ? () => setState(() => start = offset + 4)
                        : null,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ],
              ),
            const SizedBox(height: 18),
          ],
        );
      },
    );
  }
}
