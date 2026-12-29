import '../../../core/network/socket_events.dart';
import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/purchase_notes.dart';
import 'note_dto.dart';

const _base = '/api/inventario/compras';
const _notes = '$_base/notas';
String _segment(String id) {
  if (id.trim().isEmpty ||
      id == '.' ||
      id == '..' ||
      id.contains('/') ||
      id.contains('\\')) {
    throw NoteFailure.invalid;
  }
  return Uri.encodeComponent(id);
}

class PurchaseNotesRemote implements PurchaseNotesRepository {
  const PurchaseNotesRemote(this.api, {this.events = const Stream.empty()});
  final GovernanceRemote api;
  final Stream<SocketInvalidation> events;

  @override
  Stream<void> get changes => events
      .where(
        (e) =>
            e.event.isEmpty ||
            e.scopes.contains('notas-compra') ||
            (e.event == 'inventario:invalidado' && e.scopes.isEmpty),
      )
      .map((_) {});

  Future<T> _guard<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on GovernanceFailure catch (e) {
      throw switch (e) {
        GovernanceFailure.unauthorized => NoteFailure.expired,
        GovernanceFailure.denied => NoteFailure.denied,
        GovernanceFailure.invalid => NoteFailure.invalid,
        GovernanceFailure.conflict => NoteFailure.conflict,
        _ => NoteFailure.unavailable,
      };
    }
  }

  Future<Map> _read(
    String view,
    String path, [
    Map<String, dynamic>? query,
  ]) async => objectOf(await api.requestPath(view, path, query: query));

  @override
  Future<bool> canWrite(String view) =>
      _guard(() async => (await api.methodsFor(view)).contains('POST'));

  @override
  Future<NotePageData> list(String view, NoteFilters filters, int page) =>
      _guard(() async {
        final query = <String, dynamic>{
          'page': page,
          'limit': 20,
          'naturaleza': filters.nature,
          'emisor': filters.issuer,
          'estadoCodigo': filters.status,
          'conceptoCodigo': filters.concept,
          'desde': filters.from,
          'hasta': filters.to,
        }..removeWhere((_, v) => v == '');
        final raw = await _read(view, _notes, query);
        final rows = rowsOf(raw['data']).map((r) => noteOf(r)).toList();
        return (rows: rows, more: rows.length >= 20);
      });

  @override
  Future<PurchaseNote> detail(String view, String id) => _guard(() async {
    final raw = await _read(view, '$_notes/${_segment(id)}');
    return noteOf(objectOf(raw['data']), response: raw);
  });

  @override
  Future<Map<String, num>> summary(String view, String invoice) => _guard(
    () async {
      final raw = await _read(
        view,
        '$_notes/facturas/${_segment(invoice)}/resumen',
      );
      final data = objectOf(raw['data']);
      return {
        for (final key in ['valorOriginal', 'creditos', 'debitos', 'saldoNeto'])
          key: amountOf(data[key]) ?? (throw NoteFailure.invalid),
      };
    },
  );

  @override
  Future<List<NoteConcept>> concepts(String view) => _guard(
    () async =>
        conceptsOf((await _read(view, '$_notes/config/conceptos'))['data']),
  );

  @override
  Future<List<DocumentRef>> documents(
    String view, {
    required bool returns,
    required int page,
  }) => _guard(() async {
    final raw = await _read(
      view,
      '$_base/${returns ? "devoluciones" : "ordenes"}',
      {'page': page, 'limit': 20},
    );
    final rows = rowsOf(raw[returns ? 'items' : 'data']);
    return [
      for (final r in rows)
        (
          id: publicId(r),
          label: [
            textOf(r['numero'] ?? r['codigo'] ?? r['numeroOrden']),
            textOf(r['estadoCodigo'] ?? r['estado']),
            publicId(r),
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
    ];
  });

  @override
  Future<List<PurchaseLine>> lines(
    String view,
    String id, {
    required bool returns,
  }) => _guard(() async {
    final raw = await _read(
      view,
      '$_base/${returns ? "devoluciones" : "ordenes"}/${_segment(id)}',
    );
    return linesOf(objectOf(raw['data']), returns: returns);
  });

  Future<PurchaseNote> _send(
    String view,
    String path,
    Map<String, dynamic> body,
    String key,
  ) => _guard(() async {
    if (key.isEmpty) throw NoteFailure.invalid;
    final raw = objectOf(
      await api.requestPath(
        view,
        path,
        method: 'POST',
        body: body,
        idempotencyKey: key,
      ),
    );
    return noteOf(objectOf(raw['data']), response: raw);
  });

  @override
  Future<PurchaseNote> execute(
    String view,
    PurchaseNote note,
    NoteAction action,
    String key,
  ) async {
    if (!note.actions.contains(action) ||
        !const {
          'enviar',
          'aprobar',
          'rechazar',
          'aplicar',
        }.contains(action.slug)) {
      throw NoteFailure.denied;
    }
    return _send(
      view,
      '$_notes/${_segment(note.id)}/acciones/${action.slug}',
      {},
      key,
    );
  }

  @override
  Future<PurchaseNote> create(
    String view,
    Adjustment adjustment,
    String key,
  ) async {
    if (!await canWrite(view)) throw NoteFailure.denied;
    final c = adjustment.concept;
    final choices = await concepts(view);
    if (!choices.any(
      (v) =>
          v.code == c.code &&
          v.mode == c.mode &&
          v.nature == c.nature &&
          v.needsReturn == c.needsReturn &&
          !v.support &&
          v.allows('EMPRESA'),
    )) {
      throw NoteFailure.conflict;
    }
    final returns = c.mode == NoteMode.returned;
    final source = c.mode == NoteMode.global
        ? <PurchaseLine>[]
        : await lines(
            view,
            returns ? adjustment.returnId : adjustment.order,
            returns: returns,
          );
    adjustment.validate(source);
    return _send(view, _notes, adjustmentBody(adjustment), key);
  }

  @override
  Future<PurchaseNote> importXml(
    String view,
    SupplierXml data,
    String key,
  ) async {
    if (data.xml.trim().isEmpty) throw NoteFailure.invalid;
    if (!await canWrite(view)) throw NoteFailure.denied;
    return _send(view, '$_notes/importar-xml', {
      'xml': data.xml,
      if (data.invoice.isNotEmpty) 'facturaProveedorId': data.invoice,
      if (data.concept.isNotEmpty) 'conceptoCodigo': data.concept,
      if (data.returnId.isNotEmpty) 'devolucionCompraId': data.returnId,
    }, key);
  }
}
