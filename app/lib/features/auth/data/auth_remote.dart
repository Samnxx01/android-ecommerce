import 'package:app/core/network/bearer_session.dart';
import 'package:app/env.dart' as env;
import '../domain/auth.dart';
import 'package:app/core/network/web_session.dart';
import 'package:dio/dio.dart';
import 'package:app/core/domain/auth_exception.dart';
export 'package:app/core/domain/auth_exception.dart';

class AuthRemote {
  AuthRemote(this._client, this._session, {this.web});
  final WebSession? web;
  final Dio _client;
  final BearerSession _session;

  /// Null means the server explicitly disabled the captcha.
  Future<String?> turnstileSiteKey() async {
    try {
      final state = _body(
        (await _client.get<dynamic>('/api/seguridad/captcha/publico')).data,
      );
      _check(state);
      final stateData = _body(state['data']);
      if (stateData['activo'] == false) return null;
      if (stateData['activo'] != true) {
        throw const AuthException(
          'No se pudo consultar la verificación de seguridad.',
        );
      }
      final config = _body(
        (await _client.get<dynamic>('/api/seguridad/configuracion-publica'))
            .data,
      );
      _check(config);
      final configuredKey = _body(config['data'])['siteKey'];
      // Same public fallback used by the MABS website; never a server secret.
      final key = configuredKey == null || configuredKey == ''
          ? env.turnstileSiteKey
          : configuredKey;
      if (key is! String ||
          !RegExp(r'^\dx[A-Za-z0-9_-]{10,28}$').hasMatch(key)) {
        throw const AuthException(
          'La verificación de seguridad no está configurada.',
        );
      }
      return key;
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  Future<Map<String, dynamic>> login(
    String email,
    String password, {
    String? turnstileToken,
  }) async {
    await clearSession();
    try {
      final response = await _client.post<dynamic>(
        '/api/login/cliente',
        data: {
          'correo': email.trim().toLowerCase(),
          'password': password,
          'turnstileToken': ?turnstileToken,
        },
      );
      final body = _body(response.data);
      _check(body);
      _session.start(
        body['token'],
      ); // Verify that the credentials created a usable session.
      final user = await currentUser();
      web?.capture(response.headers['set-cookie'] ?? const []);
      return user;
    } on DioException catch (error) {
      await clearSession();
      throw _error(error);
    } catch (_) {
      await clearSession();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _fetchUser() async {
    final response = await _client.get<dynamic>(
      '/api/registro/sesion/actual',
      options: _session.options,
    );
    final body = _body(response.data);
    _check(body);
    final user = body['usuario'];
    if (user is! Map<String, dynamic>) {
      throw const AuthException('El servidor no devolvió una sesión válida.');
    }
    return user;
  }

  Future<Map<String, dynamic>> currentUser() async {
    try {
      return await _fetchUser();
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  // A delayed response must never clear credentials from a newer login.
  Future<SessionStatus> checkSession() async {
    try {
      await _fetchUser();
      return SessionStatus.active;
    } on DioException catch (error) {
      return error.response?.statusCode == 401
          ? SessionStatus.expired
          : SessionStatus.unavailable;
    } on AuthException {
      return SessionStatus.unavailable;
    }
  }

  /// GET /api/login/login/listar checks the JWT without loading the profile.
  Future<void> verifyLogin() async {
    try {
      final response = await _client.get<dynamic>(
        '/api/login/login/listar',
        options: _session.options,
      );
      final body = _body(response.data);
      _check(body);
      if (body['msg'] is! String) {
        throw const AuthException('Respuesta de sesión inválida.');
      }
    } on DioException catch (error) {
      throw _error(error);
    }
  }

  Future<void> logout() async {
    try {
      final response = await _client.post<dynamic>(
        '/api/registro/logout',
        options: _session.options,
      );
      _check(_body(response.data));
    } on DioException catch (error) {
      throw _error(error);
    } finally {
      await clearSession();
    }
  }

  Future<void> clearSession() async {
    _session.clear();
    await web?.clear();
  }

  Map<String, dynamic> _body(dynamic data) {
    if (data is! Map<String, dynamic>) {
      throw const AuthException('Respuesta inesperada del servidor.');
    }
    return data;
  }

  void _check(Map<String, dynamic> body) {
    if (body['ok'] == false || body['success'] == false) {
      throw AuthException(_message(body));
    }
  }

  String _message(Map<String, dynamic> body) {
    final message = body['msg'] ?? body['message'];
    return message is String && message.isNotEmpty
        ? message
        : 'No se pudo completar la solicitud.';
  }

  AuthException _error(DioException error) {
    if (error.response?.statusCode == 401) _session.clear();
    if (error.response?.data case final Map<String, dynamic> body) {
      return AuthException(_message(body));
    }
    return AuthException(switch (error.response?.statusCode) {
      401 => 'Correo o contraseña incorrectos, o sesión vencida.',
      403 => 'Tu cuenta no tiene acceso a esta operación.',
      429 => 'Demasiados intentos. Intenta de nuevo más tarde.',
      _ => 'No se pudo conectar con el servidor. Intenta nuevamente.',
    });
  }
}
