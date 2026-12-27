import '../../cart/domain/guest_billing.dart';
import '../../cart/data/guest_billing_remote.dart';
import '../domain/manual_sale.dart';
import '../domain/inventory.dart';
import 'inventory_remote.dart';

class ManualSaleRemote implements ManualSalesRepository {
  const ManualSaleRemote(this.api);
  final InventoryRemote api;
  static const endpoint = '/api/carrito/admin/venta-manual';
  String _str(Object? value) => value?.toString().trim() ?? '';

  @override
  Future<SaleCatalog> catalog(InventoryScope scope) async {
    final values = await Future.wait([
      api.options(scope, '/api/productos/admin/ventas/listar'),
      api.options(scope, '/api/inventario/reportes/stock-actual'),
      api.options(scope, '/api/inventario/config/metodos-pago/padres'),
    ]);
    final stock = <String, num>{};
    for (final row in values[1]) {
      final sku = _str(row['sku']).toUpperCase();
      stock[sku] =
          (stock[sku] ?? 0) +
          (num.tryParse(_str(row['cantidadDisponible'])) ?? 0);
    }
    final products = <SaleProduct>[];
    for (final p in values.first) {
      final id = _str(p['id'] ?? p['iud'] ?? p['_id']),
          sku = _str(p['sku']).toUpperCase();
      final relation = p['productoVentaRelacion'];
      final available = stock[sku] ?? 0;
      if (id.isEmpty ||
          sku.isEmpty ||
          available <= 0 ||
          relation is! Map ||
          relation['estado'] == false ||
          relation['manejaVentas'] == false ||
          _str(p['estadoCatalogo']).toUpperCase() != 'ACTIVO') {
        continue;
      }
      final colors = relation['coloresPermitidos'];
      products.add((
        id: id,
        sku: sku,
        available: available,
        label: '$sku · ${p["nombre"] ?? ""}',
        colors: {
          if (colors is List)
            for (final c in colors.whereType<Map>())
              if (_str(c['valor']).isNotEmpty)
                _str(c['valor']): _str(c['nombre'] ?? c['valor']),
        },
      ));
    }
    final payments = <SalePayment>[
      for (final p in values.last)
        if (p['estado'] != false && _str(p['codigo']).isNotEmpty)
          (
            code: _str(p['codigo']),
            label: _str(p['nombreMetodoPago'] ?? p['codigo']),
            cash: [
              'codigo',
              'catalogoMetodoCodigo',
              'pasarelaPago',
            ].any((k) => _str(p[k]).toUpperCase() == 'EFECTIVO'),
          ),
    ];
    return (products: products, payments: payments);
  }

  List<Map<String, dynamic>> _items(List<SaleLine> lines) => [
    for (final line in lines)
      {
        'productoId': line.product.id,
        'cantidad': line.units,
        if (line.color != null) 'colorPantone': line.color,
      },
  ];

  @override
  Future<SaleQuote> preview(InventoryScope scope, List<SaleLine> items) async {
    final response = await api.request(
      scope,
      '$endpoint/previsualizar',
      method: 'POST',
      body: {'items': _items(items)},
    );
    final data = response is Map ? response['data'] : null;
    if (data is! Map) throw InventoryFailure.invalid;
    return (
      subtotal: ManageInventory.number(_str(data['subtotal']), zero: true),
      taxes: ManageInventory.number(_str(data['totalImpuestos']), zero: true),
      total: ManageInventory.number(_str(data['total'])),
    );
  }

  @override
  Future<SaleReceipt> register(
    InventoryScope scope,
    List<SaleLine> items,
    SalePayment payment,
    GuestBilling billing,
    int? received,
  ) async {
    final customer = billing.toJson()
      ..remove('esTerceroAlterno')
      ..remove('terceroId');
    final response = await api.request(
      scope,
      endpoint,
      method: 'POST',
      body: {
        'items': _items(items),
        'metodoPagoCodigo': payment.code,
        'datosFacturacion': customer,
        'aplicaComisionPipelineB': false,
        'pagoYaRecibido': payment.cash,
        if (payment.cash) 'efectivoRecibido': received,
      },
    );
    final data = response is Map ? response['data'] : null;
    if (data is! Map || data.isEmpty) throw InventoryFailure.unavailable;
    final uri = Uri.tryParse(_str(data['wompiCheckoutUrl']));
    return (
      reference: _str(
        data['reference'] ?? data['referenciaManual'] ?? data['invoiceNumber'],
      ),
      link:
          uri != null &&
              uri.isScheme('https') &&
              uri.host.isNotEmpty &&
              uri.userInfo.isEmpty
          ? uri.toString()
          : '',
      change: _str(data['cambio'] ?? data['cambioEfectivo']),
    );
  }
}
