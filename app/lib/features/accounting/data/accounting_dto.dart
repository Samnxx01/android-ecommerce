import '../domain/accounting.dart';

typedef Row = Map<String, dynamic>;

List<Row> rows(dynamic response, {String field = 'data'}) {
  final list = response is Map ? response[field] : response;
  if (list is! List || list.any((x) => x is! Map)) {
    throw AccountingFailure.invalid;
  }
  return list.map((e) => Row.from(e as Map)).toList();
}

String fieldText(dynamic value) =>
    value is String || value is num ? value.toString().trim() : '';
Set<String> codes(dynamic values) => values is List
    ? values.map(fieldText).where((s) => s.isNotEmpty).toSet()
    : {};

AccountingEntry entryFrom(AccountingArea area, Row row) {
  String read(String k, [String fallback = '']) =>
      fieldText(row[k]).isEmpty ? fallback : fieldText(row[k]);
  final code = read('codigo');
  if (area == AccountingArea.vouchers) {
    return AccountingEntry(
      read('id'),
      [read('tipo'), read('numero')].join(' ').trim(),
      {
        'Fecha': read('creadoEn', read('fechaPrimera')).split('T').first,
        'Movimientos': read('totalMovimientos'),
        'Productos': read('totalProductos'),
        'Entradas': read('cantidadEntrada'),
        'Salidas': read('cantidadSalida'),
        'Valor de entradas': read('valorEntrada'),
        'Valor de salidas': read('valorSalida'),
        'Último motivo': read('razonUltima'),
      },
      editable: false,
    );
  }
  final isGateway = area == AccountingArea.gateways;
  final id = isGateway ? read('iud', read('_id')) : code;
  final active = row['estado'] != false;
  final name = read(isGateway ? 'nombreMetodoPago' : 'nombre', code);
  final banks = codes(row['bancosAsociados'] ?? row['bancosPse']);
  final uses = isGateway && row['aplicaA'] == null
      ? {'PRODUCTOS', 'MEMBRESIA'}
      : codes(row['aplicaA']);
  final fields = {
    'code': code,
    'name': name,
    'description': read('descripcion'),
    'active': '$active',
    if (area == AccountingArea.rules) ...{
      'type': read('tipo'),
      'scope': read('aplicaEn'),
      'rateCode': read('tarifaCodigo'),
      'rate': read('tarifa', '0'),
      'fixed': read('montoFijo', '0'),
      'base': read('baseCalculo'),
      'cart': '${row['aplicaEnCarrito'] == true}',
      'order': read('orden', '0'),
      'dian': read('codigoDian'),
    },
    if (area == AccountingArea.payments) ...{
      'mode': read('modoBancos', row['esPse'] == true ? 'MULTIPLE' : 'NINGUNO'),
      'dian': read('medioPagoDian'),
    },
    if (isGateway) ...{
      'method': read('catalogoMetodoCodigo'),
      'gateway': read('pasarelaPago'),
    },
  };
  return AccountingEntry(
    id,
    name,
    {
      'Código': code,
      if (area == AccountingArea.rules) ...{
        'Tipo': fields['type']!,
        'Ámbito': fields['scope']!,
        'Tarifa': fields['rate']!,
        'Monto fijo': fields['fixed']!,
        'Base': fields['base']!,
        'En carrito': fields['cart'] == 'true' ? 'Sí' : 'No',
      },
      if (!isGateway) 'Código DIAN': fields['dian']!,
      if (area == AccountingArea.payments) 'Bancos': banks.join(', '),
      if (isGateway) ...{
        'Método': fields['method']!,
        'Pasarela': fields['gateway']!,
        'Uso': uses.join(', '),
      },
      'Descripción': fields['description']!,
    },
    fields: fields,
    banks: banks,
    uses: uses,
    active: active,
    editable: row['puedeEditar'] != false,
    system: row['esSistema'] == true,
  );
}

Row payloadFor(AccountingChange change) {
  final value = change.value;
  final create = change.action == AccountingAction.create;
  if (change.area == AccountingArea.vouchers) {
    return {
      'sku': value('sku').toUpperCase(),
      'bodega': value('warehouse'),
      'direction': value('direction'),
      'quantity': change.number('quantity'),
      'unitCost': change.number('cost'),
      'reason': value('reason'),
      'documentoCodigo': value('document'),
      'usarSecuenciaAutomatica': true,
      'referenceDocument': {
        'type': value('document'),
        'issuedAt': value('date'),
      },
    };
  }
  final gateway = change.area == AccountingArea.gateways;
  return {
    if (create && value('code').isNotEmpty)
      'codigo': value('code').toUpperCase(),
    (gateway ? 'nombreMetodoPago' : 'nombre'): value('name'),
    'descripcion': value('description'),
    'estado': value('active') != 'false',
    if (change.area == AccountingArea.rules) ...{
      'tipo': value('type'),
      'aplicaEn': value('scope'),
      'baseCalculo': value('base'),
      'tarifaCodigo': value('rateCode'),
      'tarifa': change.number('rate'),
      'montoFijo': change.number('fixed'),
      'aplicaEnCarrito': value('cart') == 'true',
      'orden': int.parse(value('order')),
      'codigoDian': value('dian'),
    },
    if (change.area == AccountingArea.payments) ...{
      'medioPagoDian': value('dian'),
      'modoBancos': value('mode'),
      'esPse': value('code').toUpperCase() == 'PSE',
      'bancosAsociados': change.banks.toList(),
    },
    if (gateway) ...{
      'catalogoMetodoCodigo': value('method'),
      'pasarelaPago': value('gateway'),
      'aplicaA': change.uses.toList(),
    },
  };
}
