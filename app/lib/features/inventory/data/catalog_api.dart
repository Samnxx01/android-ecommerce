part of 'inventory_remote.dart';

InventoryRow _product(Map row) {
  final category = row['categoria'];
  return InventoryRow(
    _text(row['iud'] ?? row['_id'] ?? row['id']),
    _text(row['nombre']),
    _details({
      'SKU': row['sku'],
      'Código de barras': row['codigoBarras'],
      'Formato': row['formatoCodigoBarras'],
      'Precio': [
        row['moneda'],
        row['precio'],
      ].where((v) => v != null).join(' '),
      'Estado': row['estadoCatalogo'],
      'Stock mínimo': row['stockMinimo'],
      'Tipo': row['tipo'],
      'Categoría': category is Map ? category['nombre'] : category,
      'Unidad': row['unidadMedida'],
      'Descripción': row['descripcionCorta'],
    }),
    values: {
      ..._pick(row, [
        'sku',
        'nombre',
        'moneda',
        'precio',
        'tipo',
        'descripcionCorta',
        'codigoBarras',
        'stockMinimo',
        'unidadMedida',
      ]),
      'categoria': _id(category),
    },
    actions: row['estadoProducto'] == false
        ? const {InventoryAction.edit}
        : _both,
  );
}

extension _ProductApi on InventoryRemote {
  Future<Choices> _productChoices(
    InventoryScope scope,
    InventoryAction action,
  ) async {
    if (action == InventoryAction.remove) return {};
    final lists = await Future.wait([
      options(scope, '/api/productos/tipos'),
      options(scope, '/api/productos/categorias'),
    ]);
    return {
      'tipo': _choices(lists[0], key: 'codigo'),
      'categoria': _choices(lists[1]),
    };
  }

  Future<void> _saveProduct(
    InventoryScope scope,
    InventoryChange change,
  ) async {
    final action = change.action;
    const base = '/api/productos/admin';
    if (action == InventoryAction.remove) {
      await request(
        scope,
        '$base/desactivar/${_segment(change.row!.id)}',
        method: 'DELETE',
      );
      return;
    }
    final f = change.fields;
    final code = (f['codigoBarras'] ?? '').trim().toUpperCase();
    if (code.isNotEmpty && !RegExp(r'^[A-Z0-9]{8,14}$').hasMatch(code)) {
      throw InventoryFailure.invalid;
    }
    final payload = <String, dynamic>{
      ..._pick(f, ['nombre', 'moneda', 'tipo', 'unidadMedida', 'categoria']),
      'sku': f['sku']!.toUpperCase(),
      if (code.isNotEmpty) 'codigoBarras': code,
      if (f.containsKey('descripcionCorta'))
        'descripcionCorta': f['descripcionCorta'],
      'precio': ManageInventory.number(f['precio']),
      if ((f['stockMinimo'] ?? '').isNotEmpty)
        'stockMinimo': ManageInventory.number(f['stockMinimo'], zero: true),
    };
    final create = action == InventoryAction.create;
    if (!create && action != InventoryAction.edit) {
      throw InventoryFailure.denied;
    }
    await request(
      scope,
      create ? '$base/crear' : '$base/${_segment(change.row!.id)}',
      method: action.method,
      body: payload,
    );
  }
}
