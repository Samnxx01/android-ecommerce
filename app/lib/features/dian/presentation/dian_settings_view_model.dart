import 'package:flutter/foundation.dart';

import '../domain/dian_settings.dart';

class DianSettingsViewModel extends ChangeNotifier {
  DianSettingsViewModel(this.repository, this.view, this.validate);
  final DianSettingsRepository repository;
  final String view;
  final Future<bool> Function() validate;
  DianSettings? current;
  bool busy = false, writable = false, _closed = false;
  String? error, notice;
  List<DianVersion>? history;
  List<String>? warnings;
  DianCheck? checked;

  Future<void> _run(
    Future<void> Function() work, {
    bool writing = false,
  }) async {
    if (busy || _closed) return;
    error = notice = null;
    busy = true;
    notifyListeners();
    try {
      await work();
    } catch (e) {
      if (_closed) return;
      error = switch (e) {
        DianFailure.denied => 'Sin permiso para esta operación.',
        DianFailure.conflict =>
          'La configuración cambió. Recarga antes de editar de nuevo.',
        DianFailure.invalid =>
          'La API rechazó los datos. Revisa el emisor y los rangos.',
        DianFailure.expired => 'No se pudo validar la sesión.',
        FormatException() => e.message,
        _ when writing => 'Guardado sin confirmar. Recarga antes de repetirlo.',
        _ => 'No se pudo realizar la consulta. Intenta de nuevo.',
      };
      if (e == DianFailure.expired || e == DianFailure.denied) {
        current = null;
        history = null;
        warnings = null;
        checked = null;
      }
      if (writing || current == null) writable = false;
      if (e == DianFailure.expired) await validate();
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> load() => _run(() async {
    writable = false;
    history = null;
    warnings = null;
    checked = null;
    current = await repository.load(view);
    writable = await repository.canWrite(view);
  });

  Future<void> save(DianSettings draft) async {
    if (!writable || current == null || draft.version != current!.version) {
      return;
    }
    await _run(() async {
      current = await SaveDianSettings(repository)(view, draft);
      history = null;
      warnings = null;
      checked = null;
      notice = 'Configuración guardada · versión ${current!.version}';
    }, writing: true);
  }

  Future<void> versions() => _run(() async {
    history = await repository.versions(view);
  });
  Future<void> alerts() => _run(() async {
    warnings = await repository.alerts(view);
  });
  Future<void> check(String type, int number) async {
    if (!writable || current == null) return;
    await _run(() async {
      checked = null;
      if (!await repository.canWrite(view)) throw DianFailure.denied;
      checked = await repository.check(view, type, number);
    });
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
