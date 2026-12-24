import 'package:flutter/foundation.dart';

import '../../governance/domain/governance.dart';
import '../domain/invoicing.dart';

class InvoicingViewModel extends ChangeNotifier {
  InvoicingViewModel(this.repository, this.resource, this.view, this.validate)
    : _action = InvoiceAction(repository);

  final InvoicingRepository repository;
  final SalesResource resource;
  final String view;
  final Future<bool> Function() validate;
  final InvoiceAction _action;
  final _submitted = <String>{};
  bool _disposed = false;

  SalesPageData? data;
  String? notice;
  String? error;
  int page = 1;
  String query = '';
  bool busy = false;

  bool get orders => resource == SalesResource.orders;

  bool allowed(SalesRecord row) {
    final current = data;
    return !_disposed &&
        !busy &&
        current != null &&
        !_submitted.contains(row.id) &&
        _action.allowed(resource, current, row);
  }

  Future<void> load({int? next, String? search}) async {
    if (_disposed || busy || (next != null && next < 1)) return;
    if (search != null) query = search.trim();
    page = search != null ? 1 : next ?? page;
    data = null;
    await _run(() async {
      data = await repository.list(resource, view, query, page);
      _submitted.clear();
    });
  }

  Future<void> submit(SalesRecord row) async {
    if (!allowed(row)) return;
    final current = data!;
    // Never retry a write automatically, even when the response is lost.
    _submitted.add(row.id);
    await _run(() async {
      notice = await _action(resource, view, current, row);
      if (_disposed) return;
      data = null;
      data = await repository.list(resource, view, query, page);
    }, submitting: true);
  }

  Future<void> _run(
    Future<void> Function() operation, {
    bool submitting = false,
  }) async {
    busy = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      await operation();
    } catch (failure) {
      if (_disposed) return;
      if (failure == GovernanceFailure.unauthorized ||
          failure == GovernanceFailure.denied) {
        data = null;
      }
      error = switch (failure) {
        GovernanceFailure.unauthorized => 'No se pudo verificar tu sesión.',
        GovernanceFailure.denied => 'Sin permiso para esta operación.',
        GovernanceFailure.invalid =>
          'Revisa los datos y el estado del documento.',
        GovernanceFailure.conflict =>
          'El documento cambió. Actualiza la lista.',
        _ when submitting && notice == null => 'Resultado sin confirmar. Consulta el estado antes de volver a enviar.',
        _ => 'No se pudo actualizar la lista.',
      };
      if (failure == GovernanceFailure.unauthorized) {
        try {
          await validate();
        } catch (_) {
          error = 'No se pudo comprobar la sesión. Revisa tu conexión.';
        }
      }
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
