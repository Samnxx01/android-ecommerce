import '../domain/auth_exception.dart';

import 'package:dio/dio.dart';

/// Credentials are scoped to one session and explicitly protected requests.
final class BearerSession {
  String? _token;

  void start(Object? value) {
    clear();
    if (value is! String ||
        !RegExp(r'^[!-~]+$').hasMatch(value) ||
        value.toLowerCase() == 'cookie') {
      throw const AuthException('Token de sesión inválido');
    }
    _token = value;
  }

  String get credential =>
      _token ?? (throw const AuthException('Sesión no disponible'));

  Options get options {
    final token = _token;
    if (token == null) throw const AuthException('Sesión no disponible');
    return Options(
      headers: {'Authorization': 'Bearer $token'},
      followRedirects: false,
    );
  }

  void clear() => _token = null;
}
