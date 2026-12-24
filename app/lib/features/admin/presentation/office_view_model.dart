import 'package:flutter/foundation.dart';

import '../../governance/domain/governance.dart';
import '../domain/office.dart';

class OfficeViewModel extends ChangeNotifier {
  OfficeViewModel(this.repo, this.module, this.path, this.validate);
  final OfficeRepository repo;
  final OfficeModule module;
  final String path;
  final Future<bool> Function() validate;
  int page = 1;
  String search = '';
  OfficeResult? result;
  InvoiceResult? invoice;
  String? error;
  bool busy = false, _disposed = false;
  bool allows(OfficeAction action, [OfficeRecord? row]) =>
      result != null && OfficeAccess(module, result!).allows(action, row);

  Future<void> _run(Future<void> Function() work) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await work();
    } on FormatException catch (e) {
      error = e.message;
    } on GovernanceFailure catch (e) {
      if (e == GovernanceFailure.unauthorized && !_disposed) await validate();
      error = switch (e) {
        GovernanceFailure.denied => 'No tienes permiso para esta operación.',
        GovernanceFailure.unauthorized =>
          'No se pudo autorizar esta solicitud.',
        GovernanceFailure.conflict => 'Ya existe un registro con esos datos.',
        GovernanceFailure.invalid => 'Revisa los datos e inténtalo de nuevo.',
        _ => 'No se pudo completar la solicitud.',
      };
    } catch (_) {
      error = 'No se pudo conectar con el servidor.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> load({String? query, int? next}) => _run(() async {
    if (query != null) search = query.trim();
    page = next ?? (query == null ? page : 1);
    result = null;
    result = await repo.load(module, path, search, page);
  });

  Future<void> save(
    OfficeAction action,
    OfficeRecord? original,
    OfficeRecord draft,
  ) => _run(() async {
    if (!allows(action, original) || draft.id != (original?.id ?? '')) {
      throw GovernanceFailure.denied;
    }
    await repo.save(module, path, action, draft);
    if (_disposed) return;
    result = null;
    page = 1;
    try {
      result = await repo.load(module, path, search, page);
    } catch (_) {
      error = 'Cambio guardado. Actualiza la lista para ver el resultado.';
    }
  });

  Future<void> consult(InvoiceQuery query, String value) => _run(() async {
    invoice = null;
    invoice = await repo.consult(path, query, query.validate(value));
  });
  void clearInvoice() {
    invoice = null;
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
