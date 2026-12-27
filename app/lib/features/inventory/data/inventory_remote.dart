import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/inventory.dart';

part 'stock_api.dart';
part 'catalog_api.dart';
part 'supply_api.dart';
part 'sales_api.dart';

String _text(dynamic value) =>
    value is String || value is num ? value.toString().trim() : '';
String _id(dynamic v) =>
    v is Map ? _text(v['_id'] ?? v['iud'] ?? v['id']) : _text(v);
String _segment(String id) {
  if (id.isEmpty || id == '.' || id == '..') throw InventoryFailure.invalid;
  return Uri.encodeComponent(id);
}

List<Map> _list(dynamic value) =>
    value is List ? value.whereType<Map>().toList() : [];
Map _map(dynamic value) => value is Map ? value : {};
Map<String, String> _pick(Map raw, List<String> keys) => {
  for (final key in keys)
    if (_text(raw[key]).isNotEmpty) key: _text(raw[key]),
};
Map<String, String> _details(Map<String, dynamic> source) => {
  for (final e in source.entries)
    if (_text(e.value).isNotEmpty) e.key: _text(e.value),
};
String _state(Map raw) => raw['estado'] == false ? 'Inactivo' : 'Activo';
Map<String, String> _choices(
  List<Map> items, {
  String? key,
  String name = 'nombre',
}) => {
  for (final row in items)
    if (row['estado'] != false &&
        (key == null ? _id(row) : _text(row[key])).isNotEmpty)
      (key == null ? _id(row) : _text(row[key])): _text(row[name]).isEmpty
          ? _id(row)
          : _text(row[name]),
};

const _base = '/api/inventario';
const _orders = '$_base/compras/ordenes';
const _vendors = '$_base/compras/proveedores';
const _bodegas = '$_base/bodegas';
const _adjust = '$_base/ajustes';
const _sales = '/api/carrito/admin/pedidos-aprobados';
const _forms = '$_base/config/formularios-autorizacion';
const _both = {InventoryAction.edit, InventoryAction.remove};

class InventoryRemote implements InventoryRepository {
  const InventoryRemote(this.remote);
  final GovernanceRemote remote;

  Future<dynamic> request(
    InventoryScope scope,
    String url, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
  }) async {
    try {
      return await remote.requestPath(
        scope.path,
        url,
        method: method,
        body: body,
        query: query,
      );
    } on GovernanceFailure catch (e) {
      throw switch (e) {
        GovernanceFailure.unauthorized => InventoryFailure.expired,
        GovernanceFailure.denied => InventoryFailure.denied,
        GovernanceFailure.invalid => InventoryFailure.invalid,
        GovernanceFailure.conflict => InventoryFailure.conflict,
        GovernanceFailure.unavailable => InventoryFailure.unavailable,
      };
    }
  }

  Future<Set<String>> _methods(InventoryScope scope) async {
    try {
      final raw = await request(
        scope,
        '/api/seguridad/rutas/mis-acciones',
        query: {'paths': scope.path},
      );
      final values = _map(_map(raw)['data'] ?? raw)['metodos'];
      if (values is List) {
        return values.whereType<String>().map((v) => v.toUpperCase()).toSet();
      }
    } on InventoryFailure catch (e) {
      if (e == InventoryFailure.expired) rethrow;
    }
    return {};
  }

  Future<List<Map>> options(
    InventoryScope scope,
    String url, {
    Map<String, dynamic>? query,
  }) async {
    final raw = await request(scope, url, query: query);
    final value = raw is Map ? raw['data'] : raw;
    if (value is! List) throw InventoryFailure.invalid;
    return _list(value);
  }

  @override
  Future<InventoryData> load(
    InventoryScope scope,
    String search,
    int page,
  ) async {
    final area = scope.area;
    if (area == InventoryArea.permissions) return _permissions(scope, search);
    if (area == InventoryArea.reconciliation) {
      return _reconciliation(scope, search, page);
    }
    final url = switch (area) {
      InventoryArea.stock => '$_base/reportes/stock-actual',
      InventoryArea.ledger => '$_base/kardex',
      InventoryArea.adjustments => _adjust,
      InventoryArea.warehouses => _bodegas,
      InventoryArea.suppliers => _vendors,
      InventoryArea.purchases => _orders,
      InventoryArea.products => '/api/productos/listar',
      InventoryArea.sales => _sales,
      _ => throw InventoryFailure.invalid,
    };
    final raw = await request(
      scope,
      url,
      query: {
        if (area.paged) ...{
          'limit': 20,
          if (area == InventoryArea.sales)
            'skip': (page - 1) * 20
          else
            'page': page,
        },
        if (search.isNotEmpty && area.paged)
          (area == InventoryArea.sales ? 'q' : 'sku'): search,
      },
    );
    final value = raw is Map ? raw['data'] : raw;
    if (value is! List) throw InventoryFailure.invalid;
    final rows = _list(value)
        .map(
          (r) => switch (area) {
            InventoryArea.products => _product(r),
            InventoryArea.suppliers ||
            InventoryArea.purchases => _supply(area, r),
            InventoryArea.sales => _sale(r),
            _ => _stock(area, r),
          },
        )
        .where((r) => area.paged || search.isEmpty || r.matches(search))
        .toList();
    final methods = await _methods(scope);
    final total = area.paged ? int.tryParse(_text(_map(raw)['total'])) : null;
    return InventoryData(
      rows,
      total ?? rows.length,
      methods,
      summary: _summary(area, rows, _map(raw)),
    );
  }

  @override
  Future<Choices> choices(InventoryScope scope, InventoryAction action) =>
      switch (scope.area) {
        InventoryArea.purchases ||
        InventoryArea.suppliers => _supplyChoices(scope, action),
        InventoryArea.products => _productChoices(scope, action),
        InventoryArea.sales => _saleChoices(scope, action),
        _ => _stockChoices(scope, action),
      };

  @override
  Future<void> save(InventoryScope scope, InventoryChange change) =>
      switch (scope.area) {
        InventoryArea.purchases ||
        InventoryArea.suppliers => _saveSupply(scope, change),
        InventoryArea.products => _saveProduct(scope, change),
        InventoryArea.permissions ||
        InventoryArea.sales => _saveSales(scope, change),
        InventoryArea.reconciliation => throw InventoryFailure.denied,
        _ => _saveStock(scope, change),
      };
}
