import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../governance/domain/governance.dart';
import '../domain/oversight.dart';

class OversightViewModel extends ChangeNotifier {
  OversightViewModel(this.repository, this.view, this.audit, this.validate);
  final OversightRepository repository;
  final String view;
  final bool audit;
  final Future<bool> Function() validate;
  StreamSubscription<void>? _subscription;
  Timer? _timer;
  bool busy = false, _closed = false, _pending = false;
  String? error;
  SecurityStatus? security;
  AuditCatalog? catalog;
  AuditResult? results;
  AuditView? selected;
  AuditForm? form;
  AuditAction action = AuditAction.all;
  String entity = '';

  void start() {
    _subscription = repository.changes(audit).listen((_) {
      if (_closed || (audit && results == null && !busy)) return;
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 450), () {
        if (busy) {
          _pending = true;
        } else {
          refresh();
        }
      });
    });
    load();
  }

  void select(AuditView value) {
    if (busy) return;
    selected = value;
    form = value.forms.firstOrNull;
    notifyListeners();
  }

  void selectForm(AuditForm value) {
    if (busy) return;
    form = value;
    notifyListeners();
  }

  void filter({AuditAction? byAction, String? byEntity}) {
    if (busy) return;
    action = byAction ?? action;
    entity = byEntity ?? entity;
    results = null;
    error = null;
    notifyListeners();
  }

  Future<void> load() => _run(() async {
    if (audit) {
      catalog = await repository.catalog(view);
      selected = null;
      form = null;
      entity = '';
      results = null;
    } else {
      security = await repository.security(view);
    }
  });

  Future<void> search([int page = 1]) => _run(() async {
    results = await repository.history(view, action, entity, page);
  });

  Future<void> refresh() => results == null ? load() : search(results!.page);

  Future<bool> save(SecurityStatus original, SecurityChange change) async {
    if (_closed || busy || audit || !original.canEdit) return false;
    if (!identical(security, original)) {
      error = 'La configuración cambió. Revisa los valores y vuelve a editar.';
      notifyListeners();
      return false;
    }
    var saved = false;
    await _run(() async {
      security = await repository.updateSecurity(view, original, change);
      saved = true;
    }, writing: true);
    return saved;
  }

  Future<void> _run(
    Future<void> Function() task, {
    bool writing = false,
  }) async {
    if (busy || _closed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await task();
    } catch (e) {
      if (_closed) return;
      _pending = false;
      if (writing ||
          e == GovernanceFailure.unauthorized ||
          e == GovernanceFailure.denied) {
        catalog = null;
        results = null;
        selected = null;
        form = null;
        security = null;
        entity = '';
      }
      error = switch (e) {
        GovernanceFailure.unauthorized => 'No se pudo validar tu sesión.',
        GovernanceFailure.denied =>
          'Tu cuenta no tiene permisos para esta consulta.',
        GovernanceFailure.conflict =>
          'La configuración cambió. Actualiza los datos antes de editar.',
        _ when writing => 'No se pudo confirmar el cambio. Vuelve a consultar la configuración.',
        GovernanceFailure.invalid || TypeError() =>
          'La respuesta del servidor no tiene el formato esperado.',
        _ => 'No se pudo actualizar la información.',
      };
      if (e == GovernanceFailure.unauthorized) await validate();
    } finally {
      busy = false;
      if (!_closed) {
        notifyListeners();
        if (_pending) {
          _pending = false;
          unawaited(refresh());
        }
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}
