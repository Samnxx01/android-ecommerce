import 'package:material_ui/material_ui.dart';

import '../domain/inventory.dart';

String fieldLabel(String id) =>
    const {
      'movimientosKardex': 'Movimientos de kardex',
      'stockActualKardex': 'Stock actual',
      'sku': 'SKU',
      'nit': 'NIT',
      'bodegaDestino': 'Bodega de destino',
      'tipoMovimientoConfigId': 'Movimiento',
      'tipoAjusteCodigo': 'Tipo de ajuste',
      'costoUnitario': 'Costo unitario',
      'costoUnitarioReferencia': 'Costo de referencia',
      'observacion': 'Observación',
      'descripcion': 'Descripción',
      'tipo': 'Tipo',
      'motivoRechazo': 'Motivo de rechazo',
      'codigoBarras': 'Código de barras',
      'descripcionCorta': 'Descripción corta',
      'stockMinimo': 'Stock mínimo',
      'categoria': 'Categoría',
      'unidadMedida': 'Unidad de medida',
      'telefono': 'Teléfono',
      'direccion': 'Dirección',
      'tipoProveedorId': 'Tipo de proveedor',
      'aplicaIva': 'Aplica IVA',
      'proveedorId': 'Proveedor',
      'justificacion': 'Justificación',
      'numeroRemision': 'N.º de remisión',
      'numeroFacturaElectronico': 'Factura electrónica',
      'numero': 'Número de documento',
      'cantidadOrdenada': 'Cantidad solicitada',
      'cantidadRecibida': 'Cantidad recibida',
      'nombreProducto': 'Producto',
      'numeroRecepcion': 'N.º de recepción',
      'estadoId': 'Estado del pedido',
      'tenantIds': 'Tenants',
      'usuarioIds': 'Usuarios',
    }[id] ??
    '${id[0].toUpperCase()}${id.substring(1)}';

class InventoryEditor extends StatefulWidget {
  const InventoryEditor({
    super.key,
    required this.area,
    required this.action,
    required this.row,
    required this.options,
  });
  final InventoryArea area;
  final InventoryAction action;
  final InventoryRow? row;
  final Choices options;
  @override
  State<InventoryEditor> createState() => _EditorState();
}

class _EditorState extends State<InventoryEditor> {
  late final fields = <String, String>{
    if (widget.action == InventoryAction.edit) ...?widget.row?.values,
    if (widget.action == InventoryAction.create &&
        widget.area == InventoryArea.products) ...{
      'moneda': 'COP',
      if (widget.options['tipo']?.containsKey('FISICO') ?? false)
        'tipo': 'FISICO',
    },
  };
  final lines = <Map<String, String>>[{}];
  late final delivery = [
    for (final (i, line)
        in widget.row?.lines.indexed ?? const <(int, Map<String, String>)>[])
      <String, String>{'ordenItemIndex': '$i', 'sku': line['sku'] ?? ''},
  ];
  late final grants = {
    for (final key in ['tenantIds', 'usuarioIds'])
      key: <String>{...?widget.row?.grants[key]},
  };
  String? error;
  String filter = '';
  InventoryArea get area => widget.area;
  InventoryAction get action => widget.action;

  Widget input(String key, {Map<String, String>? line, String? title}) {
    final target = line ?? fields;
    final options = widget.options[key == 'bodegaDestino' ? 'bodega' : key];
    final value = target[key] ?? '';
    final label = title ?? fieldLabel(key);
    if (options != null) {
      return DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: value.isEmpty ? null : value,
        decoration: InputDecoration(
          labelText: label,
          helperText: options.isEmpty ? 'Sin opciones disponibles' : null,
        ),
        items: [
          for (final e in {
            if (value.isNotEmpty) value: value,
            ...options,
          }.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => target[key] = v ?? '',
      );
    }
    if (key == 'estado' || key == 'aplicaIva') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(key == 'estado' ? 'Activo' : label),
        value: value == 'true',
        onChanged: (v) => setState(() => target[key] = v.toString()),
      );
    }
    const numbers = {
      'cantidad',
      'precio',
      'stockMinimo',
      'costoUnitarioReferencia',
      'costoUnitario',
      'cantidadOrdenada',
      'cantidadRecibida',
    };
    return TextFormField(
      initialValue: value,
      onChanged: (s) => target[key] = s.trim(),
      keyboardType: numbers.contains(key)
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: key == 'codigoBarras'
            ? 'Déjalo vacío para generar el código al crear'
            : null,
      ),
    );
  }

  Iterable<Widget> controls() sync* {
    if (action == InventoryAction.assign) {
      yield TextField(
        decoration: const InputDecoration(labelText: 'Buscar tenant o usuario'),
        onChanged: (s) => setState(() => filter = s.toLowerCase()),
      );
      for (final key in grants.keys) {
        final selected = grants[key]!;
        yield Text(
          '${fieldLabel(key)} · ${selected.length}',
          style: Theme.of(context).textTheme.titleMedium,
        );
        for (final e in widget.options[key]!.entries.where(
          (e) => e.value.toLowerCase().contains(filter),
        )) {
          yield CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.value),
            value: selected.contains(e.key),
            onChanged: (v) => setState(() {
              if (v == true) {
                selected.add(e.key);
              } else {
                selected.remove(e.key);
              }
            }),
          );
        }
      }
      return;
    }
    if (action == InventoryAction.delivery) {
      yield input('numeroRecepcion');
      yield input('tipo', title: 'Tipo de documento');
      yield input('numero');
      for (final (i, line) in widget.row!.lines.indexed) {
        final pending =
            (num.tryParse(line['cantidadOrdenada'] ?? '') ?? 0) -
            (num.tryParse(line['cantidadRecibida'] ?? '') ?? 0);
        if (pending <= 0) continue;
        yield Text(
          '${line["sku"]} · ${line["bodega"] ?? ""} · Pendiente $pending',
        );
        yield input('cantidadRecibida', line: delivery[i]);
      }
      return;
    }
    final keys = switch (action) {
      InventoryAction.status => ['estadoId', 'observacion'],
      InventoryAction.reject => ['motivoRechazo'],
      InventoryAction.receive ||
      InventoryAction.dispatch ||
      InventoryAction.transfer => [
        'sku',
        'bodega',
        if (action == InventoryAction.transfer) 'bodegaDestino',
        if (action != InventoryAction.transfer ||
            (widget.options['tipoMovimientoConfigId']?.isNotEmpty ?? false))
          'tipoMovimientoConfigId',
        'cantidad',
        if (action == InventoryAction.receive) 'costoUnitario',
        'tipo',
        'numero',
        'motivo',
      ],
      _ => switch (area) {
        InventoryArea.warehouses => [
          'nombre',
          'descripcion',
          if (action == InventoryAction.edit) 'estado',
        ],
        InventoryArea.adjustments => [
          'sku',
          'bodega',
          'tipoAjusteCodigo',
          'causal',
          'cantidad',
          'costoUnitarioReferencia',
          'observacion',
        ],
        InventoryArea.products => [
          'nombre',
          'sku',
          'codigoBarras',
          'precio',
          'moneda',
          'tipo',
          'categoria',
          'unidadMedida',
          'stockMinimo',
          'descripcionCorta',
        ],
        InventoryArea.suppliers => [
          'nombre',
          'nit',
          'tipoProveedorId',
          'correo',
          'telefono',
          'direccion',
          'aplicaIva',
        ],
        InventoryArea.purchases => [
          'proveedorId',
          'concepto',
          'justificacion',
          'numeroRemision',
          'numeroFacturaElectronico',
        ],
        _ => <String>[],
      },
    };
    for (final k in keys) {
      yield input(
        k,
        title: k == 'tipo' && area != InventoryArea.products
            ? 'Tipo de documento'
            : null,
      );
    }
    if (area == InventoryArea.purchases) {
      for (final (i, line) in lines.indexed) {
        yield Column(
          key: ObjectKey(line),
          spacing: 10,
          children: [
            Row(
              children: [
                Expanded(child: Text('Producto ${i + 1}')),
                if (lines.length > 1)
                  IconButton(
                    tooltip: 'Quitar producto',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () => setState(() => lines.remove(line)),
                  ),
              ],
            ),
            for (final k in [
              'sku',
              'bodega',
              'cantidadOrdenada',
              'costoUnitario',
            ])
              input(k, line: line),
          ],
        );
      }
      yield OutlinedButton.icon(
        onPressed: () => setState(() => lines.add({})),
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      );
    }
  }

  void review() {
    for (final k in ['sku', 'codigoBarras', 'moneda']) {
      if (fields[k] != null) fields[k] = fields[k]!.toUpperCase();
    }
    if (fields['proveedorId'] != null) {
      final id = fields['proveedorId'];
      fields['proveedorNombre'] = widget.options['proveedorId']?[id] ?? '';
      fields['nit'] = widget.options['nit']?[id] ?? '';
    }
    final change = InventoryChange(
      action,
      row: widget.row,
      fields: fields,
      grants: action == InventoryAction.assign ? grants : const {},
      lines: action == InventoryAction.delivery
          ? delivery
                .where(
                  (l) =>
                      (l['cantidadRecibida'] ?? '').isNotEmpty &&
                      l['cantidadRecibida'] != '0',
                )
                .toList()
          : area == InventoryArea.purchases
          ? lines
          : const [],
    );
    try {
      ManageInventory.validate(area, change, widget.options);
      Navigator.pop(context, change);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    } on InventoryFailure {
      setState(() => error = 'Revisa los datos y los permisos disponibles.');
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(
          '${action.label} · ${widget.row?.title ?? area.title}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        ...controls(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton(onPressed: review, child: const Text('Revisar')),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    ),
  );
}
