part of 'inventory_remote.dart';

InventoryRow _sale(Map row) {
  final invoice = _map(row['facturaElectronica']);
  final order = _map(_map(row['seguimiento'])['estadoActual']);
  return InventoryRow(
    _text(row['carritoId']),
    _text(
      row['ventaReferencia'] ??
          row['invoiceNumber'] ??
          row['referenciaPago'] ??
          row['id'],
    ),
    _details({
      'Total': '${row["moneda"] ?? ""} ${row["total"] ?? ""}',
      'Kardex': row['estadoKardex'],
      'Motivo': row['motivoKardex'],
      'Salidas': row['kardexSalidasRegistradas'],
      'Cliente': _map(row['facturacion'])['nombre'],
      'Fecha': row['fechaPedido'],
      'Pago': row['pagoEstado'],
      'Estado': order['nombre'] ?? order['estadoNombre'] ?? order['codigo'],
      'Factura': invoice['numero'] ?? row['invoiceNumber'],
      'ID de factura': row['invoiceId'],
      'Transmisión': invoice['estadoTransmision'],
      'CUFE': invoice['cufe'],
    }),
    values: {
      'electronicId': _text(invoice['id'] ?? invoice['iud'] ?? invoice['_id']),
    },
    lines: _list(row['items'])
        .map(
          (i) => _pick(i, [
            'sku',
            'nombre',
            'nombreProducto',
            'cantidad',
            'subtotal',
            'movimientosKardex',
            'stockActualKardex',
          ]),
        )
        .toList(),
    actions: {
      if (order['esFinal'] != true) InventoryAction.status,
      if (invoice.isEmpty && row['puedeGenerarFacturaElectronica'] != false)
        InventoryAction.issue,
      if ((invoice.isNotEmpty || _text(row['invoiceId']).isNotEmpty) &&
          row['puedeReenviarCorreoFactura'] != false)
        InventoryAction.resend,
      if (row['puedeReaplicarKardex'] == true) InventoryAction.reconcile,
    },
  );
}

Set<String> _ids(dynamic value) =>
    value is List ? value.map(_id).where((s) => s.isNotEmpty).toSet() : {};

extension _SalesApi on InventoryRemote {
  Future<InventoryData> _permissions(
    InventoryScope scope,
    String search,
  ) async {
    final raw = await request(scope, '$_forms/opciones');
    final data = _map(_map(raw)['data']);
    if (data['formularios'] is! List) throw InventoryFailure.invalid;
    final policy = _map(data['policy']);
    final options = {
      'tenantIds': _choices(
        _list(data['tenantGlobales']),
        key: 'iud',
        name: 'label',
      ),
      'usuarioIds': {
        for (final u in _list(data['usuarios']))
          if (_id(u).isNotEmpty)
            _id(u): _text(
              u['nombre'] ?? u['correo'] ?? u['email'] ?? u['label'] ?? _id(u),
            ),
      },
    };
    final admin = policy['esDios'] == true;
    final edit = admin || policy['puedeEditarAccionesTenant'] == true;
    final rows = _list(data['formularios'])
        .map((r) {
          final config = _map(r['formulariosConfig']);
          final grants = {
            for (final key in options.keys) key: _ids(config[key]),
          };
          final visible = grants.entries.every(
            (e) => e.value.every(options[e.key]!.containsKey),
          );
          return InventoryRow(
            _id(r),
            _text(r['name']),
            _details({
              'Ruta': r['path'],
              'Asignación': config['modoAsignacion'],
              'Tenants': grants['tenantIds']!.length,
              'Usuarios': grants['usuarioIds']!.length,
              if (!visible) 'Acceso': 'Hay asignaciones fuera de tu alcance.',
            }),
            grants: grants,
            actions: {
              if (edit && visible && (admin || config['soloDios'] != true))
                InventoryAction.assign,
            },
          );
        })
        .where((r) => r.matches(search))
        .toList();
    return InventoryData(
      rows,
      rows.length,
      edit ? await _methods(scope) : <String>{},
      options: options,
    );
  }

  Future<InventoryData> _reconciliation(
    InventoryScope scope,
    String search,
    int page,
  ) async {
    if (search.isEmpty) {
      return const InventoryData(
        [],
        0,
        {},
        summary: 'Escribe el ID para cruzar el documento con el kardex.',
      );
    }
    final raw = await request(
      scope,
      '$_base/ledger/by-invoice/${_segment(search)}',
    );
    final data = _map(_map(raw)['data']);
    if (data['movements'] is! List) throw InventoryFailure.invalid;
    final rows = _list(data['movements']).map((r) {
      final ref = _map(r['referenceDocument']);
      return InventoryRow(
        _id(r),
        [
          r['sku'],
          r['movementType'],
          r['direction'],
        ].whereType<String>().join(' · '),
        _details({
          'Cantidad': r['quantity'],
          'Costo total': r['totalCost'],
          'Costo unitario': r['unitCost'],
          'Tipo': ref['type'],
          'Documento': ref['number'],
          'Motivo': r['reason'],
          'Fecha': r['createdAt'],
        }),
      );
    }).toList();
    return InventoryData(
      rows,
      rows.length,
      {},
      summary: [
        data['documentoTipo'],
        data['invoiceId'] ?? search,
        data['estadoValidacion'] ??
            (data['validada'] == true ? 'Validada' : 'Sin validar'),
        data['mensajeValidacion'],
      ].whereType<String>().join(' · '),
    );
  }

  Future<Choices> _saleChoices(
    InventoryScope scope,
    InventoryAction action,
  ) async {
    if (action != InventoryAction.status) return {};
    return {
      'estadoId': _choices(
        await options(
          scope,
          '/api/carrito/admin/estados-pedido',
          query: {'incluirInactivos': false},
        ),
      ),
    };
  }

  Future<void> _saveSales(InventoryScope scope, InventoryChange change) async {
    final id = change.row!.id;
    switch (change.action) {
      case InventoryAction.assign when scope.area == InventoryArea.permissions:
        final response = await request(
          scope,
          _forms,
          method: 'PUT',
          body: {
            'rutaIds': [id],
            for (final k in ['tenantIds', 'usuarioIds'])
              k: change.grants[k]!.toList(),
          },
        );
        final result = _map(response);
        if (_text(result['actualizadas']) != '1' ||
            _list(result['resultados']).any((r) => r['ok'] != true)) {
          throw InventoryFailure.partial;
        }
      case InventoryAction.issue || InventoryAction.resend
          when scope.area == InventoryArea.sales:
        if (!change.row!.actions.contains(change.action)) {
          throw InventoryFailure.denied;
        }
        final send = change.action == InventoryAction.resend;
        final result = await request(
          scope,
          '$_sales/${_segment(id)}/${send ? "reenviar-correo-factura" : "factura-electronica"}',
          method: 'POST',
          body: {},
        );
        if (send && _map(_map(result)['data'])['enviado'] != true) {
          throw InventoryFailure.unavailable;
        }
        if (!send && _map(result)['creada'] == false) {
          throw InventoryFailure.conflict;
        }
      case InventoryAction.status when scope.area == InventoryArea.sales:
        await request(
          scope,
          '$_sales/${_segment(id)}/estado',
          method: 'PATCH',
          body: _pick(change.fields, ['estadoId', 'observacion']),
        );
      case InventoryAction.reconcile
          when scope.area == InventoryArea.sales &&
              change.row!.actions.contains(InventoryAction.reconcile):
        await request(
          scope,
          '$_sales/${_segment(id)}/reaplicar-kardex',
          method: 'POST',
          body: {},
        );
      default:
        throw InventoryFailure.denied;
    }
  }
}
