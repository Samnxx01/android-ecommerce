part of 'inventory_remote.dart';

InventoryRow _stock(InventoryArea area, Map row) {
  final id = _id(row);
  final fields = _pick(row, [
    'nombre',
    'descripcion',
    'sku',
    'bodega',
    'estado',
    'cantidadDisponible',
  ]);
  if (area == InventoryArea.warehouses) {
    return InventoryRow(
      id,
      _text(row['nombre']),
      _details({
        'Estado': _state(row),
        'Descripción': row['descripcion'],
        'Departamento': row['departamentoNombre'],
        'Ciudad': row['ciudadNombre'],
      }),
      values: {...fields, 'estado': (row['estado'] != false).toString()},
      actions: _both,
    );
  }
  final balance = _map(row['saldoBodega']),
      location = _map(row['ubicacion']),
      doc = _map(row['documentoRelacionado']);
  final isStock = area == InventoryArea.stock;
  final adjustment = area == InventoryArea.adjustments;
  final count = isStock ? row['cantidadDisponible'] : row['cantidad'];
  final title = [
    if (!isStock) _text(row[adjustment ? 'tipoAjuste' : 'tipoMovimiento']),
    _text(row['sku']),
    _text(row['nombreProducto']),
  ].where((v) => v.isNotEmpty).join(' · ');
  return InventoryRow(
    id,
    title,
    _details({
      isStock ? 'Disponible' : 'Cantidad': count,
      'Bodega': row['bodega'],
      'Estado': row['estado'],
      'Destino': row['bodegaDestino'],
      'Fecha': row['createdAt'],
      'Documento': [doc['tipo'], doc['numero']].whereType<String>().join(' '),
      'Motivo': row['motivo'] ?? row['causal'],
      'Observación': row['observacion'],
      'Costo unitario':
          row['costoUnitario'] ??
          row['costoPromedioUnitario'] ??
          row['costoUnitarioReferencia'],
      'Valor': row['valorActual'] ?? row['valorTotal'] ?? row['costoTotal'],
      if (row['saldoBodegaNoGarantizado'] != true) ...{
        'Saldo anterior': balance['cantidadAnterior'],
        'Saldo posterior': balance['cantidadPosterior'],
      },
      'Proveedor': row['proveedorNombre'],
      'Orden': row['numeroOrdenProveedor'],
      'Ubicación': [
        location['pasillo'],
        location['estante'],
        location['nivel'],
      ].whereType<String>().join(' / '),
    }),
    values: fields,
    actions: adjustment && row['estado'] == 'SOLICITADO'
        ? const {InventoryAction.approve, InventoryAction.reject}
        : const {},
  );
}

String _summary(InventoryArea area, List<InventoryRow> rows, Map raw) {
  if (area == InventoryArea.stock) {
    final units = rows.fold<num>(
      0,
      (n, r) => n + (num.tryParse(r.value('cantidadDisponible')) ?? 0),
    );
    return '$units unidades disponibles';
  }
  if (area == InventoryArea.adjustments && raw['resumen'] is Map) {
    return '${raw["resumen"]["pendientes"] ?? 0} pendientes';
  }
  if (area == InventoryArea.sales && raw['totalVentasAprobadas'] != null) {
    return 'Ventas · ${raw["moneda"] ?? ""} ${raw["totalVentasAprobadas"]}';
  }
  return '';
}

extension _StockApi on InventoryRemote {
  Future<Map<String, String>> _warehouses(InventoryScope scope) async =>
      _choices(await options(scope, _bodegas), key: 'nombre');

  Future<Choices> _stockChoices(
    InventoryScope scope,
    InventoryAction action,
  ) async {
    if (action == InventoryAction.create &&
        scope.area == InventoryArea.adjustments) {
      final data = await Future.wait([
        _warehouses(scope),
        options(
          scope,
          '$_adjust/tipos',
        ).then((v) => _choices(v, key: 'codigo')),
        options(
          scope,
          '$_adjust/causales',
        ).then((v) => _choices(v, key: 'codigo')),
      ]);
      return {
        'bodega': data[0],
        'tipoAjusteCodigo': data[1],
        'causal': data[2],
      };
    }
    if ({
      InventoryAction.receive,
      InventoryAction.dispatch,
      InventoryAction.transfer,
    }.contains(action)) {
      final types = await options(
        scope,
        '$_base/tipos-movimiento',
        query: action == InventoryAction.transfer
            ? null
            : {
                'naturaleza': action == InventoryAction.receive
                    ? 'ENTRADA'
                    : 'SALIDA',
              },
      );
      final available = types.where((t) {
        final key = '${t["codigo"]} ${t["nombre"]}'.toUpperCase();
        if (action == InventoryAction.transfer) return key.contains('TRASLADO');
        return !key.contains('TRASLADO') && !key.contains('COMPRA');
      }).toList();
      return {
        'bodega': await _warehouses(scope),
        'tipoMovimientoConfigId': _choices(available),
      };
    }
    return {};
  }

  Future<void> _saveStock(InventoryScope scope, InventoryChange change) async {
    final action = change.action, f = change.fields;
    final id = change.row?.id;
    final method = action.method;
    num quantity() => ManageInventory.number(f['cantidad']);
    switch (action) {
      case InventoryAction.receive:
      case InventoryAction.dispatch:
      case InventoryAction.transfer:
        final transfer = action == InventoryAction.transfer;
        final suffix = transfer
            ? 'traslado'
            : action == InventoryAction.receive
            ? 'entrada'
            : 'salida';
        await request(
          scope,
          '$_base/movimientos/$suffix',
          method: method,
          body: {
            ..._pick(f, ['sku', 'tipoMovimientoConfigId', 'motivo']),
            if (transfer) ...{
              'bodegaOrigen': f['bodega'],
              'bodegaDestino': f['bodegaDestino'],
            } else
              'bodega': f['bodega'],
            'cantidad': quantity(),
            if (action == InventoryAction.receive)
              'costoUnitario': ManageInventory.number(
                f['costoUnitario'],
                zero: true,
              ),
            'documentoRelacionado': _pick(f, ['tipo', 'numero']),
          },
        );
      case InventoryAction.create when scope.area == InventoryArea.adjustments:
        await request(
          scope,
          _adjust,
          method: method,
          body: {
            ..._pick(f, [
              'sku',
              'bodega',
              'bodegaDestino',
              'tipoAjusteCodigo',
              'causal',
              'observacion',
            ]),
            'cantidad': quantity(),
            if ((f['costoUnitarioReferencia'] ?? '').isNotEmpty)
              'costoUnitarioReferencia': ManageInventory.number(
                f['costoUnitarioReferencia'],
                zero: true,
              ),
          },
        );
      case InventoryAction.approve:
      case InventoryAction.reject:
        final reject = action == InventoryAction.reject;
        await request(
          scope,
          '$_adjust/${_segment(id!)}/${reject ? "rechazar" : "aprobar"}',
          method: method,
          body: reject ? {'motivoRechazo': f['motivoRechazo']} : null,
        );
      case InventoryAction.create:
      case InventoryAction.edit:
      case InventoryAction.remove:
        if (scope.area != InventoryArea.warehouses) {
          throw InventoryFailure.denied;
        }
        await request(
          scope,
          id == null ? _bodegas : '$_bodegas/${_segment(id)}',
          method: method,
          body: action == InventoryAction.remove
              ? null
              : {
                  'nombre': f['nombre'],
                  'descripcion': f['descripcion'] ?? '',
                  if (id != null) 'estado': f['estado'] == 'true',
                },
        );
      default:
        throw InventoryFailure.denied;
    }
  }
}
