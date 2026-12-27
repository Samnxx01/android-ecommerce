import 'package:flutter/foundation.dart';

import '../domain/inventory.dart';

class InventoryViewModel extends ChangeNotifier {
  InventoryViewModel(this.repo, this.scope, this.validate);
  final InventoryRepository repo;
  final InventoryScope scope;
  final Future<bool> Function() validate;
  bool busy = false, _disposed = false;
  InventoryData? data;
  String search = '';
  int page = 1;
  String? error, notice;
  InventoryArea get area => scope.area;

  bool allows(InventoryAction action, [InventoryRow? row]) =>
      !busy &&
      !_disposed &&
      data != null &&
      ManageInventory.allowed(area, data!, action, row);

  Future<void> _run(
    Future<void> Function() task, {
    bool writing = false,
  }) async {
    if (busy || _disposed) return;
    busy = true;
    error = notice = null;
    notifyListeners();
    try {
      await task();
    } catch (e) {
      if (_disposed) return;
      if (writing ||
          e == InventoryFailure.expired ||
          e == InventoryFailure.denied) {
        data = null;
      }
      error = switch (e) {
        InventoryFailure.expired => 'No se pudo validar tu sesión.',
        InventoryFailure.denied => 'No tienes permiso para esta operación.',
        InventoryFailure.invalid =>
          'El servidor no pudo procesar estos datos. Revisa los campos.',
        InventoryFailure.conflict =>
          'El registro cambió o ya existe. Actualiza los datos.',
        InventoryFailure.partial => 'Algunos permisos no se actualizaron. Consulta el estado de los formularios.',
        FormatException() => e.message,
        _ when writing && notice == null => 'Resultado sin confirmar. Actualiza los datos antes de volver a intentarlo.',
        _ => 'No se pudo cargar la información. Vuelve a intentarlo.',
      };
      if (e == InventoryFailure.expired) await validate();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> load({String? filter, int? next}) => _run(() async {
    if (filter != null) {
      search = filter.trim();
      page = 1;
    }
    if (next != null && next >= 1) page = next;
    data = null;
    data = await repo.load(scope, search, page);
  });
  Future<Choices?> prepare(InventoryAction action, InventoryRow? row) async {
    if (!allows(action, row)) return null;
    Choices? result;
    await _run(() async {
      result = {...data!.options, ...await repo.choices(scope, action)};
    });
    return result;
  }

  Future<void> submit(InventoryChange change, Choices options) async {
    if (!allows(change.action, change.row)) return;
    await _run(() async {
      await ManageInventory(repo)(scope, data!, change, options);
      if (_disposed) return;
      notice = switch (change.action) {
        InventoryAction.issue =>
          'Solicitud de emisión procesada. Revisa el estado DIAN del pedido.',
        InventoryAction.resend => 'Factura reenviada al correo del pedido.',
        _ => 'Operación registrada.',
      };
      data = null;
      data = await repo.load(scope, search, page);
    }, writing: true);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
