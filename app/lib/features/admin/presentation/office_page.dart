import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../cart/domain/guest_billing.dart';
import '../../cart/presentation/datos_facturacion_invitado_modal.dart';
import '../../cart/presentation/guest_billing_view_model.dart';
import '../domain/office.dart';
import 'office_view_model.dart';
import 'business_editor.dart';

class OfficePage extends StatelessWidget {
  const OfficePage({
    super.key,
    required this.module,
    required this.path,
    required this.title,
    required this.back,
    required this.validate,
  });
  final OfficeModule module;
  final String title, path;
  final VoidCallback back;
  final Future<bool> Function() validate;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) {
      final vm = OfficeViewModel(
        c.read<OfficeRepository>(),
        module,
        path,
        validate,
      );
      if (module != OfficeModule.invoice) vm.load();
      return vm;
    },
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: back),
        title: Text(title),
        actions: [
          if (module != OfficeModule.invoice)
            Consumer<OfficeViewModel>(
              builder: (_, vm, child) => IconButton(
                tooltip: 'Actualizar',
                onPressed: vm.busy ? null : () => vm.load(),
                icon: const Icon(Icons.refresh),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 790),
            child: module == OfficeModule.invoice
                ? const _Invoice()
                : const _Records(),
          ),
        ),
      ),
    ),
  );
}

class _Records extends StatelessWidget {
  const _Records();
  Future<void> edit(
    BuildContext context,
    OfficeAction action, [
    OfficeRecord? record,
  ]) async {
    final vm = context.read<OfficeViewModel>();
    if (vm.busy || !vm.allows(action, record)) return;
    OfficeRecord? draft = record;
    if (action == OfficeAction.create || action == OfficeAction.update) {
      if (vm.module == OfficeModule.thirdParties) {
        final form = GuestBillingViewModel.forThirdParty(
          context.read<GuestBillingRepository>(),
          initial: record?.person,
        );
        try {
          final person = await DatosFacturacionInvitadoModal.show(
            context,
            form,
          );
          if (person == null) return;
          draft = OfficeRecord(record?.id ?? '', person.name, person: person);
        } finally {
          form.dispose();
        }
      } else {
        draft = await showModalBottomSheet<OfficeRecord>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => BusinessEditor(record: record),
        );
      }
    }
    if (!context.mounted || draft == null) return;
    final person = draft.person;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${action.label} registro'),
        content: SingleChildScrollView(
          child: Text(
            [
              draft!.name,
              if (person != null) ...[
                '${person.documentType} ${person.number}',
                person.email,
                person.phone,
                person.address,
                person.city.name,
              ],
              if (action == OfficeAction.delete) 'Esta acción es irreversible.',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (!context.mounted || accepted != true) return;
    await vm.save(action, record, draft);
    if (context.mounted && vm.error == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cambio guardado.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OfficeViewModel>();
    final people = vm.module == OfficeModule.thirdParties;
    final result = vm.result;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              if (people)
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Nombre, documento o correo',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (text) => vm.load(query: text),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    'Versiones',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              if (vm.allows(OfficeAction.create))
                IconButton.filled(
                  tooltip: 'Crear',
                  onPressed: vm.busy
                      ? null
                      : () => edit(context, OfficeAction.create),
                  icon: const Icon(Icons.add),
                ),
            ],
          ),
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null)
          ListTile(
            title: Text(vm.error!),
            trailing: TextButton(
              onPressed: () => vm.load(),
              child: const Text('Actualizar'),
            ),
          ),
        if (result != null) ...[
          if (result.records.isEmpty)
            const Expanded(child: Center(child: Text('Sin resultados.')))
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: result.records.length,
                itemBuilder: (context, index) {
                  final row = result.records[index];
                  final person = row.person;
                  final details = person == null
                      ? row.content.values
                            .where((s) => s.isNotEmpty)
                            .join('\n\n')
                      : [
                          person.email,
                          person.phone,
                          person.address,
                          person.city.name,
                          person.department.name,
                        ].join('\n');
                  return Card.filled(
                    child: ExpansionTile(
                      key: PageStorageKey(row.id),
                      leading: Icon(
                        people ? Icons.person_outline : Icons.article_outlined,
                      ),
                      title: Text(row.name),
                      subtitle: Text(
                        [
                          if (person != null)
                            '${person.documentType} ${person.number}',
                          row.active ? 'Activo' : 'Inactivo',
                        ].join(' · '),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText(
                          details,
                          key: const PageStorageKey('details'),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final action in OfficeAction.values)
                              if (vm.allows(action, row))
                                OutlinedButton(
                                  onPressed: vm.busy
                                      ? null
                                      : () => edit(context, action, row),
                                  child: Text(action.label),
                                ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (people)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Anterior',
                  onPressed: vm.page > 1 && !vm.busy
                      ? () => vm.load(next: vm.page - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('Página ${vm.page} · ${result.total} registros'),
                IconButton(
                  tooltip: 'Siguiente',
                  onPressed: vm.page * 20 < result.total && !vm.busy
                      ? () => vm.load(next: vm.page + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

class _Invoice extends StatefulWidget {
  const _Invoice();
  @override
  State<_Invoice> createState() => _InvoiceState();
}

class _InvoiceState extends State<_Invoice> {
  InvoiceQuery query = InvoiceQuery.cufe;
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OfficeViewModel>();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Consulta DIAN', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final q in InvoiceQuery.values)
              ChoiceChip(
                label: Text(q.label),
                selected: q == query,
                onSelected: vm.busy
                    ? null
                    : (selected) {
                        if (!selected) return;
                        setState(() => query = q);
                        input.clear();
                        vm.clearInvoice();
                      },
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: input,
          maxLines: query == InvoiceQuery.xml ? 8 : 3,
          enabled: !vm.busy,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) {
            if (vm.invoice != null || vm.error != null) vm.clearInvoice();
          },
          decoration: InputDecoration(
            labelText: query == InvoiceQuery.history ? 'CUFE' : query.label,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: vm.busy ? null : () => vm.consult(query, input.text),
          icon: const Icon(Icons.search),
          label: const Text('Consultar'),
        ),
        if (vm.busy) const LinearProgressIndicator(),
        if (vm.error != null) Text(vm.error!),
        if (vm.invoice?.isEmpty == true) const Text('Sin resultados.'),
        for (final row in vm.invoice ?? const <Map<String, String>>[])
          Card.filled(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                row.entries.map((e) => '${e.key} · ${e.value}').join('\n'),
              ),
            ),
          ),
      ],
    );
  }
}
