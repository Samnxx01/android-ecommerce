enum AccountingArea {
  rules('Reglas contables', 'regla'),
  vouchers('Comprobantes contables', 'comprobante'),
  payments('Métodos de pago', 'método'),
  gateways('Pasarelas de pago', 'pasarela');

  const AccountingArea(this.title, this.singular);
  final String title, singular;
}

enum AccountingAction { create, edit, delete }

enum AccountingFailure implements Exception {
  expired,
  denied,
  invalid,
  conflict,
  unavailable,
}

class AccountingEntry {
  const AccountingEntry(
    this.id,
    this.title,
    this.details, {
    this.fields = const {},
    this.banks = const {},
    this.uses = const {},
    this.active = true,
    this.editable = true,
    this.system = false,
  });
  final String id, title;
  final Map<String, String> details;
  final Map<String, String> fields;
  final Set<String> banks, uses;
  final bool active, editable, system;

  bool matches(String query) => [
    title,
    id,
    ...details.values,
  ].any((text) => text.toLowerCase().contains(query.toLowerCase()));
}

class AccountingList {
  const AccountingList(this.items, this.total, this.actions);
  final List<AccountingEntry> items;
  final int total;
  final Set<AccountingAction> actions;
  bool allows(
    AccountingArea area,
    AccountingAction action, [
    AccountingEntry? entry,
  ]) {
    if (!actions.contains(action)) return false;
    if (action == AccountingAction.create) return entry == null;
    return area != AccountingArea.vouchers &&
        entry != null &&
        entry.id.isNotEmpty &&
        items.contains(entry) &&
        entry.editable &&
        !(entry.system && action == AccountingAction.delete);
  }
}

typedef ChoiceMap = Map<String, String>;

class AccountingOptions {
  const AccountingOptions({
    this.choices = const {},
    this.banks = const {},
    this.rates = const [],
    this.scopes = const {},
  });
  final Map<String, ChoiceMap> choices;
  final ChoiceMap banks;
  final List<
    ({String code, String name, String type, String scope, String value})
  >
  rates;
  final Map<String, String> scopes;
}

class AccountingChange {
  const AccountingChange(
    this.area,
    this.action, {
    this.entry,
    this.values = const {},
    this.banks = const {},
    this.uses = const {},
  });
  final AccountingArea area;
  final AccountingAction action;
  final AccountingEntry? entry;
  final Map<String, String> values;
  final Set<String> banks, uses;
  String value(String key) => values[key]?.trim() ?? '';
  num? number(String key) => num.tryParse(value(key).replaceAll(',', '.'));

  void validate() {
    if (action != AccountingAction.create) {
      final row = entry;
      if (row == null ||
          row.id.isEmpty ||
          row.id == '.' ||
          row.id == '..' ||
          !row.editable ||
          area == AccountingArea.vouchers ||
          (row.system && action == AccountingAction.delete)) {
        throw AccountingFailure.denied;
      }
      if (action == AccountingAction.delete) return;
    }
    void requiredFields(List<String> keys) {
      if (keys.any((k) => value(k).isEmpty)) {
        throw const FormatException('Completa los campos obligatorios.');
      }
    }

    void amount(String key, {bool positive = false}) {
      final n = number(key);
      if (n == null || !n.isFinite || n < 0 || positive && n == 0) {
        throw const FormatException('Revisa las cantidades e importes.');
      }
    }

    if (area != AccountingArea.vouchers) requiredFields(['name']);
    switch (area) {
      case AccountingArea.rules:
        requiredFields(['type', 'scope', 'base']);
        amount('rate');
        amount('fixed');
        if ((int.tryParse(value('order')) ?? -1) < 0) {
          throw const FormatException(
            'El orden debe ser un entero no negativo.',
          );
        }
      case AccountingArea.payments:
        requiredFields(['code', 'dian', 'mode']);
        final valid = switch (value('mode')) {
          'NINGUNO' => banks.isEmpty,
          'UNICO' => banks.length == 1,
          'MULTIPLE' => banks.isNotEmpty,
          _ => false,
        };
        if (!valid) {
          throw const FormatException('Revisa la selección de bancos.');
        }
      case AccountingArea.gateways:
        requiredFields(['method', 'gateway']);
        if (uses.isEmpty ||
            !const {'PRODUCTOS', 'MEMBRESIA'}.containsAll(uses)) {
          throw const FormatException('Selecciona al menos un uso.');
        }
      case AccountingArea.vouchers:
        requiredFields([
          'sku',
          'warehouse',
          'direction',
          'reason',
          'document',
          'date',
        ]);
        amount('quantity', positive: true);
        amount('cost');
        final date = DateTime.tryParse(value('date'));
        if (!{'IN', 'OUT'}.contains(value('direction')) ||
            date == null ||
            date.toIso8601String().split('T').first != value('date')) {
          throw const FormatException('Revisa la fecha y el movimiento.');
        }
    }
  }
}

abstract interface class AccountingRepository {
  Stream<void> changes(AccountingArea area);
  Future<AccountingList> list(
    String view,
    AccountingArea area, {
    required int page,
    required String search,
    required DateTime period,
  });
  Future<AccountingOptions> options(String view, AccountingArea area);
  Future<String> preview(String view, String document);
  Future<void> save(String view, AccountingChange change);
}

class SaveAccounting {
  const SaveAccounting(this.repository);
  final AccountingRepository repository;

  Future<void> call(
    String view,
    AccountingList current,
    AccountingChange change,
  ) async {
    if (!current.allows(change.area, change.action, change.entry)) {
      throw AccountingFailure.denied;
    }
    change.validate();
    await repository.save(view, change);
  }
}
