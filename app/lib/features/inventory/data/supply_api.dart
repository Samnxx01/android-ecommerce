part of 'inventory_remote.dart';

InventoryRow _supply(InventoryArea area, Map row) {
  if (area == InventoryArea.suppliers) {
    return InventoryRow(
      _id(row),
      _text(row['nombre']),
      _details({
        'NIT': row['nit'],
        'Estado': _state(row),
        'Correo': row['correo'],
        'Teléfono': row['telefono'],
        'Dirección': row['direccion'],
        'Tipo': row['tipoProveedorNombre'],
        'Ciudad': row['ciudadNombre'],
      }),
      values: {
        ..._pick(row, ['nombre', 'nit', 'correo', 'telefono', 'direccion']),
        'tipoProveedorId': _id(row['tipoProveedorId']),
        'aplicaIva': (row['aplicaIva'] == true).toString(),
      },
      actions: _both,
    );
  }
  final supplier = _map(row['proveedor']);
  final items = _list(row['items'])
      .map(
        (r) => _pick(r, [
          'sku',
          'nombreProducto',
          'bodega',
          'cantidadOrdenada',
          'cantidadRecibida',
          'costoUnitario',
          'subtotal',
        ]),
      )
      .toList();
  final state = _text(row['estado']).toUpperCase();
  final open = items.any(
    (r) =>
        (num.tryParse(r['cantidadOrdenada'] ?? '') ?? 0) >
        (num.tryParse(r['cantidadRecibida'] ?? '') ?? 0),
  );
  final draft = {
    'PENDIENTE',
    'BORRADOR',
    'CREADA',
    'REGISTRADA',
    'PENDIENTE_CONFIRMACION',
  }.contains(state);
  return InventoryRow(
    _id(row),
    _text(row['numeroOrden']),
    _details({
      'Proveedor': supplier['nombre'],
      'Estado': state,
      'NIT': supplier['nit'],
      'Fecha': row['fechaOrden'] ?? row['createdAt'],
      'Concepto': row['concepto'],
      'Remisión': row['numeroRemision'],
      'Factura': row['numeroFacturaElectronico'],
      'Recepciones': row['nRecepciones'],
      'Modo': _map(row['procesoCompra'])['modoRecepcion'],
    }),
    lines: items,
    actions: {
      if (draft) InventoryAction.confirmOrder,
      if (open &&
          !draft &&
          !{'ANULADA', 'RECHAZADA', 'CANCELADA', 'CERRADA'}.contains(state))
        InventoryAction.delivery,
    },
  );
}

extension _SupplyApi on InventoryRemote {
  Future<Choices> _supplyChoices(
    InventoryScope scope,
    InventoryAction action,
  ) async {
    if (action != InventoryAction.create && action != InventoryAction.edit) {
      return {};
    }
    if (scope.area == InventoryArea.suppliers) {
      return {
        'tipoProveedorId': _choices(await options(scope, '$_vendors/tipos')),
      };
    }
    final suppliers = await options(scope, _vendors);
    final products = await options(
      scope,
      '/api/productos/listar',
      query: {'resumenInventario': 'true'},
    );
    return {
      'proveedorId': _choices(suppliers),
      'nit': {for (final s in suppliers) _id(s): _text(s['nit'])},
      'bodega': await _warehouses(scope),
      'sku': {
        for (final p in products)
          if (_text(p['sku']).isNotEmpty && p['estadoProducto'] != false)
            _text(p['sku']): '${p["sku"]} · ${_text(p["nombre"])}',
      },
    };
  }

  Future<void> _saveSupply(InventoryScope scope, InventoryChange change) async {
    final action = change.action, f = change.fields;
    final id = change.row?.id;
    if (scope.area == InventoryArea.suppliers) {
      await request(
        scope,
        id == null ? _vendors : '$_vendors/${_segment(id)}',
        method: action.method,
        body: action == InventoryAction.remove
            ? null
            : {
                ..._pick(f, ['nombre', 'nit', 'tipoProveedorId']),
                for (final k in ['correo', 'telefono', 'direccion'])
                  k: f[k] ?? '',
                'aplicaIva': f['aplicaIva'] == 'true',
              },
      );
      return;
    }
    switch (action) {
      case InventoryAction.create:
        await request(
          scope,
          _orders,
          method: 'POST',
          body: {
            ..._pick(f, [
              'concepto',
              'justificacion',
              'numeroRemision',
              'numeroFacturaElectronico',
            ]),
            'proveedor': {
              'id': f['proveedorId'],
              'nombre': f['proveedorNombre'],
              'nit': f['nit'],
            },
            'items': [
              for (final line in change.lines)
                {
                  'sku': line['sku'],
                  'bodega': line['bodega'],
                  'cantidadOrdenada': ManageInventory.number(
                    line['cantidadOrdenada'],
                  ),
                  'costoUnitario': ManageInventory.number(
                    line['costoUnitario'],
                    zero: true,
                  ),
                },
            ],
          },
        );
      case InventoryAction.confirmOrder:
        await request(
          scope,
          '$_orders/${_segment(id!)}/confirmar',
          method: 'POST',
        );
      case InventoryAction.delivery:
        await request(
          scope,
          '$_orders/${_segment(id!)}/recepciones',
          method: 'POST',
          body: {
            'numeroRecepcion': f['numeroRecepcion'],
            'documentoSoporte': _pick(f, ['tipo', 'numero']),
            'items': [
              for (final line in change.lines)
                {
                  'ordenItemIndex': int.parse(line['ordenItemIndex']!),
                  'sku': line['sku'],
                  'cantidadRecibida': ManageInventory.number(
                    line['cantidadRecibida'],
                  ),
                },
            ],
          },
        );
      default:
        throw InventoryFailure.denied;
    }
  }
}
