import 'package:flutter/foundation.dart';

import '../domain/recovery.dart';

class RecoveryViewModel extends ChangeNotifier {
  RecoveryViewModel(this.repository);
  final RecoveryRepository repository;
  bool busy = false, _disposed = false, done = false;
  String? message;
  Future<void> submit({
    required String email,
    required String link,
    required String password,
    required Future<String?> Function(String) verify,
  }) async {
    if (busy || done) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      if (link.isNotEmpty) {
        await repository.reset(RecoveryLink.token(link), password);
        done = true;
        message = 'Contraseña actualizada. Ya puedes iniciar sesión.';
      } else {
        final key = await repository.siteKey();
        if (_disposed) return;
        final token = key == null ? null : await verify(key);
        if (_disposed || (key != null && (token == null || token.isEmpty))) {
          return;
        }
        await repository.request(email.trim(), token);
        message = 'Si el correo está registrado, recibirás un enlace para cambiar tu contraseña.';
      }
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = link.isEmpty
          ? 'No se pudo solicitar el enlace. Inténtalo de nuevo.'
          : 'Revisa el enlace y la contraseña e inténtalo de nuevo.';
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
