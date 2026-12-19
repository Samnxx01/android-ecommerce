import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/menu.dart';
import 'menu_view_model.dart';

/// Read-only view of the routes actually assigned to the current account.
class AccessPage extends StatefulWidget {
  const AccessPage({
    super.key,
    required this.title,
    required this.items,
    required this.open,
    required this.back,
    required this.web,
    required this.dashboard,
    this.onUsers,
  });
  final String title;
  final List<MenuItemRoute> items;
  final ValueChanged<Uri> open;
  final VoidCallback back, web;
  final bool dashboard;
  final VoidCallback? onUsers;
  @override
  State<AccessPage> createState() => _AccessPageState();
}

class _AccessPageState extends State<AccessPage> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final all = MenuItemRoute.destinations(widget.items).toList();
    final routes = all
        .where(
          (item) => [
            item.name,
            item.component,
            item.uri!.path,
          ].any((s) => s.toLowerCase().contains(query)),
        )
        .toList();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: BackButton(onPressed: widget.back),
        actions: [
          IconButton(
            tooltip: 'Ver versión web',
            onPressed: widget.web,
            icon: const Icon(Icons.language),
          ),
          IconButton(
            tooltip: 'Actualizar accesos',
            onPressed: context.read<MenuViewModel>().refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.dashboard
                  ? 'Resumen de mis accesos'
                  : 'Rutas de mi cuenta',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (widget.onUsers != null)
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('Usuarios'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.onUsers,
              ),
            if (widget.dashboard)
              Card.filled(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${all.length} rutas disponibles',
                        style: theme.textTheme.titleMedium,
                      ),
                      for (final group in widget.items.where(
                        (e) => e.children.isNotEmpty,
                      ))
                        Builder(
                          builder: (_) {
                            final count = MenuItemRoute.destinations([group])
                                .length;
                            return Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text(group.name)),
                                      Text('$count'),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                    value: all.isEmpty ? 0 : count / all.length,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Buscar rutas',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (s) =>
                    setState(() => query = s.trim().toLowerCase()),
              ),
            ),
            if (routes.isEmpty) const Center(child: Text('Sin resultados')),
            for (final route in routes)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(route.name),
                subtitle: Text(route.uri!.path),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.open(route.uri!),
              ),
          ],
        ),
      ),
    );
  }
}
