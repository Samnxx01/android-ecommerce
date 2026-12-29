enum NoteFailure implements Exception {
  expired,
  denied,
  invalid,
  conflict,
  unavailable,
}

enum NoteMode { global, price, missing, quantity, returned }

typedef NoteAction = ({
  String slug,
  String label,
  String target,
  bool accounting,
});
typedef NoteItem = ({String sku, num quantity, num? difference});
typedef PurchaseLine = ({String sku, num quantity, num cost, int? index});
typedef DocumentRef = ({String id, String label});
typedef NotePageData = ({List<PurchaseNote> rows, bool more});
typedef NoteFilters = ({
  String nature,
  String issuer,
  String status,
  String concept,
  String from,
  String to,
});
const emptyFilters = (
  nature: '',
  issuer: '',
  status: '',
  concept: '',
  from: '',
  to: '',
);

class PurchaseNote {
  const PurchaseNote({
    required this.id,
    required this.number,
    required this.nature,
    required this.state,
    required this.issuer,
    required this.concept,
    required this.date,
    required this.total,
    this.invoice = '',
    this.details = const {},
    this.lines = const [],
    this.history = const [],
    this.messages = const [],
    this.inconsistent = false,
    this.actions = const [],
  });
  final String id, number, nature, state, issuer, concept, date, invoice;
  final num? total;
  final bool inconsistent;
  final List<NoteItem> lines;
  final List<String> history, messages;
  final List<NoteAction> actions;
  final Map<String, String> details;
  String get label =>
      '${nature == "CREDITO" ? "Crédito" : "Débito"} · ${number.isEmpty ? id : number}';
}

class NoteConcept {
  const NoteConcept(
    this.code,
    this.name,
    this.nature,
    this.mode, {
    this.support = false,
    this.emitters = const {},
    this.needsReturn = false,
  });
  final String code, name, nature;
  final NoteMode mode;
  final bool support, needsReturn;
  final Set<String> emitters;
  bool allows(String issuer) => emitters.isEmpty || emitters.contains(issuer);
}

class NoteLine {
  const NoteLine(this.sku, this.quantity, {this.price, this.index});
  final String sku;
  final num quantity;
  final num? price;
  final int? index;
}

class Adjustment {
  const Adjustment(
    this.order,
    this.concept, {
    this.value,
    this.returnId = '',
    this.items = const [],
  });
  final String order, returnId;
  final NoteConcept concept;
  final num? value;
  final List<NoteLine> items;

  void validate(List<PurchaseLine> available) {
    if (order.isEmpty ||
        concept.code.isEmpty ||
        !concept.allows('EMPRESA') ||
        concept.support) {
      throw NoteFailure.invalid;
    }
    if ((concept.needsReturn || concept.mode == NoteMode.returned) &&
        returnId.isEmpty) {
      throw const FormatException('Selecciona una devolución de compra.');
    }
    if (concept.mode == NoteMode.global) {
      if (value == null ||
          !value!.isFinite ||
          value! <= 0 ||
          items.isNotEmpty) {
        throw const FormatException('Indica un valor global mayor que cero.');
      }
      return;
    }
    if (items.isEmpty || value != null) {
      throw const FormatException('Indica al menos un producto.');
    }
    final keys = <(String, int?)>{};
    for (final line in items) {
      final sku = line.sku;
      final initial = available
          .where((e) => e.sku == sku && e.index == line.index)
          .firstOrNull;
      if (initial == null || !keys.add((sku, line.index))) {
        throw NoteFailure.conflict;
      }
      if (!line.quantity.isFinite ||
          line.quantity <= 0 ||
          (concept.mode != NoteMode.quantity &&
              line.quantity > initial.quantity)) {
        throw FormatException(
          'Revisa la cantidad de $sku. Recibido · ${initial.quantity}.',
        );
      }
      final price = line.price;
      if (concept.mode == NoteMode.price) {
        if (price == null ||
            !price.isFinite ||
            price < 0 ||
            (concept.nature == 'CREDITO'
                ? price >= initial.cost
                : price <= initial.cost)) {
          throw FormatException(
            'El nuevo precio de $sku debe ser ${concept.nature == "CREDITO" ? "menor" : "mayor"} que ${initial.cost}.',
          );
        }
      } else if (price != (concept.mode == NoteMode.missing ? 0 : null)) {
        throw NoteFailure.invalid;
      }
      if (concept.mode == NoteMode.returned &&
          (line.index == null || line.quantity != initial.quantity)) {
        throw NoteFailure.conflict;
      }
    }
    if (concept.mode == NoteMode.returned && items.length != available.length) {
      throw NoteFailure.conflict;
    }
  }
}

class SupplierXml {
  const SupplierXml(
    this.xml, {
    this.invoice = '',
    this.concept = '',
    this.returnId = '',
  });
  final String xml, invoice, concept, returnId;
}

abstract interface class PurchaseNotesRepository {
  Stream<void> get changes;
  Future<bool> canWrite(String view);
  Future<NotePageData> list(String view, NoteFilters filters, int page);
  Future<PurchaseNote> detail(String view, String id);
  Future<Map<String, num>> summary(String view, String invoice);
  Future<List<NoteConcept>> concepts(String view);
  Future<List<DocumentRef>> documents(
    String view, {
    required bool returns,
    required int page,
  });
  Future<List<PurchaseLine>> lines(
    String view,
    String id, {
    required bool returns,
  });
  Future<PurchaseNote> execute(
    String view,
    PurchaseNote note,
    NoteAction action,
    String key,
  );
  Future<PurchaseNote> create(String view, Adjustment adjustment, String key);
  Future<PurchaseNote> importXml(String view, SupplierXml data, String key);
}

class ChangeNoteState {
  const ChangeNoteState(this.repository);
  final PurchaseNotesRepository repository;
  Future<PurchaseNote> call(
    String view,
    PurchaseNote note,
    NoteAction action,
    String key,
  ) async {
    if (!note.actions.contains(action) || !await repository.canWrite(view)) {
      throw NoteFailure.denied;
    }
    final latest = await repository.detail(view, note.id);
    if (latest.id != note.id ||
        latest.state != note.state ||
        latest.total != note.total ||
        !latest.actions.contains(action)) {
      throw NoteFailure.conflict;
    }
    return repository.execute(view, latest, action, key);
  }
}
