import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../domain/accounting.dart';
import 'accounting_editor.dart';
import 'accounting_view_model.dart';

class AccountingPage extends StatefulWidget {
  const AccountingPage({
    super.key,
    required this.area,
    required this.view,
    required this.validate,
    required this.back,
  });
  final AccountingArea area;
  final String view;
  final Future<bool> Function() validate;
  final VoidCallback back;

  @override
  State<AccountingPage> createState() => _AccountingPageState();
}

class _AccountingPageState extends State<AccountingPage> {
  late AccountingArea area = widget.area;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey(area),
    create: (c) => AccountingViewModel(
      c.read<AccountingRepository>(),
      area,
      widget.view,
      widget.validate,
    )..load(),
    child: Consumer<AccountingViewModel>(
      builder: (context, model, _) => Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: widget.back),
          title: Text(widget.area.title),
          actions: [
            IconButton(
              tooltip: 'Actualizar',
              onPressed: model.busy ? null : () => model.load(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                itemCount: 1 + (model.data?.items.length ?? 0),
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.area == AccountingArea.payments)
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final a in [
                                AccountingArea.payments,
                                AccountingArea.gateways,
                              ])
                                ChoiceChip(
                                  label: Text(
                                    a == AccountingArea.payments
                                        ? 'Métodos'
                                        : 'Pasarelas',
                                  ),
                                  selected: area == a,
                                  onSelected: model.busy
                                      ? null
                                      : (_) => setState(() => area = a),
                                ),
                            ],
                          ),
                        if (model.isVoucher) _period(model),
                        TextFormField(
                          initialValue: model.query,
                          textInputAction: TextInputAction.search,
                          readOnly: model.busy,
                          onFieldSubmitted: (s) => model.load(search: s),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            labelText: 'Buscar por nombre o código',
                          ),
                        ),
                        if (model.busy) const LinearProgressIndicator(),
                        if (model.notice != null) Text(model.notice!),
                        if (model.error != null)
                          Text(
                            model.error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        if (model.data != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              model.data!.total == 0
                                  ? 'Sin registros para esta consulta.'
                                  : '${model.data!.total} registros',
                            ),
                          ),
                      ],
                    );
                  }
                  final row = model.data!.items[i - 1];
                  return Card(
                    child: ExpansionTile(
                      key: ValueKey((row.id, i)),
                      title: Text(row.title),
                      subtitle: Text(
                        model.isVoucher
                            ? (row.details['Fecha'] ?? '')
                            : '${row.fields['code']} · ${row.active ? "Activo" : "Inactivo"}',
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final e in row.details.entries)
                          if (e.value.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Text('${e.key} · ${e.value}'),
                            ),
                        Wrap(
                          alignment: WrapAlignment.end,
                          children: [
                            if (model.allows(AccountingAction.edit, row))
                              TextButton(
                                onPressed: () => _edit(context, model, row),
                                child: const Text('Editar'),
                              ),
                            if (model.allows(AccountingAction.delete, row))
                              TextButton(
                                onPressed: () => _delete(context, model, row),
                                child: Text(
                                  area == AccountingArea.gateways
                                      ? 'Desactivar'
                                      : 'Eliminar',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        floatingActionButton: model.allows(AccountingAction.create)
            ? FloatingActionButton.extended(
                onPressed: () => _edit(context, model, null),
                icon: const Icon(Icons.add),
                label: Text('Crear ${area.singular}'),
              )
            : null,
      ),
    ),
  );

  Widget _period(AccountingViewModel m) {
    final date = m.period;
    void move(int by) => m.load(month: DateTime(date.year, date.month + by));
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Mes anterior',
              onPressed: m.busy ? null : () => move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(
              'Periodo ${date.month.toString().padLeft(2, "0")}/${date.year}',
            ),
            IconButton(
              tooltip: 'Mes siguiente',
              onPressed: m.busy ? null : () => move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (m.page > 1 || m.hasNext)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: m.busy || m.page == 1
                    ? null
                    : () => m.load(next: m.page - 1),
                child: const Text('Anterior'),
              ),
              Text('Página ${m.page}'),
              TextButton(
                onPressed: m.busy || !m.hasNext
                    ? null
                    : () => m.load(next: m.page + 1),
                child: const Text('Siguiente'),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _edit(
    BuildContext context,
    AccountingViewModel model,
    AccountingEntry? entry,
  ) async {
    final options = await model.form(entry);
    if (options == null || !context.mounted) return;
    await model.withDialog(
      () => showDialog<AccountingChange>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AccountingEditor(
          area: area,
          entry: entry,
          options: options,
          preview: (document) => model.repository.preview(model.view, document),
        ),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    AccountingViewModel model,
    AccountingEntry row,
  ) async {
    final action = area == AccountingArea.gateways ? 'Desactivar' : 'Eliminar';
    await model.withDialog(() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('¿$action «${row.title}»?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      );
      return ok == true && context.mounted
          ? AccountingChange(area, AccountingAction.delete, entry: row)
          : null;
    });
  }
}
