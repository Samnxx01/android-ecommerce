import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/routes.dart';
import 'routes_view_model.dart';
import 'route_editor.dart';

class RoutesPage extends StatelessWidget {
  const RoutesPage({
    super.key,
    required this.view,
    required this.validate,
    required this.back,
    required this.reloadMenu,
  });
  final String view;
  final Future<bool> Function() validate;
  final Future<void> Function() reloadMenu;
  final VoidCallback back;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) =>
        RoutesViewModel(c.read<RoutesRepository>(), view, validate, reloadMenu)
          ..load(),
    child: _Routes(back),
  );
}

class _Routes extends StatefulWidget {
  const _Routes(this.back);
  final VoidCallback back;
  @override
  State<_Routes> createState() => _RoutesState();
}

class _RoutesState extends State<_Routes> {
  String query = '';
  Future<void> change(RouteCommand command, [RouteEntry? row]) async {
    final vm = context.read<RoutesViewModel>();
    if (!vm.allowed(command, row)) return;
    RouteChange? draft = RouteChange(command, row);
    RouteForm? form;
    if (command == RouteCommand.create || command == RouteCommand.edit) {
      form = await vm.form(command, row);
      if (!mounted || form == null || !vm.allowed(command, row)) return;
      final editor = RouteEditor(catalog: vm.data!, row: row, form: form);
      draft = await showModalBottomSheet<RouteChange>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => editor,
      );
    }
    if (!mounted || draft == null || !vm.allowed(command, row)) return;
    final pending = draft;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(command.label),
        content: SingleChildScrollView(
          child: Text(
            [
              if (row != null) '${row.field("name")} · ${row.field("path")}',
              for (final f in pending.fields.entries)
                '${f.key} · ${f.value.isEmpty ? "Sin valor" : form?.options[f.key]?[f.value] ?? f.value}',
              for (final g in pending.grants.entries)
                '${g.key} · ${g.value.isEmpty ? "Sin asignaciones" : g.value.map((id) => form?.options[g.key]?[id] ?? id).join(", ")}',
              if (command == RouteCommand.remove) 'La eliminación es permanente y puede afectar a los nodos hijos.',
              if (command == RouteCommand.disable ||
                  command == RouteCommand.retire)
                'La ruta dejará de estar disponible.',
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
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) await vm.submit(pending);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<RoutesViewModel>();
    final data = vm.data;
    final rows =
        data?.rows
            .where(
              (r) => [
                'name',
                'path',
                'component',
              ].any((k) => r.field(k).toLowerCase().contains(query)),
            )
            .toList() ??
        [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de rutas'),
        leading: BackButton(onPressed: widget.back),
        actions: [
          IconButton(
            onPressed: vm.busy ? null : vm.load,
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    onChanged: (s) =>
                        setState(() => query = s.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      labelText: 'Buscar ruta o componente',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                if (vm.busy) const LinearProgressIndicator(),
                if (vm.error != null || vm.notice != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text([?vm.notice, ?vm.error].join('\n')),
                  ),
                if (data != null)
                  ListTile(
                    title: Text('${rows.length} rutas'),
                    trailing: vm.allowed(RouteCommand.create)
                        ? FilledButton.icon(
                            icon: const Icon(Icons.add),
                            onPressed: () => change(RouteCommand.create),
                            label: const Text('Crear ruta'),
                          )
                        : null,
                  ),
                Expanded(
                  child: ListView.builder(
                    itemCount: rows.length,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemBuilder: (c, i) {
                      final r = rows[i];
                      final parent = data!.resolve(r.field('padreId'));
                      return Card.filled(
                        child: ExpansionTile(
                          key: ValueKey(r.id),
                          title: Text(r.field('name')),
                          subtitle: Text(r.field('path')),
                          leading: Icon(
                            r.active
                                ? Icons.check_circle_outline
                                : Icons.pause_circle_outline,
                          ),
                          expandedCrossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          childrenPadding: const EdgeInsets.all(14),
                          children: [
                            Text(r.active ? 'Activa' : 'Inactiva'),
                            Text('Componente · ${r.field("component")}'),
                            Text(
                              'Padre · ${parent?.field("name") ?? (r.field("padreId").isEmpty ? "Raíz" : r.field("padreId"))}',
                            ),
                            Text('Orden · ${r.field("order")}'),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final cmd in RouteCommand.values)
                                  if (vm.allowed(cmd, r))
                                    OutlinedButton(
                                      onPressed: () => change(cmd, r),
                                      child: Text(cmd.label),
                                    ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
