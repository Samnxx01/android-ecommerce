import 'package:material_ui/material_ui.dart';

import '../domain/governance.dart';

class GovernanceEditor extends StatefulWidget {
  const GovernanceEditor({
    super.key,
    required this.action,
    required this.row,
    required this.tenant,
    required this.panel,
    required this.error,
    required this.busy,
    required this.onSubmit,
    required this.onCancel,
  });
  final Operation action;
  final RecordItem row;
  final Panel panel;
  final String? error, tenant;
  final bool busy;
  final ValueChanged<Edit> onSubmit;
  final VoidCallback onCancel;

  @override
  State<GovernanceEditor> createState() => _GovernanceEditorState();
}

class _GovernanceEditorState extends State<GovernanceEditor> {
  late final views = widget.row.views.toSet();
  late final methods = widget.row.methods.toSet();
  final changes = <String, String>{};
  bool reviewing = false;

  static const labels = {
    'name': 'Nombre de la ruta',
    'order': 'Orden en el menú',
    'tipo_tenant': 'Tipo de tenant',
    'rolesMabs': 'Rol',
    'apisDominios': 'Dominio',
    'razon_social': 'Razón social',
    'titulo': 'Título',
    'descripcion': 'Descripción',
    'movil_corporativo': 'Teléfono',
    'descripcion_mision_empresa': 'Misión',
    'descripcion_vision_empresa': 'Visión',
  };

  void change(String key, String value) {
    setState(() {
      if (value.trim() == widget.row.editable[key]) {
        changes.remove(key);
      } else {
        changes[key] = value.trim();
      }
    });
  }

  Widget choices(String title, List<Choice> options, Set<String> selected) {
    final shown = reviewing
        ? options.where((option) => selected.contains(option.id))
        : options;
    return ExpansionTile(
      initiallyExpanded: reviewing,
      key: ValueKey((title, reviewing)),
      title: Text('$title (${selected.length})'),
      children: [
        for (final option in shown)
          CheckboxListTile(
            title: Text(option.label),
            value: selected.contains(option.id),
            onChanged: reviewing
                ? null
                : (enabled) => setState(() {
                    if (enabled == true) {
                      selected.add(option.id);
                    } else {
                      selected.remove(option.id);
                    }
                  }),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = widget.row;
    final action = widget.action;
    final permissions = const {
      Operation.createRule,
      Operation.editRule,
      Operation.assign,
    }.contains(action);
    final fields =
        action == Operation.updateTenant ||
        action == Operation.updateProfile ||
        action == Operation.editRoute;
    final tenantActions =
        action == Operation.updateTenant && widget.panel.methods.isNotEmpty;
    final actionsChanged =
        tenantActions &&
        (methods.length != row.methods.length ||
            !methods.containsAll(row.methods));
    final valid = permissions
        ? views.isNotEmpty && methods.isNotEmpty
        : actionsChanged
        ? methods.isNotEmpty
        : !fields || changes.isNotEmpty && changes['razon_social'] != '';
    final destructive =
        action == Operation.deleteRule || action == Operation.deleteSa;
    final confirm = reviewing || !fields && !permissions;
    final tenant = widget.tenant;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (tenant != null) Text(tenant, style: theme.textTheme.labelLarge),
        Text(row.title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        if (permissions) ...[
          const Text(
            'Las acciones seleccionadas se aplicarán a cada vista. Selecciona al menos una vista y una acción.',
          ),
          choices('Vistas', widget.panel.views, views),
          choices('Acciones', widget.panel.methods, methods),
          if (row.policies.isNotEmpty)
            Text('Se conservan ${row.policies.length} políticas existentes.'),
        ],
        if (fields)
          for (final field in row.editable.entries)
            if (!confirm || changes.containsKey(field.key))
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                key: ValueKey(field.key),
                child: widget.panel.options[field.key] != null
                    ? DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue:
                            widget.panel.options[field.key]!.any(
                              (c) =>
                                  c.id == (changes[field.key] ?? field.value),
                            )
                            ? (changes[field.key] ?? field.value)
                            : null,
                        decoration: InputDecoration(
                          labelText: labels[field.key],
                        ),
                        items: [
                          for (final c in widget.panel.options[field.key]!)
                            DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: confirm
                            ? null
                            : (v) {
                                if (v != null) change(field.key, v);
                              },
                      )
                    : TextFormField(
                        key: ValueKey(field.key),
                        initialValue: changes[field.key] ?? field.value,
                        readOnly: confirm,
                        minLines: 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          labelText: labels[field.key],
                        ),
                        onChanged: (v) => change(field.key, v),
                      ),
              ),
        if (tenantActions && (!confirm || actionsChanged))
          choices('Acciones de usuario', widget.panel.methods, methods),
        if (actionsChanged && methods.isEmpty)
          const Text('Selecciona al menos una acción de usuario.'),
        if (confirm) ...[
          const Divider(height: 30),
          Text(
            destructive
                ? 'Se eliminará esta regla de forma permanente. Esta acción no se puede deshacer.'
                : '¿Confirmas la operación «${action.label}» para este registro?',
            style: theme.textTheme.titleMedium,
          ),
        ],
        if (widget.error != null)
          Text(widget.error!, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 20),
        if (widget.busy)
          const LinearProgressIndicator()
        else ...[
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.error,
                    foregroundColor: theme.colorScheme.onError,
                  )
                : null,
            onPressed: !valid
                ? null
                : () {
                    if (!confirm) {
                      setState(() => reviewing = true);
                      return;
                    }
                    widget.onSubmit(
                      Edit(
                        action,
                        row,
                        views: views.toList(),
                        methods: permissions || actionsChanged
                            ? methods.toList()
                            : const [],
                        fields: Map.of(changes),
                      ),
                    );
                  },
            child: Text(
              !confirm
                  ? 'Revisar cambios'
                  : destructive
                  ? 'Eliminar definitivamente'
                  : 'Confirmar',
            ),
          ),
          if (reviewing)
            TextButton(
              onPressed: () => setState(() => reviewing = false),
              child: const Text('Volver a editar'),
            ),
          TextButton(onPressed: widget.onCancel, child: const Text('Cancelar')),
        ],
      ],
    );
  }
}
