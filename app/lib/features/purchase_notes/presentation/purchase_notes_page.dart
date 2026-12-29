import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/purchase_notes.dart';
import 'note_editor.dart';
import 'purchase_notes_view_model.dart';

class PurchaseNotesPage extends StatelessWidget {
  const PurchaseNotesPage({
    super.key,
    required this.view,
    required this.back,
    required this.validate,
  });
  final String view;
  final VoidCallback back;
  final Future<bool> Function() validate;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) => PurchaseNotesViewModel(
      c.read<PurchaseNotesRepository>(),
      view,
      validate,
    )..refresh(),
    child: Consumer<PurchaseNotesViewModel>(
      builder: (context, m, _) {
        final row = m.selected;
        return PopScope(
          canPop: row == null,
          onPopInvokedWithResult: (popped, result) {
            if (!popped && row != null && !m.busy) m.list();
          },
          child: Scaffold(
            appBar: AppBar(
              leading: BackButton(
                onPressed: row == null
                    ? back
                    : () {
                        if (!m.busy) m.list();
                      },
              ),
              title: Text(row == null ? 'Notas de compra' : row.label),
              actions: [
                IconButton(
                  tooltip: 'Actualizar',
                  onPressed: m.busy ? null : m.refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                    key: ValueKey(row?.id ?? 'lista'),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (m.busy) const LinearProgressIndicator(),
                      if (m.notice != null) Text(m.notice!),
                      if (m.error != null)
                        Text(
                          m.error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (row == null)
                        ..._list(context, m)
                      else
                        ..._detail(context, m, row),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  List<Widget> _list(BuildContext context, PurchaseNotesViewModel m) => [
    Text('Crédito y débito', style: Theme.of(context).textTheme.headlineSmall),
    Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.filter_list),
          label: Text(
            m.filters == emptyFilters ? 'Filtrar' : 'Filtros activos',
          ),
          onPressed: m.busy
              ? null
              : () async {
                  final f = await showDialog<NoteFilters>(
                    context: context,
                    builder: (_) => NoteFilterDialog(initial: m.filters),
                  );
                  if (context.mounted && f != null) await m.list(query: f);
                },
        ),
        if (m.filters != emptyFilters)
          TextButton(
            onPressed: m.busy ? null : () => m.list(query: emptyFilters),
            child: const Text('Limpiar'),
          ),
        if (m.writable) ...[
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Crear ajuste'),
            onPressed: m.busy ? null : () => _create(context, m, false),
          ),
          OutlinedButton(
            onPressed: m.busy ? null : () => _create(context, m, true),
            child: const Text('Importar XML'),
          ),
        ],
      ],
    ),
    const SizedBox(height: 10),
    if (m.data case final data?) ...[
      if (data.rows.isEmpty) const Text('No se encontraron notas.'),
      for (final row in data.rows)
        Card(
          child: ListTile(
            title: Text(row.label),
            subtitle: Text(
              [
                row.state,
                row.issuer,
                row.date,
                row.concept,
                if (row.total != null) 'Total · ${row.total}',
                if (row.inconsistent) 'Con inconsistencias',
              ].where((v) => v.isNotEmpty).join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: m.busy ? null : () => m.open(row),
          ),
        ),
      if (m.page > 1 || data.more)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Anterior',
              onPressed: m.busy || m.page <= 1
                  ? null
                  : () => m.list(next: m.page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('Página ${m.page}'),
            IconButton(
              tooltip: 'Siguiente',
              onPressed: m.busy || !data.more
                  ? null
                  : () => m.list(next: m.page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
    ],
  ];

  Future<void> _create(
    BuildContext context,
    PurchaseNotesViewModel m,
    bool xml,
  ) async {
    final choices = await m.choices();
    if (!context.mounted || choices == null) return;
    await m.review(
      () => showDialog<NoteSubmission>(
        context: context,
        barrierDismissible: false,
        builder: (_) => NoteEditor(model: m, concepts: choices, xml: xml),
      ),
    );
  }

  List<Widget> _detail(
    BuildContext context,
    PurchaseNotesViewModel m,
    PurchaseNote row,
  ) => [
    Text(row.state, style: Theme.of(context).textTheme.titleLarge),
    Text(
      [
        row.date,
        row.issuer,
        row.concept,
      ].where((v) => v.isNotEmpty).join(' · '),
    ),
    const Divider(),
    for (final entry in row.details.entries)
      if (entry.value.isNotEmpty)
        SelectableText('${entry.key} · ${entry.value}'),
    Text(
      'Total · ${row.total ?? "Sin informar"}',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    if (row.inconsistent) const Text('La validación detectó inconsistencias.'),
    for (final warning in row.messages)
      Text(
        warning,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    if (row.invoice.isNotEmpty)
      OutlinedButton(
        onPressed: m.busy ? null : m.summary,
        child: const Text('Resumen de la factura'),
      ),
    if (m.balance case final totals?)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Original · ${totals["valorOriginal"]}\nCréditos · ${totals["creditos"]}\nDébitos · ${totals["debitos"]}\nSaldo neto · ${totals["saldoNeto"]}',
          ),
        ),
      ),
    if (row.lines.isNotEmpty)
      ExpansionTile(
        title: Text('Productos (${row.lines.length})'),
        children: [
          for (final line in row.lines)
            ListTile(
              title: Text(line.sku),
              subtitle: Text(
                'Cantidad · ${line.quantity}   Diferencia · ${line.difference ?? "—"}',
              ),
            ),
        ],
      ),
    if (row.history.isNotEmpty)
      ExpansionTile(
        title: const Text('Historial'),
        children: [
          for (final event in row.history) ListTile(title: Text(event)),
        ],
      ),
    if (m.writable)
      Wrap(
        spacing: 8,
        children: [
          for (final action in row.actions)
            OutlinedButton(
              onPressed: m.busy
                  ? null
                  : () => m.review(() async {
                      final accepted = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('¿${action.label} la nota?'),
                          content: Text(
                            [
                              row.label,
                              'Total · ${row.total ?? "Sin informar"}',
                              if (action.target.isNotEmpty)
                                '${row.state} → ${action.target}',
                              if (action.accounting) 'Esta acción puede modificar saldos, inventario o comprobantes.',
                            ].join('\n'),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Cancelar'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Confirmar'),
                            ),
                          ],
                        ),
                      );
                      if (accepted != true || !context.mounted) return null;
                      return (String key) =>
                          ChangeNoteState(m.repository)(view, row, action, key);
                    }),
              child: Text(action.label),
            ),
        ],
      ),
  ];
}

class NoteFilterDialog extends StatefulWidget {
  const NoteFilterDialog({super.key, required this.initial});
  final NoteFilters initial;
  @override
  State<NoteFilterDialog> createState() => _NoteFilterDialogState();
}

class _NoteFilterDialogState extends State<NoteFilterDialog> {
  late final values = {
    'Tipo': widget.initial.nature,
    'Emisor': widget.initial.issuer,
    'Estado': widget.initial.status,
    'Concepto': widget.initial.concept,
    'Desde': widget.initial.from,
    'Hasta': widget.initial.to,
  };
  String? error;
  void _apply() {
    final start = values['Desde']!, end = values['Hasta']!;
    for (final s in [start, end]) {
      if (s.isNotEmpty &&
          DateTime.tryParse(s)?.toIso8601String().split('T').first != s) {
        setState(() => error = 'Usa el formato AAAA-MM-DD.');
        return;
      }
    }
    if (end.isNotEmpty && start.compareTo(end) > 0) {
      setState(() => error = 'Revisa el orden de las fechas.');
      return;
    }
    Navigator.pop(context, (
      nature: values['Tipo']!,
      issuer: values['Emisor']!,
      status: values['Estado']!.toUpperCase(),
      concept: values['Concepto']!.toUpperCase(),
      from: start,
      to: end,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Filtrar notas'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        spacing: 12,
        children: [
          for (final k in ['Tipo', 'Emisor'])
            DropdownButtonFormField<String>(
              initialValue: values[k],
              decoration: InputDecoration(labelText: k),
              items: [
                const DropdownMenuItem(value: '', child: Text('Todos')),
                for (final v
                    in k == 'Tipo'
                        ? ['CREDITO', 'DEBITO']
                        : ['EMPRESA', 'PROVEEDOR'])
                  DropdownMenuItem(value: v, child: Text(v)),
              ],
              onChanged: (v) => values[k] = v ?? '',
            ),
          for (final k in ['Estado', 'Concepto', 'Desde', 'Hasta'])
            TextFormField(
              initialValue: values[k],
              decoration: InputDecoration(
                labelText: k,
                hintText: k == 'Desde' || k == 'Hasta'
                    ? 'AAAA-MM-DD'
                    : 'Código',
              ),
              onChanged: (v) => values[k] = v.trim(),
            ),
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Aplicar filtros')),
    ],
  );
}
