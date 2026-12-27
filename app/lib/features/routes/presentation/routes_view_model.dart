import 'package:flutter/foundation.dart';

import '../../governance/domain/governance.dart';
import '../domain/routes.dart';

class RoutesViewModel extends ChangeNotifier {
  RoutesViewModel(this.repository, this.view, this.validate, this.reloadMenu);
  final RoutesRepository repository;
  final String view;
  final Future<bool> Function() validate;
  final Future<void> Function() reloadMenu;
  RouteCatalog? data;
  String? error, notice;
  bool busy = false, _closed = false;

  bool allowed(RouteCommand cmd, [RouteEntry? row]) =>
      !busy && !_closed && data?.allows(cmd, row) == true;
  Future<void> _run(Future<void> Function() task, {bool write = false}) async {
    if (busy || _closed) return;
    busy = true;
    notice = error = null;
    notifyListeners();
    try {
      await task();
    } catch (e) {
      if (_closed) return;
      if (write ||
          e == GovernanceFailure.unauthorized ||
          e == GovernanceFailure.denied) {
        data = null;
      }
      error = switch (e) {
        GovernanceFailure.denied => 'Sin permisos para esta operación.',
        GovernanceFailure.unauthorized => 'No se pudo validar tu sesión.',
        GovernanceFailure.invalid =>
          'Datos incompatibles con la configuración de rutas.',
        GovernanceFailure.conflict => 'La ruta cambió. Actualiza el catálogo.',
        FormatException() => e.message,
        _ when write && notice == null => 'Resultado sin confirmar. Consulta la ruta antes de repetir el cambio.',
        _ => 'No se pudo actualizar el catálogo.',
      };
      if (e == GovernanceFailure.unauthorized) await validate();
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> load() => _run(() async {
    data = null;
    data = await repository.list(view);
  });
  Future<RouteForm?> form(RouteCommand cmd, RouteEntry? row) async {
    if (!allowed(cmd, row)) return null;
    RouteForm? form;
    await _run(() async {
      form = await repository.form(view, row);
    });
    return form;
  }

  Future<void> submit(RouteChange change) async {
    if (!allowed(change.command, change.row)) return;
    await _run(() async {
      change.validate(data!);
      await repository.apply(view, change);
      if (_closed) return;
      notice = 'Cambios guardados.';
      data = null;
      await reloadMenu();
      if (!_closed) data = await repository.list(view);
    }, write: true);
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
