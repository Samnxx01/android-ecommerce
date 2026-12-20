import 'package:app/features/auth/data/auth_remote.dart';
import 'package:app/features/auth/data/auth_repository_impl.dart';
import 'package:app/features/auth/domain/auth.dart';
import 'package:app/features/auth/presentation/auth_view_model.dart';
import 'package:app/core/network/bearer_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio client;
  late AuthRemote auth;
  late List<RequestOptions> requests;
  late Map<String, dynamic> replies;

  setUp(() {
    requests = [];
    replies = {};
    client = Dio(BaseOptions(baseUrl: 'https://example.com'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response<dynamic>(
              requestOptions: request,
              statusCode: 200,
              data: replies[request.path],
            ),
          );
        },
      ),
    );
    auth = AuthRemote(client, BearerSession());
  });

  tearDown(() => client.close(force: true));

  test('reads the public key only when captcha is enabled', () async {
    replies['/api/seguridad/captcha/publico'] = {
      'ok': true,
      'data': {'activo': true},
    };
    replies['/api/seguridad/configuracion-publica'] = {
      'ok': true,
      'data': {'siteKey': '0x4AAAAAAF_ggjYR44JJOj2D'},
    };
    expect(await auth.turnstileSiteKey(), '0x4AAAAAAF_ggjYR44JJOj2D');
    expect(requests.length, 2);
  });

  test('respects an explicitly disabled captcha', () async {
    replies['/api/seguridad/captcha/publico'] = {
      'ok': true,
      'data': {'activo': false},
    };
    expect(await auth.turnstileSiteKey(), isNull);
    expect(requests.length, 1);
  });

  test('missing captcha state does not disable verification', () async {
    replies['/api/seguridad/captcha/publico'] = {'ok': true, 'data': {}};
    await expectLater(auth.turnstileSiteKey(), throwsA(isA<AuthException>()));
  });

  test(
    'uses the website public key when the API returns an empty key',
    () async {
      replies['/api/seguridad/captcha/publico'] = {
        'ok': true,
        'data': {'activo': true},
      };
      replies['/api/seguridad/configuracion-publica'] = {
        'ok': true,
        'data': {'siteKey': ''},
      };
      expect(await auth.turnstileSiteKey(), '0x4AAAAAAF_ggjYR44JJOj2D');
    },
  );

  test('rejects a malformed public key', () async {
    replies['/api/seguridad/captcha/publico'] = {
      'ok': true,
      'data': {'activo': true},
    };
    replies['/api/seguridad/configuracion-publica'] = {
      'ok': true,
      'data': {'siteKey': 'invalid'},
    };
    await expectLater(auth.turnstileSiteKey(), throwsA(isA<AuthException>()));
  });

  test('sends a fresh Turnstile token for each login attempt', () async {
    replies['/api/login/cliente'] = {'ok': true, 'token': 'session-token'};
    replies['/api/registro/sesion/actual'] = {
      'ok': true,
      'usuario': {'correo': 'cliente@example.com'},
    };
    await auth.login(
      ' Cliente@Example.com ',
      'password',
      turnstileToken: 'challenge-one',
    );
    await auth.login(
      'cliente@example.com',
      'password',
      turnstileToken: 'challenge-two',
    );
    final logins = requests
        .where((r) => r.path == '/api/login/cliente')
        .toList();
    expect(logins[0].data['correo'], 'cliente@example.com');
    expect(logins[0].data['turnstileToken'], 'challenge-one');
    expect(logins[1].data['turnstileToken'], 'challenge-two');
    expect(logins[1].headers.containsKey('metasploit'), isFalse);
  });

  test('keeps the backend Turnstile expiration message', () async {
    replies['/api/login/cliente'] = {
      'ok': false,
      'code': 'TURNSTILE_INVALID',
      'msg': 'La verificación expiró o ya fue utilizada. Complétala de nuevo.',
    };
    await expectLater(
      auth.login('cliente@example.com', 'password', turnstileToken: 'expired'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.message,
          'message',
          contains('expiró'),
        ),
      ),
    );
  });
  test('Bearer only on protected endpoints and cleared after logout', () async {
    replies['/api/login/cliente'] = {'token': 'abc'};
    replies['/api/registro/sesion/actual'] = {
      'usuario': {'id': '1'},
    };
    replies['/api/login/login/listar'] = {'msg': 'ok'};
    replies['/api/registro/logout'] = {'ok': true};
    await auth.login('a@example.com', 'test');
    await auth.verifyLogin();
    await auth.logout();
    expect(requests.first.headers['Authorization'], isNull);
    expect(requests.length, 4);
    for (final request in requests.skip(1)) {
      expect(request.headers['Authorization'], 'Bearer abc');
      expect(request.headers['metasploit'], isNull);
      expect(request.followRedirects, isFalse);
    }
    await expectLater(auth.currentUser(), throwsA(isA<AuthException>()));
    expect(requests.length, 4);
  });

  test('a web session warning only expires an unauthorized native user', () async {
    final vm = AuthViewModel(AuthRepositoryImpl(auth));
    addTearDown(vm.dispose);
    replies['/api/seguridad/captcha/publico'] = {
      'data': {'activo': false},
    };
    replies['/api/login/cliente'] = {'token': 'native-token'};
    const path = '/api/registro/sesion/actual';
    replies[path] = {
      'usuario': {'correo': 'client@example.com'},
    };
    await vm.login('client@example.com', 'password', (_) async => null);
    final user = vm.user;
    expect(user, isNotNull);
    expect(await vm.checkSession(), SessionStatus.active);
    replies[path] = {};
    expect(await vm.checkSession(), SessionStatus.unavailable);
    expect(vm.user, same(user));

    var status = 403;
    client.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, path);
          expect(request.headers['Authorization'], 'Bearer native-token');
          handler.reject(
            DioException.badResponse(
              statusCode: status,
              requestOptions: request,
              response: Response<dynamic>(
                requestOptions: request,
                statusCode: status,
              ),
            ),
          );
        },
      ),
    );
    for (final code in [403, 500]) {
      status = code;
      expect(await vm.checkSession(), SessionStatus.unavailable);
      expect(vm.user, same(user));
    }
    status = 401;
    expect(await vm.checkSession(), SessionStatus.expired);
    expect(vm.user, isNull);
    await expectLater(auth.currentUser(), throwsA(isA<AuthException>()));
  });

  test('missing or malformed token blocks session lookup', () async {
    for (final value in [null, '', 'cookie', 'bad\r\nheader']) {
      replies['/api/login/cliente'] = {'token': value};
      await expectLater(
        auth.login('a@example.com', 'test'),
        throwsA(isA<AuthException>()),
      );
    }
    expect(requests.every((r) => r.path == '/api/login/cliente'), isTrue);
  });
}
