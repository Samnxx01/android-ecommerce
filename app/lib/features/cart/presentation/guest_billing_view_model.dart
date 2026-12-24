import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/guest_billing.dart';

enum DocumentStatus {
  incomplete,
  checking,
  failed,
  newCustomer,
  challenge,
  sent,
  verified,
}

/// Lives only for this checkout. A trip to the email app keeps the draft,
/// while leaving checkout discards it. The verification code stays in the UI.
class GuestBillingViewModel extends ChangeNotifier {
  GuestBillingViewModel(this.repository)
    : administrative = false,
      initial = null;
  GuestBillingViewModel.forThirdParty(this.repository, {this.initial})
    : administrative = true;
  final bool administrative;
  final GuestBilling? initial;
  final GuestBillingRepository repository;
  BillingCatalog? catalog;
  BillingIdentity? _account;
  bool loading = false, alternate = false, locked = false, sending = false;
  String? error;
  String maskedEmail = '', customerId = '';
  String number = '',
      name = '',
      email = '',
      phone = '',
      checkDigit = '',
      address = '';
  BillingDocument? document;
  BillingDepartment? department;
  Location? city;
  DocumentStatus status = DocumentStatus.incomplete;
  Timer? _debounce;
  int _revision = 0;
  int formVersion = 0;
  bool _disposed = false;

  bool get company => document?.company ?? false;
  bool get allowAlternate => _account != null;
  bool get own => allowAlternate && !alternate;
  bool get ready =>
      status == DocumentStatus.verified || status == DocumentStatus.newCustomer;
  List<BillingDocument> get types =>
      catalog!.documents.where((d) => d.company == company).toList();

  Future<void> load() async {
    if (loading || catalog != null) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final (options, profile) = await (
        repository.catalog(),
        administrative
            ? Future<BillingIdentity?>.value()
            : repository.account(),
      ).wait;
      if (_disposed) return;
      catalog = options;
      _account = profile;
      _reset();
      if (initial case final data?) {
        document = options.documents.firstWhere(
          (d) => d.code == data.documentType,
        );
        number = data.number.toUpperCase();
        _apply((data: data, locked: false));
        status = DocumentStatus.newCustomer;
      }
    } catch (_) {
      catalog = null;
      error = 'No pudimos cargar los datos de facturación. Inténtalo de nuevo.';
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void _invalidate() {
    _revision++;
    _debounce?.cancel();
    error = null;
    sending = locked = false;
    maskedEmail = customerId = '';
    status = DocumentStatus.incomplete;
  }

  void _clearDetails() {
    name = email = phone = checkDigit = address = '';
    department = null;
    city = null;
    formVersion++;
  }

  void _reset({BillingDocument? type}) {
    _invalidate();
    _clearDetails();
    number = '';
    final docs = catalog!.documents;
    document = type ?? docs.where((d) => !d.company).firstOrNull ?? docs.first;
    if (own) _apply(_account!);
  }

  void switchRecipient(bool other) {
    if (!allowAlternate || alternate == other) return;
    alternate = other;
    _reset();
    notifyListeners();
  }

  void selectDocument(BillingDocument next) {
    if (locked || next == document) return;
    _reset(type: next);
    notifyListeners();
  }

  void selectDepartment(BillingDepartment next) {
    if (next == department) return;
    department = next;
    city = null;
    notifyListeners();
  }

  void changeNumber(String value) {
    if (locked) return;
    if (!administrative && status == DocumentStatus.verified) _clearDetails();
    _invalidate();
    number = value.trim().toUpperCase();
    if (document!.validate(number) == null) {
      if (administrative) {
        status = DocumentStatus.newCustomer;
        notifyListeners();
        return;
      }
      status = DocumentStatus.checking;
      _debounce = Timer(const Duration(milliseconds: 450), lookup);
    }
    notifyListeners();
  }

  Future<void> lookup() async {
    final revision = _revision;
    status = DocumentStatus.checking;
    error = null;
    notifyListeners();
    try {
      final response = await repository.lookup(number);
      if (_disposed || revision != _revision) return;
      maskedEmail = response.maskedEmail;
      status = response.required
          ? DocumentStatus.challenge
          : DocumentStatus.newCustomer;
    } catch (_) {
      if (_disposed || revision != _revision) return;
      status = DocumentStatus.failed;
      error = 'No pudimos consultar el documento.';
    }
    notifyListeners();
  }

  Future<void> challenge({String? code}) async {
    if (sending ||
        (status != DocumentStatus.challenge && status != DocumentStatus.sent)) {
      return;
    }
    final revision = _revision;
    sending = true;
    error = null;
    notifyListeners();
    try {
      if (code == null) {
        final recipient = await repository.sendCode(number);
        if (_disposed || revision != _revision) return;
        if (recipient.isNotEmpty) maskedEmail = recipient;
        status = DocumentStatus.sent;
      } else {
        final identity = await repository.verify(number, code);
        if (_disposed || revision != _revision) return;
        _apply(identity);
      }
    } catch (_) {
      if (_disposed || revision != _revision) return;
      error = code == null
          ? 'No pudimos enviar el código.'
          : 'No pudimos verificar el código. Revísalo o solicita otro.';
    } finally {
      if (!_disposed && revision == _revision) {
        sending = false;
        notifyListeners();
      }
    }
  }

  static String _normalized(String name) {
    var text = name.trim().toUpperCase();
    const accented = 'ÁÉÍÓÚÜ';
    for (var i = 0; i < accented.length; i++) {
      text = text.replaceAll(accented[i], 'AEIOUU'[i]);
    }
    return text;
  }

  void _apply(BillingIdentity identity) {
    final data = identity.data;
    final type = catalog!.documents
        .where((d) => d.code == data.documentType)
        .firstOrNull;
    if (type == null ||
        (!own && type != document) ||
        type.validate(data.number) != null ||
        (!own && data.number.toUpperCase() != number)) {
      throw const FormatException('Documento incompatible');
    }
    document = type;
    number = data.number;
    locked = own || identity.locked;
    customerId = data.customerId;
    name = data.name;
    email = data.email;
    phone = data.phone;
    checkDigit = data.checkDigit;
    address = data.address;
    final options = catalog!.departments;
    department =
        options.where((d) => d.location.id == data.department.id).firstOrNull ??
        options
            .where(
              (d) =>
                  _normalized(d.location.name) ==
                  _normalized(data.department.name),
            )
            .firstOrNull ??
        options
            .where((d) => d.cities.any((c) => c.id == data.city.id))
            .firstOrNull;
    final cities = department?.cities ?? const <Location>[];
    city =
        cities.where((c) => c.id == data.city.id).firstOrNull ??
        cities
            .where((c) => _normalized(c.name) == _normalized(data.city.name))
            .firstOrNull;
    status = DocumentStatus.verified;
    formVersion++;
  }

  GuestBilling? confirm() {
    if (!ready || department == null || city == null) return null;
    return GuestBilling(
      documentType: document!.code,
      number: number,
      name: name.trim(),
      email: email.trim(),
      phone: phone.trim(),
      address: address.trim(),
      department: department!.location,
      city: city!,
      company: company,
      checkDigit: company ? checkDigit.trim() : '',
      customerId: customerId,
      alternate: alternate,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
