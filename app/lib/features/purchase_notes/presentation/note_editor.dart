import 'package:material_ui/material_ui.dart';

import '../domain/purchase_notes.dart';
import 'purchase_notes_view_model.dart';
import 'note_documents.dart';

class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.model,
    required this.concepts,
    required this.xml,
  });
  final PurchaseNotesViewModel model;
  final List<NoteConcept> concepts;
  final bool xml;
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  PurchaseNotesViewModel get m => widget.model;
  DocumentRef? order, returned;
  NoteConcept? concept;
  String xml = '', invoice = '', value = '';
  List<PurchaseLine> lines = [];
  final quantities = <String, String>{}, prices = <String, String>{};
  String? error;
  bool busy = false;
  int revision = 0;
  NoteMode? get mode => concept?.mode;

  Future<void> _select(bool returns) async {
    final selection = await showDialog<DocumentRef>(
      context: context,
      builder: (_) => NoteDocuments(model: m, returns: returns),
    );
    if (!mounted || selection == null) return;
    if (returns) {
      returned = selection;
    } else {
      order = selection;
      returned = null;
    }
    await _reload();
  }

  Future<void> _reload() async {
    final returns = mode == NoteMode.returned;
    final source = returns ? returned : order;
    setState(() {
      revision++;
      quantities.clear();
      prices.clear();
      value = '';
      lines = [];
      error = null;
    });
    if (widget.xml ||
        source == null ||
        mode == null ||
        mode == NoteMode.global ||
        concept!.support) {
      return;
    }
    setState(() => busy = true);
    try {
      final data = await m.repository.lines(
        m.view,
        source.id,
        returns: returns,
      );
      if (mounted) lines = data;
    } catch (_) {
      if (mounted) error = 'No se pudo consultar el documento. Revisa su estado o selecciona otro.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  num _number(String? raw) =>
      num.tryParse((raw ?? '').trim().replaceAll(',', '.')) ?? double.nan;

  Adjustment _draft() {
    final c = concept;
    if (c == null || order == null) {
      throw const FormatException(
        'Selecciona un concepto y una orden de compra.',
      );
    }
    final draft = Adjustment(
      order!.id,
      c,
      returnId: returned?.id ?? '',
      value: mode == NoteMode.global ? _number(value) : null,
      items: [
        for (final line in lines)
          if (mode == NoteMode.returned)
            NoteLine(line.sku, line.quantity, index: line.index)
          else if ((quantities[line.sku] ?? '').trim().isNotEmpty)
            NoteLine(
              line.sku,
              _number(quantities[line.sku]),
              price: mode == NoteMode.price
                  ? _number(prices[line.sku])
                  : mode == NoteMode.missing
                  ? 0
                  : null,
            ),
      ],
    );
    draft.validate(lines);
    return draft;
  }

  Future<void> _review() async {
    final NoteSubmission send;
    final List<String> summary;
    try {
      if (widget.xml) {
        if (!xml.trimLeft().startsWith('<')) {
          throw const FormatException('Pega el XML de la nota del proveedor.');
        }
        final payload = SupplierXml(
          xml,
          invoice: invoice.trim(),
          concept: concept?.code ?? '',
          returnId: returned?.id ?? '',
        );
        send = (key) => m.repository.importXml(m.view, payload, key);
        summary = [
          'Se registrará el XML del proveedor. El servidor puede marcarlo con inconsistencias.',
          if (invoice.isNotEmpty) 'Factura · $invoice',
        ];
      } else {
        final draft = _draft();
        send = (key) => m.repository.create(m.view, draft, key);
        summary = [
          'Orden · ${order!.label}',
          if (draft.value != null) 'Valor · ${draft.value}',
          for (final item in draft.items)
            '${item.sku} × ${item.quantity}${item.price == null ? "" : " · Nuevo valor ${item.price}"}',
        ];
      }
      if (concept != null) {
        summary.insert(0, '${concept!.nature} · ${concept!.name}');
      }
      if (returned != null) summary.add('Devolución · ${returned!.label}');
    } on FormatException catch (e) {
      setState(() => error = e.message);
      return;
    } on NoteFailure {
      setState(() => error = 'Revisa los datos y las líneas del documento.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Confirmar registro'),
        content: Text(summary.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop<NoteSubmission>(context, send);
  }

  Widget _document(bool returns) {
    final label = returns ? 'Devolución' : 'Orden de compra';
    final doc = returns ? returned : order;
    return OutlinedButton(
      onPressed: busy ? null : () => _select(returns),
      child: Text(
        doc == null ? 'Seleccionar $label' : '$label · ${doc.label}',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _amount(String label, void Function(String) update) => TextFormField(
    key: ValueKey((revision, label)),
    decoration: InputDecoration(labelText: label),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: update,
  );

  @override
  Widget build(BuildContext context) {
    final options = widget.concepts.where(
      (c) => c.allows(widget.xml ? 'PROVEEDOR' : 'EMPRESA'),
    );
    final requiresFile = !widget.xml && concept?.support == true;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      title: Text(widget.xml ? 'Nota del proveedor' : 'Ajuste de compra'),
      content: SizedBox(
        width: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (widget.xml) ...[
              TextField(
                maxLines: 5,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'XML de la nota'),
                onChanged: (v) => xml = v,
              ),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'ID de factura (opcional)',
                ),
                onChanged: (v) => invoice = v,
              ),
            ] else
              _document(false),
            DropdownButtonFormField<NoteConcept>(
              key: ValueKey(concept),
              initialValue: concept,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: widget.xml ? 'Concepto (opcional)' : 'Concepto',
              ),
              items: [
                for (final c in options)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      '${c.nature} · ${c.code} · ${c.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (c) {
                      concept = c;
                      returned = null;
                      _reload();
                    },
            ),
            if (options.isEmpty)
              const Text('Sin conceptos activos para este emisor.'),
            if (requiresFile)
              const Text(
                'Este concepto requiere adjuntar un soporte. Regístralo desde la web.',
              ),
            if (widget.xml ||
                concept?.needsReturn == true ||
                mode == NoteMode.returned)
              _document(true),
            if (widget.xml && (returned != null || concept != null))
              TextButton(
                onPressed: () {
                  setState(() {
                    returned = null;
                    concept = null;
                    revision++;
                  });
                },
                child: const Text('Quitar concepto y devolución'),
              ),
            if (!widget.xml && mode == NoteMode.global)
              _amount('Valor global', (v) => value = v),
            if (busy) const LinearProgressIndicator(),
            for (final line in lines) ...[
              const Divider(),
              Text(
                '${line.sku} · Cantidad ${line.quantity} · Costo ${line.cost}',
              ),
              if (mode != NoteMode.returned)
                _amount(
                  'Cantidad · ${line.sku}',
                  (v) => quantities[line.sku] = v,
                ),
              if (mode == NoteMode.price)
                _amount(
                  'Precio nuevo · ${line.sku}',
                  (v) => prices[line.sku] = v,
                ),
            ],
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: busy || requiresFile ? null : _review,
          child: const Text('Revisar'),
        ),
      ],
    );
  }
}
