enum InventoryArea {
  stock('Existencias'),
  warehouses('Bodegas'),
  ledger('Kardex y movimientos'),
  adjustments('Ajustes'),
  products('Productos y códigos'),
  suppliers('Proveedores'),
  purchases('Órdenes de compra'),
  permissions('Permisos de formularios'),
  sales('Ventas'),
  reconciliation('Conciliación');

  const InventoryArea(this.title);
  final String title;
  bool get paged => switch (this) {
    ledger || adjustments || purchases || sales => true,
    _ => false,
  };
}

enum InventoryAction {
  create('Crear', 'POST'),
  edit('Editar', 'PUT'),
  remove('Eliminar', 'DELETE'),
  receive('Entrada', 'POST'),
  dispatch('Salida', 'POST'),
  transfer('Traslado', 'POST'),
  approve('Aprobar', 'POST'),
  reject('Rechazar', 'POST'),
  confirmOrder('Confirmar orden', 'POST'),
  delivery('Recibir mercancía', 'POST'),
  assign('Editar permisos', 'PUT'),
  status('Cambiar estado', 'PATCH'),
  issue('Generar factura electrónica', 'POST'),
  resend('Reenviar factura por correo', 'POST'),
  manual('Venta manual', 'POST'),
  reconcile('Reaplicar kardex', 'POST');

  const InventoryAction(this.label, this.method);
  final String label, method;
}

class InventoryRow {
  const InventoryRow(
    this.id,
    this.title,
    this.fields, {
    this.values = const {},
    this.lines = const [],
    this.grants = const {},
    this.actions = const {},
  });
  final String id, title;
  final Map<String, String> fields, values;
  final List<Map<String, String>> lines;
  final Map<String, Set<String>> grants;
  final Set<InventoryAction> actions;
  String value(String key) => values[key] ?? '';
  bool matches(String query) => [
    title,
    ...fields.values,
    ...lines.expand((line) => line.values),
  ].any((s) => s.toLowerCase().contains(query.toLowerCase()));
}

typedef Choices = Map<String, Map<String, String>>;

class InventoryData {
  const InventoryData(
    this.rows,
    this.total,
    this.methods, {
    this.options = const {},
    this.summary = '',
  });
  final List<InventoryRow> rows;
  final int total;
  final Set<String> methods;
  final Choices options;
  final String summary;
}

class InventoryScope {
  const InventoryScope(this.area, this.path);
  final InventoryArea area;
  final String path;
}

class InventoryChange {
  const InventoryChange(
    this.action, {
    this.row,
    this.fields = const {},
    this.lines = const [],
    this.grants = const {},
  });
  final InventoryAction action;
  final InventoryRow? row;
  final Map<String, String> fields;
  final List<Map<String, String>> lines;
  final Map<String, Set<String>> grants;
}

enum InventoryFailure implements Exception {
  denied,
  expired,
  invalid,
  conflict,
  unavailable,
  partial,
}

abstract interface class InventoryRepository {
  Future<InventoryData> load(InventoryScope scope, String search, int page);
  Future<Choices> choices(InventoryScope scope, InventoryAction action);
  Future<void> save(InventoryScope scope, InventoryChange change);
}

class ManageInventory {
  const ManageInventory(this.repository);
  final InventoryRepository repository;

  static Set<InventoryAction> primary(InventoryArea area) => switch (area) {
    InventoryArea.sales => const {InventoryAction.manual},
    InventoryArea.stock || InventoryArea.ledger => const {
      InventoryAction.receive,
      InventoryAction.dispatch,
      InventoryAction.transfer,
    },
    InventoryArea.warehouses ||
    InventoryArea.suppliers ||
    InventoryArea.purchases ||
    InventoryArea.adjustments ||
    InventoryArea.products => const {InventoryAction.create},
    _ => const {},
  };

  static bool allowed(
    InventoryArea area,
    InventoryData data,
    InventoryAction action, [
    InventoryRow? row,
  ]) {
    if (!data.methods.contains(action.method)) return false;
    if (row == null) return primary(area).contains(action);
    return row.id.isNotEmpty &&
        data.rows.contains(row) &&
        row.actions.contains(action);
  }

  static num number(String? raw, {bool zero = false}) {
    final n = num.tryParse((raw ?? '').trim().replaceAll(',', '.'));
    if (n == null || !n.isFinite || n < 0 || (!zero && n == 0)) {
      throw FormatException(
        zero
            ? 'Usa un valor de cero o mayor.'
            : 'La cantidad debe ser mayor a cero.',
      );
    }
    return n;
  }

  static void validate(
    InventoryArea area,
    InventoryChange change,
    Choices choices,
  ) {
    final fields = change.fields;
    void requireFields(Map<String, String> values, List<String> keys) {
      for (final key in keys) {
        if ((values[key] ?? '').trim().isEmpty) {
          throw const FormatException('Completa los campos obligatorios.');
        }
      }
    }

    final action = change.action;
    if ({
      InventoryAction.receive,
      InventoryAction.dispatch,
      InventoryAction.transfer,
    }.contains(action)) {
      requireFields(fields, ['sku', 'bodega', 'tipo', 'numero']);
      if (action != InventoryAction.transfer ||
          (choices['tipoMovimientoConfigId']?.isNotEmpty ?? false)) {
        requireFields(fields, ['tipoMovimientoConfigId']);
      }
      number(fields['cantidad']);
      if (action == InventoryAction.receive) {
        number(fields['costoUnitario'], zero: true);
      }
      if (action == InventoryAction.transfer) {
        requireFields(fields, ['bodegaDestino']);
        if (fields['bodega'] == fields['bodegaDestino']) {
          throw const FormatException('Selecciona dos bodegas distintas.');
        }
      }
    }
    if (action == InventoryAction.reject) {
      requireFields(fields, ['motivoRechazo']);
    }
    if (action == InventoryAction.status) requireFields(fields, ['estadoId']);
    if (action == InventoryAction.assign) {
      if (change.row?.id.isEmpty ?? true) throw InventoryFailure.invalid;
      for (final field in ['tenantIds', 'usuarioIds']) {
        final selected = change.grants[field];
        if (selected == null) throw InventoryFailure.invalid;
        final available = choices[field] ?? {};
        if (!selected.every(available.containsKey)) {
          throw InventoryFailure.denied;
        }
      }
    }
    if (action == InventoryAction.delivery) {
      requireFields(fields, ['numeroRecepcion', 'tipo', 'numero']);
      if (change.lines.isEmpty) {
        throw const FormatException('Incluye al menos una cantidad recibida.');
      }
      final seen = <int>{};
      for (final line in change.lines) {
        final index = int.tryParse(line['ordenItemIndex'] ?? '') ?? -1;
        final items = change.row!.lines;
        if (index < 0 ||
            index >= items.length ||
            !seen.add(index) ||
            items[index]['sku'] != line['sku']) {
          throw InventoryFailure.invalid;
        }
        final item = items[index];
        if (number(line['cantidadRecibida']) >
            number(item['cantidadOrdenada']) -
                number(item['cantidadRecibida'] ?? '0', zero: true)) {
          throw const FormatException(
            'La recepción supera la cantidad pendiente.',
          );
        }
      }
    }
    if (action != InventoryAction.create && action != InventoryAction.edit) {
      return;
    }
    switch (area) {
      case InventoryArea.warehouses:
        requireFields(fields, ['nombre']);
      case InventoryArea.adjustments:
        requireFields(fields, ['sku', 'bodega', 'tipoAjusteCodigo', 'causal']);
        number(fields['cantidad']);
        if ((fields['costoUnitarioReferencia'] ?? '').isNotEmpty) {
          number(fields['costoUnitarioReferencia'], zero: true);
        }
      case InventoryArea.products:
        requireFields(fields, ['nombre', 'sku', 'precio']);
        final code = fields['codigoBarras'] ?? '';
        if (code.isNotEmpty && !RegExp(r'^[a-zA-Z0-9]{8,14}$').hasMatch(code)) {
          throw const FormatException(
            'El código de barras requiere de 8 a 14 letras o números.',
          );
        }
        if (number(fields['precio']) < 1) {
          throw const FormatException(
            'El precio debe ser de al menos un peso.',
          );
        }
        if (action == InventoryAction.create) {
          requireFields(fields, ['tipo', 'moneda']);
        }
        if ((fields['stockMinimo'] ?? '').isNotEmpty) {
          number(fields['stockMinimo'], zero: true);
        }
      case InventoryArea.suppliers:
        requireFields(fields, ['nombre', 'nit']);
      case InventoryArea.purchases:
        requireFields(fields, ['concepto', 'proveedorId']);
        if (change.lines.isEmpty) {
          throw const FormatException('Agrega productos a la orden.');
        }
        for (final line in change.lines) {
          requireFields(line, ['sku', 'bodega']);
          number(line['cantidadOrdenada']);
          number(line['costoUnitario'], zero: true);
        }
      default:
        throw InventoryFailure.denied;
    }
  }

  Future<void> call(
    InventoryScope scope,
    InventoryData data,
    InventoryChange change,
    Choices options,
  ) {
    if (!allowed(scope.area, data, change.action, change.row)) {
      throw InventoryFailure.denied;
    }
    validate(scope.area, change, options);
    return repository.save(scope, change);
  }
}
