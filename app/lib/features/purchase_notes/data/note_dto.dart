import '../domain/purchase_notes.dart';

String textOf(dynamic value) =>
    value is String || value is num ? value.toString().trim() : '';
String publicId(dynamic value) {
  if (value is! Map) return textOf(value);
  for (final k in ['iud', '_id', 'id']) {
    final id = textOf(value[k]);
    if (id.isNotEmpty) return id;
  }
  return '';
}

Map objectOf(dynamic x) => x is Map ? x : throw NoteFailure.invalid;
List<Map> rowsOf(dynamic value) {
  if (value is! List || value.any((r) => r is! Map)) throw NoteFailure.invalid;
  return value.cast<Map>();
}

num? amountOf(dynamic x) {
  final n = num.tryParse(textOf(x));
  return n != null && n.isFinite ? n : null;
}

String _day(dynamic value) => textOf(value).split('T').first;
List<String> _messages(dynamic list) => list is List
    ? [for (final m in list) textOf(m is Map ? m['mensaje'] : m)]
    : [];

List<NoteAction> actionsOf(dynamic values) {
  if (values is! List) return [];
  final bySlug = <String, NoteAction>{};
  for (final t in values) {
    final row = t is Map ? t : const {};
    final slug = textOf(t is String ? t : row['accion']).toLowerCase();
    if (!const {'aplicar', 'enviar', 'aprobar', 'rechazar'}.contains(slug)) {
      continue;
    }
    final name = textOf(row['nombre']);
    bySlug[slug] = (
      slug: slug,
      label: name.isEmpty
          ? '${slug[0].toUpperCase()}${slug.substring(1)}'
          : name,
      target: textOf(row['estadoDestinoCodigo']),
      accounting:
          slug == 'aplicar' ||
          row['aplicaKardex'] == true ||
          row['generaComprobanteContable'] == true ||
          row['consumeDocumentoSoporte'] == true ||
          row['generaReversa'] == true,
    );
  }
  return bySlug.values.toList();
}

PurchaseNote noteOf(Map row, {Map? response}) {
  final id = publicId(row);
  final nature = textOf(row['naturaleza']);
  if (id.isEmpty || !const {'CREDITO', 'DEBITO'}.contains(nature)) {
    throw NoteFailure.invalid;
  }
  final totals = objectOf(row['totales'] ?? {});
  final validation = objectOf(row['validacion'] ?? {});
  return PurchaseNote(
    id: id,
    nature: nature,
    number: textOf(row['numero']),
    state: textOf(row['estadoCodigo']),
    issuer: textOf(row['emisor']),
    concept: textOf(row['conceptoCodigo']),
    total: amountOf(totals['total']),
    date: _day(row['fechaEmision']),
    invoice: publicId(row['facturaProveedorId']),
    actions: actionsOf(response?['transicionesPermitidas']),
    details: {
      'Proveedor': publicId(row['proveedorId']),
      'Orden': publicId(row['ordenCompraId']),
      'Factura': publicId(row['facturaProveedorId']),
      'CUDE': textOf(row['cude']),
      'Subtotal': textOf(totals['subtotal']),
      'Impuestos': textOf(totals['impuestos']),
    },
    inconsistent:
        validation['estado'] == 'INCONSISTENTE' ||
        response?['inconsistente'] == true,
    messages: {
      ..._messages(validation['mensajes']),
      ..._messages(response?['errores']),
    }.where((s) => s.isNotEmpty).toList(),
    lines: [
      for (final r in rowsOf(row['items'] ?? []))
        (
          sku: textOf(r['sku']),
          quantity: amountOf(r['cantidad']) ?? 0,
          difference: amountOf(r['diferencia']),
        ),
    ],
    history: [
      for (final h in rowsOf(row['historialEstados'] ?? []))
        [
          _day(h['fecha']),
          textOf(h['accion']),
          textOf(h['estadoNuevo']),
          textOf(h['usuarioNombre']),
          textOf(h['comentario']),
        ].where((s) => s.isNotEmpty).join(' · '),
    ],
  );
}

List<NoteConcept> conceptsOf(dynamic data) => [
  for (final r in rowsOf(data))
    if (r['activo'] != false &&
        textOf(r['codigo']).isNotEmpty &&
        const {'CREDITO', 'DEBITO'}.contains(r['naturaleza']))
      NoteConcept(
        textOf(r['codigo']),
        textOf(r['nombre']),
        textOf(r['naturaleza']),
        r['permiteSinItems'] == true
            ? NoteMode.global
            : r['afectaCantidad'] == true
            ? (r['requiereDevolucionCompra'] == true
                  ? NoteMode.returned
                  : NoteMode.quantity)
            : r['afectaCosto'] == true
            ? NoteMode.price
            : NoteMode.missing,
        needsReturn: r['requiereDevolucionCompra'] == true,
        support: r['requiereSoporte'] == true,
        emitters: r['emisoresPermitidos'] is List
            ? (r['emisoresPermitidos'] as List).map(textOf).toSet()
            : {},
      ),
];

List<PurchaseLine> linesOf(Map row, {required bool returns}) {
  if (returns && const {'ANULADA', 'RECHAZADA'}.contains(row['estadoCodigo'])) {
    throw NoteFailure.conflict;
  }
  final lines = <(String, int?), PurchaseLine>{};
  for (final item in rowsOf(row['items'] ?? [])) {
    final raw = textOf(item['sku']);
    if (raw.isEmpty) throw NoteFailure.invalid;
    final sku = returns ? raw : raw.toUpperCase();
    final index = returns
        ? int.tryParse(textOf(item['recepcionItemIndex']))
        : null;
    final prior = lines[(sku, index)];
    if (returns && (index == null || index < 0 || prior != null)) {
      throw NoteFailure.invalid;
    }
    final received = amountOf(item['cantidadRecibida']) ?? 0;
    final quantity = returns
        ? amountOf(item['cantidad'])
        : received > 0
        ? received
        : amountOf(item['cantidadOrdenada']);
    if (quantity == null || quantity < 0) throw NoteFailure.invalid;
    lines[(sku, index)] = (
      sku: sku,
      index: index,
      quantity: quantity + (prior?.quantity ?? 0),
      cost: prior?.cost ?? amountOf(item['costoUnitario']) ?? 0,
    );
  }
  return lines.values.toList();
}

Map<String, dynamic> adjustmentBody(Adjustment draft) => {
  'ordenCompraId': draft.order,
  'conceptoCodigo': draft.concept.code,
  if (draft.returnId.isNotEmpty) 'devolucionCompraId': draft.returnId,
  if (draft.value != null) 'valorGlobal': draft.value,
  if (draft.items.isNotEmpty)
    'items': [
      for (final item in draft.items)
        {
          'sku': item.sku,
          'cantidad': item.quantity,
          if (item.price != null) 'valorUnitarioNuevo': item.price,
          if (item.index != null) 'recepcionItemIndex': item.index,
        },
    ],
};
