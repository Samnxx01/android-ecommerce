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

  Widget tile(BuildContext context, MenuItemRoute item, [String parent = '']) {
    final trail = "$parent/${item.name}:${item.uri ?? ''}";
    if (item.children.isEmpty) {
      return ListTile(
        leading: const Icon(Icons.description_outlined, size: 20),
        title: Text(item.name),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => open(context, item),
      );
    }
    return ExpansionTile(
      key: PageStorageKey(trail),
      title: Text(item.name),
      leading: const Icon(Icons.folder_outlined),
      childrenPadding: const EdgeInsets.only(left: 12),
      children: [
        if (item.uri != null)
          ListTile(
            title: Text('Abrir ${item.name}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(context, item),
          ),
        ...item.children.map((child) => tile(context, child, trail)),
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
                int count(List<MenuItemRoute> items) => items.fold<int>(
                  0,
                  (sum, item) =>
                      sum + (item.uri == null ? 0 : 1) + count(item.children),
                );
                return Card.filled(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  child: ListTile(
                    leading: const Icon(Icons.account_circle_outlined),
                    title: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('Rutas disponibles: ${count(routes)}'),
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
      buildTile: (item) => tile(context, item, drawer ? 'drawer' : 'body'),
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
  final Widget Function(MenuItemRoute) buildTile;
  @override
  State<_MenuSearch> createState() => _MenuSearchState();
}

class _MenuSearchState extends State<_MenuSearch> {
  String query = '';
  Iterable<MenuItemRoute> matches(List<MenuItemRoute> nodes) sync* {
    for (final node in nodes) {
      if (node.name.toLowerCase().contains(query) ||
          (node.uri?.path.toLowerCase().contains(query) ?? false)) {
        yield node;
      } else {
        yield* matches(node.children);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = query.isEmpty
        ? widget.items
        : matches(widget.items).toList();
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
                setState(() => query = value.trim().toLowerCase()),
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
                  itemBuilder: (_, i) => widget.buildTile(visible[i]),
                ),
        ),
      ],
    );
  }
}
