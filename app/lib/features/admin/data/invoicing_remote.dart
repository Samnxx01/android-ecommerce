import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/invoicing.dart';

String _s(dynamic v) => v is String || v is num ? v.toString().trim() : '';
Map _m(dynamic v) => v is Map ? v : const {};
List<Map> _rows(dynamic result) {
  final rows = _m(result)['data'];
  if (rows is! List) throw GovernanceFailure.invalid;
  return rows.whereType<Map>().toList();
}

String _id(String value) {
  if (value.trim().isEmpty || value == '.' || value == '..') {
    throw GovernanceFailure.invalid;
  }
  return Uri.encodeComponent(value);
}

class InvoicingRemote implements InvoicingRepository, InvoiceHistory {
  const InvoicingRemote(this.remote);
  final GovernanceRemote remote;
  static const orders = '/api/carrito/admin/pedidos-aprobados';
  static const trace = '/api/dian/trazabilidad';

  Future<String> _environment(String view) async {
    try {
      final res = await remote.requestPath(
        view,
        '/api/dian/configuracion/entorno',
      );
      final value = _s(_m(_m(_m(res)['data'])['efectivo'])['ambiente']);
      if (value.isNotEmpty) return value;
    } on GovernanceFailure catch (e) {
      if (e == GovernanceFailure.unauthorized) rethrow;
    }
    return 'Entorno sin verificar';
  }

  @override
  Future<SalesPageData> list(
    SalesResource resource,
    String view,
    String search,
    int page,
  ) async {
    final isOrder = resource == SalesResource.orders;
    final raw = await remote.requestPath(
      view,
      isOrder ? orders : '$trace/facturas',
      query: isOrder
          ? {
              'limit': 20,
              'skip': (page - 1) * 20,
              if (search.isNotEmpty) 'q': search,
            }
          : {'busqueda': search},
    );
    final rows = _rows(raw).map((row) {
      final electronic = _m(row['facturaElectronica']);
      final id = _s(
        isOrder ? row['carritoId'] : row['iud'] ?? row['_id'] ?? row['id'],
      );
      return SalesRecord(
        id: id,
        number: _s(
          row['invoiceNumber'] ??
              row['ventaReferencia'] ??
              row['referenciaPago'] ??
              id,
        ),
        customer: _s(
          isOrder
              ? _m(row['facturacion'])['nombre']
              : _m(row['customer'])['name'],
        ),
        total: [
          _s(row['moneda'] ?? row['currency']),
          _s(row['total']),
        ].where((s) => s.isNotEmpty).join(' '),
        status: _s(
          isOrder
              ? electronic['estadoTransmision'] ?? row['pagoEstado']
              : _m(row['transmission'])['status'],
        ),
        cufe: _s(isOrder ? electronic['cufe'] : row['cufe']),
        invoiceId: isOrder
            ? _s(electronic['id'] ?? electronic['iud'] ?? electronic['_id'])
            : id,
        invoiced: !isOrder || electronic.isNotEmpty,
        canIssue: isOrder && row['puedeGenerarFacturaElectronica'] != false,
      );
    }).toList();
    final methods = await remote.methodsFor(view);
    return SalesPageData(
      rows,
      methods.contains('POST'),
      environment: await _environment(view),
      total: int.tryParse(_s(_m(raw)['total'])) ?? rows.length,
    );
  }

  @override
  Future<String> issue(String view, String orderId) async {
    final result = await remote.requestPath(
      view,
      '$orders/${_id(orderId)}/factura-electronica',
      method: 'POST',
      body: {},
    );
    return _m(result)['creada'] == false
        ? 'El pedido ya tenía factura.'
        : 'Solicitud de emisión procesada. Verifica la factura y su estado DIAN.';
  }

  @override
  Future<String> transmit(String view, String invoiceId) async {
    final result = await remote.requestPath(
      view,
      '/api/invoices/${_id(invoiceId)}/transmit',
      method: 'POST',
    );
    final status = _s(_m(_m(_m(result)['data'])['transmission'])['status']);
    return 'Transmisión solicitada${status.isEmpty ? "" : " · $status"}. Consulta el historial para confirmar el resultado.';
  }

  @override
  Future<List<InvoiceEvent>> history(
    String view,
    String invoiceId,
    int page,
  ) async {
    final raw = await remote.requestPath(
      view,
      '$trace/factura/${_id(invoiceId)}',
      query: {'limit': 20, 'skip': (page - 1) * 20},
    );
    return [
      for (final r in _rows(raw))
        InvoiceEvent(
          _s(r['tipoEvento']),
          _s(r['createdAt']),
          _s(r['estadoNuevo']),
          _s(r['mensaje']),
          _s(r['origen']),
        ),
    ];
  }
}
