import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/oversight.dart';
import 'oversight_view_model.dart';
import 'security_editor.dart';

class OversightPage extends StatelessWidget {
  const OversightPage({
    super.key,
    required this.view,
    required this.audit,
    required this.validate,
    required this.back,
  });
  final String view;
  final bool audit;
  final Future<bool> Function() validate;
  final VoidCallback back;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) =>
        OversightViewModel(c.read<OversightRepository>(), view, audit, validate)
          ..start(),
    child: Consumer<OversightViewModel>(
      builder: (context, vm, _) => Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: back),
          title: Text(audit ? 'Auditoría de vistas' : 'Seguridad web'),
          actions: [
            IconButton(
              tooltip: 'Actualizar',
              onPressed: vm.busy ? null : vm.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (vm.busy) const LinearProgressIndicator(),
                  if (vm.error case final message?) ...[
                    Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    TextButton(
                      onPressed: vm.busy ? null : vm.refresh,
                      child: const Text('Reintentar'),
                    ),
                  ],
                  if (vm.catalog case final catalog?) _AuditPanel(vm, catalog),
                  if (vm.security case final status?) _SecurityPanel(status),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String _date(BuildContext context, DateTime date) {
  final local = MaterialLocalizations.of(context);
  return '${local.formatShortDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class _SecurityPanel extends StatelessWidget {
  const _SecurityPanel(this.status);
  final SecurityStatus status;
  @override
  Widget build(BuildContext context) {
    final vm = context.read<OversightViewModel>();
    Future<void> edit([RequestLimit? rule]) async {
      final change = await showDialog<SecurityChange>(
        context: context,
        builder: (_) => SecurityEditor(status: status, rule: rule),
      );
      if (change == null || !context.mounted) return;
      final saved = await vm.save(status, change);
      if (saved && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuración guardada.')),
        );
      }
    }

    final groups = <String, List<RequestLimit>>{};
    for (final limit in status.limits) {
      (groups[limit.group] ??= []).add(limit);
    }
    final active = status.limits.where((l) => l.enabled).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Límites y alertas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (status.updated case final date?)
          Text('Último cambio · ${_date(context, date)}'),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                trailing: status.canEdit
                    ? IconButton(
                        tooltip: 'Editar alertas',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: vm.busy ? null : () => edit(),
                      )
                    : null,
                title: Text(
                  status.alerts ? 'Alertas activas' : 'Alertas desactivadas',
                ),
                subtitle: Text(
                  [
                    if (status.alerts &&
                        status.threshold != null &&
                        status.minutes != null)
                      '${status.threshold} eventos en ${status.minutes} min',
                    if (status.alerts && status.cooldown != null)
                      'Pausa de ${status.cooldown} min',
                    '${status.recipients} destinatarios',
                  ].join(' · '),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.monitor_heart_outlined),
                title: const Text('New Relic del servidor'),
                subtitle: Text(
                  !status.telemetry
                      ? 'Deshabilitado'
                      : status.connected
                      ? 'Conectado'
                      : 'Sin conexión',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '$active de ${status.limits.length} límites activos',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('${status.exceptions} direcciones IP excluidas'),
        for (final entry in groups.entries)
          ExpansionTile(
            title: Text(entry.key),
            children: [
              for (final rule in entry.value)
                ListTile(
                  title: Text(rule.label),
                  onTap: status.canEdit && !vm.busy ? () => edit(rule) : null,
                  leading: status.canEdit
                      ? const Icon(Icons.edit_outlined, size: 18)
                      : null,
                  subtitle: Text(rule.enabled ? 'Activo' : 'Inactivo'),
                  trailing: Text(
                    rule.limit == null || rule.minutes == null
                        ? 'Sin definir'
                        : '${rule.limit} / ${rule.minutes} min',
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _AuditPanel extends StatelessWidget {
  const _AuditPanel(this.vm, this.catalog);
  final OversightViewModel vm;
  final AuditCatalog catalog;
  @override
  Widget build(BuildContext context) {
    final view = vm.selected;
    final results = vm.results;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (catalog.views.isNotEmpty)
          Card(
            child: ExpansionTile(
              title: const Text('Vistas y formularios'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                _choice(
                  'Vista',
                  vm.selected,
                  catalog.views,
                  (v) => '${v.name} · ${v.path}',
                  vm.select,
                ),
                if (view != null) ...[
                  Text(
                    view.associated
                        ? 'Vista asociada a Gobernanza'
                        : 'Sin asociación de Gobernanza',
                  ),
                  if (view.forms.isNotEmpty)
                    _choice(
                      'Formulario',
                      vm.form,
                      view.forms,
                      (f) => f.name,
                      vm.selectForm,
                    ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final button in [
                        ...?vm.form?.buttons,
                        ...view.buttons,
                      ])
                        ActionChip(
                          label: Text(button.title),
                          tooltip:
                              '${button.method} · ${button.associated ? "Asociado" : "Sin asociación"}',
                          onPressed: vm.busy
                              ? null
                              : () => vm.filter(
                                  byAction: AuditAction.forMethod(
                                    button.method,
                                  ),
                                ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'Historial del tenant',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text(
          'El historial se filtra por entidad y acción. Los botones del formulario seleccionan una acción.',
        ),
        _choice(
          'Entidad',
          vm.entity,
          ['', ...catalog.entities],
          (s) => s.isEmpty ? 'Todas las entidades' : s,
          (e) => vm.filter(byEntity: e),
        ),
        _choice(
          'Acción',
          vm.action,
          AuditAction.values,
          (a) => a.label,
          (a) => vm.filter(byAction: a),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.search),
          onPressed: vm.busy ? null : () => vm.search(),
          label: const Text('Consultar historial'),
        ),
        if (results != null) ...[
          const SizedBox(height: 16),
          Text(
            results.total == 0
                ? 'Sin eventos para estos filtros.'
                : '${results.total} eventos',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final row in results.records)
            Card(
              child: ExpansionTile(
                key: ObjectKey(row),
                title: Text('${row.action} · ${row.entity}'),
                subtitle: Text(
                  [
                    row.actor,
                    if (row.date != null) _date(context, row.date!),
                  ].join('\n'),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (row.id.isNotEmpty) SelectableText('ID · ${row.id}'),
                  if (row.changes.isEmpty)
                    const Text('Sin cambios en los campos visibles.'),
                  for (final change in row.changes)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(change.field),
                      subtitle: Text('${change.before} → ${change.after}'),
                    ),
                ],
              ),
            ),
          if (results.pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Anterior',
                  onPressed: vm.busy || results.page <= 1
                      ? null
                      : () => vm.search(results.page - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Flexible(
                  child: Text('Página ${results.page} de ${results.pages}'),
                ),
                IconButton(
                  tooltip: 'Siguiente',
                  onPressed: vm.busy || results.page >= results.pages
                      ? null
                      : () => vm.search(results.page + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _choice<T>(
    String label,
    T? current,
    List<T> options,
    String Function(T) name,
    ValueChanged<T> select,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          isExpanded: true,
          isDense: true,
          value: current,
          hint: const Text('Seleccionar'),
          items: [
            for (final item in options)
              DropdownMenuItem(
                value: item,
                child: Text(name(item), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: vm.busy
              ? null
              : (value) {
                  if (value != null) select(value);
                },
        ),
      ),
    ),
  );
}
