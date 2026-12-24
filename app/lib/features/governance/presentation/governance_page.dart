import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/governance.dart';
import 'governance_view_model.dart';
import 'governance_editor.dart';

class GovernancePage extends StatelessWidget {
  const GovernancePage({
    super.key,
    required this.title,
    required this.section,
    required this.path,
    required this.back,
    required this.validate,
  });
  final String title, path;
  final Section section;
  final VoidCallback back;
  final Future<bool> Function() validate;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) => GovernanceViewModel(
      c.read<GovernanceRepository>(),
      section,
      path,
      validate,
    )..load(),
    child: _Body(title, back, path),
  );
}

class _Body extends StatefulWidget {
  const _Body(this.title, this.back, this.path);
  final String path;
  final String title;
  final VoidCallback back;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  (Operation, RecordItem)? editing;

  Future<void> submit(Edit change) async {
    final vm = context.read<GovernanceViewModel>();
    final saved = await vm.save(change);
    if (mounted && saved) {
      setState(() => editing = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cambio guardado.')));
    }
  }

  Widget _globalForm(GovernanceViewModel vm, Panel? panel) {
    final row = panel?.rows.firstOrNull;
    final targets = panel?.targets ?? const <Choice>[];
    final canEdit =
        row != null &&
        row.actions.contains(Operation.updateTenant) &&
        panel!.allowed.contains(Operation.updateTenant);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: BackButton(onPressed: widget.back),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: vm.busy ? null : () => vm.load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (targets.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: DropdownButtonFormField<String>(
                      key: ObjectKey(panel),
                      initialValue: row?.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tenant global',
                      ),
                      items: [
                        for (final target in targets)
                          DropdownMenuItem(
                            value: target.id,
                            child: Text(
                              target.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: vm.busy
                          ? null
                          : (id) {
                              if (id != null && id != vm.tenant) {
                                vm.load(selected: id);
                              }
                            },
                    ),
                  ),
                Expanded(
                  child: canEdit
                      ? GovernanceEditor(
                          key: ObjectKey(row),
                          action: Operation.updateTenant,
                          row: row,
                          tenant: null,
                          panel: panel,
                          error: vm.error,
                          busy: vm.busy,
                          onSubmit: submit,
                          onCancel: widget.back,
                        )
                      : ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            if (vm.busy)
                              const LinearProgressIndicator()
                            else if (vm.error != null) ...[
                              Text(vm.error!),
                              TextButton(
                                onPressed: () => vm.load(),
                                child: const Text('Reintentar'),
                              ),
                            ] else if (row == null)
                              Text(
                                targets.isEmpty
                                    ? 'Tu sesión no tiene un tenant global disponible para actualizar.'
                                    : 'Selecciona el tenant global que quieres actualizar.',
                              )
                            else ...[
                              Text(
                                row.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const Text('Solo lectura'),
                              for (final field in row.fields.entries)
                                ListTile(
                                  title: Text(field.key),
                                  subtitle: Text(field.value),
                                ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<GovernanceViewModel>();
    final theme = Theme.of(context);
    final panel = vm.panel;
    if (vm.section == Section.updateTg) {
      return _globalForm(vm, panel);
    }
    final current = editing;
    final options = vm.tenants;
    final rows = vm.filtered;
    final tenantName = options
        .where((v) => v.id == vm.tenant)
        .firstOrNull
        ?.label;
    final section = vm.section;
    final canCreate =
        section == Section.rules &&
        panel != null &&
        panel.allowed.contains(Operation.createRule) &&
        section.displays(Operation.createRule, widget.title, widget.path) &&
        panel.methods.isNotEmpty &&
        panel.views.isNotEmpty;
    void cancel() => setState(() => editing = null);
    return Scaffold(
      appBar: AppBar(
        title: Text(current?.$1.label ?? widget.title),
        leading: BackButton(onPressed: current == null ? widget.back : cancel),
        actions: [
          if (current == null)
            IconButton(
              tooltip: 'Actualizar',
              onPressed: vm.busy ? null : () => vm.load(),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: current != null && panel != null
                ? GovernanceEditor(
                    action: current.$1,
                    row: current.$2,
                    tenant: tenantName,
                    panel: panel,
                    error: vm.error,
                    busy: vm.busy,
                    onSubmit: submit,
                    onCancel: cancel,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    itemCount: rows.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (section.scoped && options.isNotEmpty) ...[
                              DropdownButtonFormField<String>(
                                key: ValueKey((section, vm.tenant)),
                                initialValue: vm.tenant.isEmpty
                                    ? null
                                    : vm.tenant,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText:
                                      section == Section.inheritanceSa ||
                                          section == Section.rulesSa
                                      ? 'Tenant SuperAdmin'
                                      : section == Section.affiliates
                                      ? 'Rol corporativo'
                                      : 'Tenant global',
                                ),
                                items: [
                                  for (final option in options)
                                    DropdownMenuItem(
                                      value: option.id,
                                      child: Text(
                                        option.label,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: vm.busy
                                    ? null
                                    : (id) {
                                        if (id != null && id != vm.tenant) {
                                          vm.load(selected: id);
                                        }
                                      },
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (vm.busy)
                              const LinearProgressIndicator()
                            else if (vm.error != null) ...[
                              Text(
                                vm.error!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => vm.load(),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Reintentar'),
                              ),
                            ] else if (panel == null)
                              Text(
                                options.isEmpty
                                    ? 'No hay opciones disponibles para tu cuenta.'
                                    : section == Section.affiliates
                                    ? 'Selecciona un rol para consultar su alcance.'
                                    : 'Selecciona un tenant para consultar sus datos.',
                              )
                            else ...[
                              if (panel.rows.isNotEmpty)
                                TextField(
                                  key: ObjectKey(panel),
                                  onChanged: vm.search,
                                  decoration: const InputDecoration(
                                    prefixIcon: Icon(Icons.search),
                                    labelText: 'Buscar en este módulo',
                                  ),
                                ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${rows.length} de ${panel.rows.length} registros',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  if (canCreate)
                                    FilledButton.icon(
                                      icon: const Icon(Icons.add),
                                      label: const Text('Crear regla'),
                                      onPressed: () => setState(
                                        () => editing = const (
                                          Operation.createRule,
                                          RecordItem('', 'Nueva regla', {}),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (rows.isEmpty)
                                Text(
                                  panel.rows.isEmpty
                                      ? 'Sin registros en este alcance.'
                                      : 'Sin coincidencias.',
                                ),
                            ],
                          ],
                        );
                      }
                      final row = rows[index - 1];
                      final actions = row.actions.where(
                        (action) =>
                            panel!.allowed.contains(action) &&
                            section.displays(action, widget.title, widget.path),
                      );
                      return Card.filled(
                        key: ObjectKey(row),
                        child: ExpansionTile(
                          title: Text(
                            row.title,
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: row.fields.isEmpty
                              ? null
                              : Text(
                                  row.fields.values.first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            16,
                          ),
                          expandedCrossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          children: [
                            if (section == Section.logos && row.id.isNotEmpty)
                              _Logo(row.id),
                            for (final field in row.fields.entries) ...[
                              const SizedBox(height: 8),
                              Text(
                                field.key,
                                style: theme.textTheme.labelMedium,
                              ),
                              SelectableText(field.value),
                            ],
                            if (actions.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final action in actions)
                                    OutlinedButton(
                                      onPressed: () => setState(
                                        () => editing = (action, row),
                                      ),
                                      child: Text(action.label),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatefulWidget {
  const _Logo(this.id);
  final String id;
  @override
  State<_Logo> createState() => _LogoState();
}

class _LogoState extends State<_Logo> {
  late final image = context.read<GovernanceRepository>().logo(
    context.read<GovernanceViewModel>().scope,
    widget.id,
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<List<int>>(
    future: image,
    builder: (_, s) {
      const failed = Text('No se pudo cargar la imagen.');
      if (s.hasError) return failed;
      if (!s.hasData) return const LinearProgressIndicator();
      return Image.memory(
        Uint8List.fromList(s.data!),
        height: 120,
        cacheWidth: 480,
        fit: BoxFit.contain,
        semanticLabel: 'Vista previa del logo',
        errorBuilder: (_, _, _) => failed,
      );
    },
  );
}
