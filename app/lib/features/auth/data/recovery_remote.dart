import 'package:dio/dio.dart';

import '../domain/recovery.dart';

class RecoveryRemote implements RecoveryRepository {
  const RecoveryRemote(this.client, this.getKey);
  final Dio client;
  final Future<String?> Function() getKey;
  @override
  Future<String?> siteKey() => getKey();

  static Map checked(dynamic data) {
    if (data is! Map || data['ok'] == false || data['success'] == false) {
      throw const FormatException('No se pudo validar la solicitud.');
    }
    return data;
  }

  @override
  Future<void> request(String email, String? challenge) async {
    checked(
      (await client.post<dynamic>(
        '/api/recuperacion/seguridad/password/todos',
        data: {'correo': email, 'turnstileToken': ?challenge},
      )).data,
    );
  }

  @override
  Future<void> reset(String token, String password) async {
    Options options() =>
        Options(headers: {'fantasma': token}, followRedirects: false);
    final response = checked(
      (await client.get<dynamic>(
        '/api/recuperacion/seguridad/password/validar',
        options: options(),
      )).data,
    );
    final user =
        response['data'] ?? response['usuario'] ?? response['user'] ?? response;
    final email = user is Map ? user['correo'] ?? user['email'] : null;
    if (email is! String || email.trim().isEmpty) {
      throw const FormatException('El enlace ya no es válido.');
    }
    checked(
      (await client.post<dynamic>(
        '/api/recuperacion/seguridad/cambio/password/todos',
        options: options(),
        data: {'correo': email, 'password': password},
      )).data,
    );
  }
}
