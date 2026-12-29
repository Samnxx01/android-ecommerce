import 'package:material_ui/material_ui.dart';

import '../domain/accounting.dart';

class AccountingEditor extends StatefulWidget {
  const AccountingEditor({
    super.key,
    required this.area,
    required this.entry,
    required this.options,
    required this.preview,
  });
  final AccountingArea area;
  final AccountingEntry? entry;
  final AccountingOptions options;
  final Future<String> Function(String document) preview;
  @override
  State<AccountingEditor> createState() => _AccountingEditorState();
}

class _AccountingEditorState extends State<AccountingEditor> {
  late final values = <String, String>{
    'active': 'true',
    'rate': '0',
    'fixed': '0',
    'base': 'COSTO',
    'order': '0',
    'mode': 'NINGUNO',
    'date': DateTime.now().toIso8601String().split('T').first,
    'direction': 'IN',
    'cost': '0',
    ...?widget.entry?.fields,
  };
  late final banks = <String>{...?widget.entry?.banks};
  late final uses = <String>{...?widget.entry?.uses};
  String? error, number;
  bool loading = false;
  int generation = 0;
  AccountingOptions get options => widget.options;
  AccountingArea get area => widget.area;
  bool get creating => widget.entry == null;

  Future<void> _preview(String code) async {
    final ticket = ++generation;
    setState(() {
      loading = true;
      number = error = null;
    });
    try {
      final next = await widget.preview(code);
      if (mounted && ticket == generation) setState(() => number = next);
    } catch (_) {
      if (mounted && ticket == generation) {
        setState(() => error = 'No se pudo consultar el consecutivo.');
      }
    } finally {
      if (mounted && ticket == generation) setState(() => loading = false);
    }
  }

  Widget _text(
    String key,
    String label, {
    bool numeric = false,
    bool locked = false,
  }) => TextFormField(
    key: ValueKey((key, locked, key == 'rate' ? values['rateCode'] : null)),
    initialValue: values[key],
    readOnly: locked,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    decoration: InputDecoration(labelText: label),
    onChanged: (value) {
      values[key] = value;
      if (key == 'code' &&
          area == AccountingArea.payments &&
          value.trim().toUpperCase() == 'PSE' &&
          values['mode'] == 'NINGUNO') {
        setState(() => values['mode'] = 'MULTIPLE');
      }
    },
  );

  Widget _choice(
    String key,
    String label, {
    ChoiceMap? choices,
    void Function(String)? changed,
  }) {
    final current = values[key] ?? '';
    final items = choices ?? options.choices[key] ?? {};
    final list = {
      ...items,
      if (current.isNotEmpty && !items.containsKey(current)) current: current,
    };
    return DropdownButtonFormField<String>(
      key: ValueKey((key, current)),
      isExpanded: true,
      initialValue: list.containsKey(current) ? current : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: list.isEmpty ? 'Sin opciones disponibles' : null,
      ),
      items: [
        for (final e in list.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(
              e.key == e.value || e.key.isEmpty
                  ? e.value
                  : e.value.isEmpty
                  ? e.key
                  : '${e.key} · ${e.value}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) {
        if (value == null) return;
        setState(() {
          values[key] = value;
          error = null;
        });
        changed?.call(value);
      },
    );
  }

  Widget _toggle(String key, String label) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: values[key] == 'true',
    onChanged: (v) => setState(() => values[key] = '$v'),
  );

  List<Widget> _rule() {
    final rates = options.rates.where(
      (r) =>
          (r.type.isEmpty || r.type == values['type']) &&
          (r.scope.isEmpty || r.scope == values['scope']),
    );
    void resetRate() {
      values.remove('rateCode');
      values['rate'] = '0';
    }

    return [
      _choice(
        'type',
        'Tipo de regla',
        changed: (_) {
          values.remove('scope');
          resetRate();
        },
      ),
      _choice(
        'scope',
        'Ámbito',
        choices: {
          for (final e
              in (options.choices['scope'] ?? const <String, String>{}).entries)
            if ((options.scopes[e.key] ?? '').isEmpty ||
                options.scopes[e.key] == values['type'])
              e.key: e.value,
        },
        changed: (_) => resetRate(),
      ),
      _choice(
        'base',
        'Base de cálculo',
        choices: const {
          'COSTO': 'Costo',
          'SUBTOTAL_COMERCIAL': 'Subtotal comercial',
          'IMPUESTO': 'Impuesto',
          'PRECIO_FINAL': 'Precio final',
          'VALOR_IVA': 'Valor IVA',
        },
      ),
      _choice(
        'rateCode',
        'Tarifa',
        choices: {'': 'Manual', for (final r in rates) r.code: r.name},
        changed: (v) => values['rate'] = v.isEmpty
            ? '0'
            : rates.firstWhere((r) => r.code == v).value,
      ),
      _text(
        'rate',
        'Valor de la tarifa',
        numeric: true,
        locked: (values['rateCode'] ?? '').isNotEmpty,
      ),
      _text('fixed', 'Monto fijo', numeric: true),
      _text('order', 'Orden', numeric: true),
      _choice(
        'dian',
        'Tributo DIAN',
        choices: {'': 'Sin código', ...?options.choices['dian']},
      ),
      _toggle('cart', 'Aplicar en el carrito'),
    ];
  }

  List<Widget> _payment() => [
    _choice('dian', 'Medio de pago DIAN'),
    _choice(
      'mode',
      'Bancos asociados',
      choices: const {
        'NINGUNO': 'Ninguno',
        'UNICO': 'Uno',
        'MULTIPLE': 'Varios',
      },
      changed: (v) {
        if (v == 'NINGUNO' || v == 'UNICO' && banks.length > 1) banks.clear();
      },
    ),
    if (values['mode'] != 'NINGUNO') ...[
      if (options.banks.isEmpty) const Text('Sin bancos activos disponibles.'),
      for (final id in {...options.banks.keys, ...banks})
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(options.banks[id] ?? id),
          value: banks.contains(id),
          onChanged: (checked) => setState(() {
            if (values['mode'] == 'UNICO') banks.clear();
            if (checked == true) {
              banks.add(id);
            } else {
              banks.remove(id);
            }
          }),
        ),
    ],
  ];

  List<Widget> _gateway() => [
    _choice('method', 'Método de pago'),
    _text('gateway', 'Pasarela de pago'),
    for (final e in const {
      'PRODUCTOS': 'Productos',
      'MEMBRESIA': 'Membresías',
    }.entries)
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(e.value),
        value: uses.contains(e.key),
        onChanged: (v) => setState(() {
          if (v == true) {
            uses.add(e.key);
          } else {
            uses.remove(e.key);
          }
        }),
      ),
  ];

  List<Widget> _voucher() => [
    _choice('document', 'Documento soporte', changed: _preview),
    if (loading) const LinearProgressIndicator(),
    if (number != null)
      Text(
        'Próximo número estimado · $number. El servidor lo asigna al guardar.',
      ),
    if (!loading && number == null && values['document'] != null)
      TextButton(
        onPressed: () => _preview(values['document']!),
        child: const Text('Consultar consecutivo'),
      ),
    _text('date', 'Fecha (AAAA-MM-DD)'),
    _choice('sku', 'Producto · SKU'),
    _choice('warehouse', 'Bodega'),
    _choice(
      'direction',
      'Movimiento',
      choices: const {'IN': 'Entrada', 'OUT': 'Salida'},
    ),
    _text('quantity', 'Cantidad', numeric: true),
    _text('cost', 'Costo unitario', numeric: true),
    _text('reason', 'Motivo'),
  ];

  Future<void> _submit() async {
    final change = AccountingChange(
      area,
      creating ? AccountingAction.create : AccountingAction.edit,
      entry: widget.entry,
      values: Map.unmodifiable(values),
      banks: Set.unmodifiable(banks),
      uses: Set.unmodifiable(uses),
    );
    try {
      change.validate();
    } on FormatException catch (e) {
      setState(() => error = e.message);
      return;
    }
    if (area == AccountingArea.vouchers) {
      if (number == null) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Confirmar movimiento de inventario'),
          content: Text(
            '${values["direction"] == "IN" ? "Entrada" : "Salida"} de ${values["quantity"]} · ${values["sku"]}\n'
            'Bodega · ${values["warehouse"]}\nCosto unitario · ${values["cost"]}\n'
            'Documento · ${values["document"]} $number\nSe actualizarán las existencias.',
          ),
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
      if (!mounted || ok != true) return;
    }
    if (mounted) Navigator.pop(context, change);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
    scrollable: true,
    title: Text('${creating ? "Crear" : "Editar"} ${area.singular}'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (area == AccountingArea.vouchers)
            ..._voucher()
          else ...[
            _text(
              'code',
              area == AccountingArea.payments ? 'Código' : 'Código (opcional)',
              locked: !creating,
            ),
            _text('name', 'Nombre'),
            _text('description', 'Descripción'),
            if (area == AccountingArea.rules) ..._rule(),
            if (area == AccountingArea.payments) ..._payment(),
            if (area == AccountingArea.gateways) ..._gateway(),
            _toggle('active', 'Activo'),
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
        onPressed: area == AccountingArea.vouchers && number == null
            ? null
            : _submit,
        child: Text(area == AccountingArea.vouchers ? 'Revisar' : 'Guardar'),
      ),
    ],
  );
}
