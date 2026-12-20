import 'package:flutter/foundation.dart';
import 'package:app/core/domain/auth_exception.dart';

import '../domain/auth.dart';

class AuthViewModel extends ChangeNotifier {
  AuthViewModel(this.repository);
  final AuthRepository repository;
  SessionUser? _user;
  SessionUser? get user => _user;
  bool _busy = false;
  bool get busy => _busy;
  String? _error;
  String? get error => _error;
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> login(String email, String password, Challenge verify) async {
    if (_busy) return;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      _user = await SignIn(repository)(email, password, verify);
    } on AuthException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo iniciar sesión.';
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<SessionStatus> checkSession() async {
    final current = _user;
    if (_busy || current == null) return SessionStatus.unavailable;
    final status = await repository.checkSession();
    if (_disposed || !identical(current, _user)) {
      return SessionStatus.unavailable;
    }
    if (status == SessionStatus.expired) await _close(localOnly: true);
    return status;
  }

  Future<void> acceptWebLogout() => _close(localOnly: true);

  Future<void> logout() => _close(localOnly: false);

  Future<void> _close({required bool localOnly}) async {
    if (_busy) return;
    _busy = true;
    _user = null;
    _error = null;
    notifyListeners();
    try {
      if (localOnly) {
        await repository.clearSession();
      } else {
        await repository.logout();
      }
    } catch (_) {
      _error = 'Sesión local cerrada. No se pudo confirmar el cierre en el servidor.';
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }
}
