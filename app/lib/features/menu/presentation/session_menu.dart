import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../widgets/brand_loader.dart';
import '../domain/menu.dart';
import '../domain/native_route.dart';
import 'menu_view_model.dart';

class SessionMenu extends StatelessWidget {
  const SessionMenu({
    super.key,
    required this.email,
    required this.logout,
    required this.launch,
    this.onExplore,
    this.onProfile,
  });
  final VoidCallback? onExplore;
  final VoidCallback? onProfile;
  final String email;
  final VoidCallback? logout;
  final Future<void> Function(Uri) launch;
  Future<void> open(BuildContext context, MenuItemRoute item) async {
    final uri = item.uri;
    if (uri == null || uri.origin != 'https://mabsbygabs.com') return;
    try {
      await launch(uri);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el módulo.')),
      );
    }
  }

  IconData _icon(MenuItemRoute item) {
    final label = NativeRoute.key(item.name);
    return switch (label) {
      'vistasprivadas' || 'vistaspublicas' => Icons.visibility_outlined,
      'inventario' ||
      'inventariofisico' ||
      'inventarios' => Icons.inventory_2_outlined,
      'permisosdeformularios' || 'seguridadweb' => Icons.shield_outlined,
      'parametros' ||
      'parametrizarbotones' ||
      'parametrosmodelonegocio' ||
      'configuraciondian' ||
      'configuracionarbol' => Icons.tune,
      'productospublicos' ||
      'productopublicos' ||
      'ventasproductos' => Icons.storefront_outlined,
      'pedidoscar' || 'auditoriavistas' => Icons.assignment_outlined,
      'terceros' || 'perfilcliente' => Icons.people_outline,
      'carritodecompras' => Icons.shopping_cart_outlined,
      'paletasdecoloresweb' => Icons.palette_outlined,
      'disenocorreos' => Icons.mail_outline,
      'disenopublicidadweb' => Icons.language,
      'dashboardadmin' ||
      'dashboardventas' ||
      'dashboarddereferidos' => Icons.dashboard_outlined,
      'multinivel' || 'parametrosreferidos' => Icons.layers_outlined,
      'contable' ||
      'reglascontables' ||
      'comprobantescontables' => Icons.account_balance_outlined,
      'dian' ||
      'consultarfacturaelectronica' ||
      'facturacion' => Icons.receipt_long_outlined,
      'metodopago' || 'portaldepago' => Icons.credit_card,
      'generadorenlace' => Icons.link,
      'rutasdinamicas' => Icons.account_tree_outlined,
      'bdconexion' => Icons.storage,
      _ =>
        item.children.isEmpty
            ? Icons.description_outlined
            : Icons.folder_outlined,
    };
  }

  Widget tile(
    BuildContext context,
    MenuItemRoute item,
    String parent, {
    String? branch,
  }) {
    final trail = "$parent/${item.name}:${item.uri ?? ''}";
    final colors = Theme.of(context).colorScheme;
    final leading = Icon(_icon(item), size: 19);
    final subtitle = branch == null
        ? null
        : Text('En $branch', style: Theme.of(context).textTheme.bodySmall);
    const padding = EdgeInsets.symmetric(horizontal: 12);
    if (item.children.isEmpty) {
      return ListTile(
        contentPadding: padding,
        minLeadingWidth: 22,
        horizontalTitleGap: 10,
        leading: leading,
        title: Text(item.name),
        subtitle: subtitle,
        onTap: () => open(context, item),
      );
    }
    return ExpansionTile(
      key: PageStorageKey(trail),
      tilePadding: padding,
      title: Text(item.name),
      subtitle: subtitle,
      leading: leading,
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: colors.outlineVariant)),
            ),
            child: Column(
              children: [
                if (item.uri != null)
                  ListTile(
                    title: Text('Abrir ${item.name}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(context, item),
                  ),
                for (final child in item.children) tile(context, child, trail),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis módulos'),
      actions: [
        if (onProfile != null)
          IconButton(
            tooltip: 'Mi perfil',
            onPressed: onProfile,
            icon: const Icon(Icons.account_circle_outlined),
          ),
        IconButton(
          tooltip: 'Actualizar menú',
          onPressed: context.read<MenuViewModel>().refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    drawer: Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(email, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (onExplore != null)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: const Text('Explorar tienda'),
                onTap: () {
                  Navigator.pop(context);
                  onExplore!();
                },
              ),
            const Divider(),
            Expanded(child: links(context, drawer: true)),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar sesión'),
              onTap: logout,
            ),
          ],
        ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (onExplore != null)
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Explorar tienda'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onExplore,
            ),
          if (onExplore != null)
            Consumer<MenuViewModel>(
              builder: (context, vm, _) {
                final routes = vm.items;
                if (routes == null) return const SizedBox.shrink();
                final count = MenuItemRoute.destinations(routes).length;
                return Card.filled(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  child: ListTile(
                    leading: const Icon(Icons.account_circle_outlined),
                    title: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('Rutas disponibles: $count'),
                    trailing: kDebugMode
                        ? IconButton(
                            tooltip: 'Revisar jerarquía',
                            icon: const Icon(Icons.account_tree_outlined),
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              builder: (_) => ListenableBuilder(
                                listenable: vm,
                                builder: (_, _) =>
                                    _RouteReview(vm.items ?? const []),
                              ),
                            ),
                          )
                        : null,
                  ),
                );
              },
            ),
          Expanded(child: links(context)),
          TextButton.icon(
            onPressed: logout,
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ),
    ),
  );

  Widget links(BuildContext context, {bool drawer = false}) {
    final vm = context.watch<MenuViewModel>();
    final items = vm.items;
    if (items == null && !vm.failed) {
      return const Center(child: BrandLoader());
    }
    if (items == null || items.isEmpty) {
      return Center(
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              vm.error ?? 'No tienes módulos asignados.',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: context.read<MenuViewModel>().refresh,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    return _MenuSearch(
      items: NativeRoute.groupLoose(items),
      drawer: drawer,
      buildTile: (item, branch) =>
          tile(context, item, drawer ? 'drawer' : 'body', branch: branch),
    );
  }
}

// Show the same grouped paths as the drawer, without query parameters.
class _RouteReview extends StatelessWidget {
  const _RouteReview(this.items);
  final List<MenuItemRoute> items;

  Iterable<({String trail, String path, bool mapped})> entries(
    List<MenuItemRoute> nodes, [
    String prefix = '',
  ]) sync* {
    for (final node in nodes) {
      final trail = '$prefix${node.name}';
      final uri = node.uri;
      if (uri != null) {
        final target = NativeRoute.resolve(node);
        final mapped =
            target.section != null ||
            target.page != null ||
            target.admin != null ||
            target.inventory != null ||
            target.store != null;
        yield (trail: trail, path: uri.path, mapped: mapped);
      }
      yield* entries(node.children, '$trail › ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = entries(NativeRoute.groupLoose(items)).toList();
    final pending = rows.where((r) => !r.mapped).length;
    return FractionallySizedBox(
      heightFactor: .82,
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: const Text('Jerarquía del menú'),
              subtitle: Text(
                '${rows.length} rutas · $pending sin pantalla nativa',
              ),
              trailing: const CloseButton(),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  return ListTile(
                    leading: Icon(
                      row.mapped
                          ? Icons.check_circle_outline
                          : Icons.warning_amber,
                      semanticLabel: row.mapped
                          ? 'Pantalla nativa'
                          : 'Sin pantalla nativa',
                    ),
                    title: Text(row.trail),
                    subtitle: Text(row.path),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuSearch extends StatefulWidget {
  final bool drawer;
  const _MenuSearch({
    required this.drawer,
    required this.items,
    required this.buildTile,
  });
  final List<MenuItemRoute> items;
  final Widget Function(MenuItemRoute, String?) buildTile;
  @override
  State<_MenuSearch> createState() => _MenuSearchState();
}

class _MenuSearchState extends State<_MenuSearch> {
  String query = '';
  Iterable<({MenuItemRoute item, String? branch})> matches(
    List<MenuItemRoute> nodes, [
    String? branch,
  ]) sync* {
    for (final node in nodes) {
      if (query.isEmpty ||
          NativeRoute.key(node.name).contains(query) ||
          NativeRoute.key(node.uri?.path ?? '').contains(query)) {
        yield (item: node, branch: branch);
      } else {
        yield* matches(
          node.children,
          branch == null ? node.name : '$branch › ${node.name}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = matches(widget.items).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Filtrar formularios por nombre o ruta',
              isDense: true,
            ),
            onChanged: (value) =>
                setState(() => query = NativeRoute.key(value)),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const Center(child: Text('Sin resultados'))
              : ListView.builder(
                  key: query.isEmpty
                      ? PageStorageKey(widget.drawer)
                      : ValueKey(query),
                  itemCount: visible.length,
                  itemBuilder: (_, i) =>
                      widget.buildTile(visible[i].item, visible[i].branch),
                ),
        ),
      ],
    );
  }
}
