import 'package:app/core/network/app_metrics.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:newrelic_mobile/newrelic_mobile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('newrelic_mobile');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Dio client;
  late List<MethodCall> calls;
  late int? code;
  late bool sdkFails;
  setUp(() async {
    calls = [];
    code = 200;
    sdkFails = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (sdkFails) throw PlatformException(code: 'offline');
      return call.method == 'recordCustomEvent' ? true : null;
    });
    final original = FlutterError.onError;
    addTearDown(() {
      FlutterError.onError = original;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final oldConfig = NewrelicMobile.instance.config;
    addTearDown(() => NewrelicMobile.instance.config = oldConfig);
    final metrics = AppMetrics(
      startAgent: (config) async {
        NewrelicMobile.instance.config = config;
      },
    );
    await metrics.start(
      AppMetrics.configFor(TargetPlatform.android, android: 'test'),
    );
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    metrics.attach(client);
    metrics.attach(client);
    // Run the next response/error interceptors just like the real adapter.
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final response = Response(
            requestOptions: request,
            statusCode: code,
            data: {'secret': 'private-body'},
          );
          if (code == 200) {
            handler.resolve(response, true);
          } else {
            handler.reject(
              DioException(
                requestOptions: request,
                type: code == null
                    ? DioExceptionType.connectionTimeout
                    : DioExceptionType.badResponse,
                response: code == null ? null : response,
              ),
              true,
            );
          }
        },
      ),
    );
  });
  tearDown(() => client.close(force: true));

  test(
    'HTTP 403 is a single HTTP transaction and retains the Dio error',
    () async {
      code = 403;
      await expectLater(
        client.post<dynamic>(
          '/api/carrito/private-cart/items?email=private-query',
          options: Options(headers: {'Authorization': 'Bearer private-token'}),
          data: {'productoId': 'private-product'},
        ),
        throwsA(isA<DioException>()),
      );
      final http = calls
          .where((c) => c.method == 'noticeHttpTransaction')
          .single;
      expect(
        http.arguments['url'],
        'https://example.org/api/carrito/:cartId/items',
      );
      expect(http.arguments['statusCode'], 403);
      expect(calls.any((c) => c.method == 'noticeNetworkFailure'), isFalse);
      final custom = calls.where((c) => c.method == 'recordCustomEvent').single;
      final attrs = custom.arguments['eventAttributes'] as Map;
      expect(attrs['endpoint'], 'POST /api/carrito/:cartId/items');
      expect(attrs['statusCode'], 403);
      expect(
        calls.map((c) => c.arguments).toString(),
        isNot(contains('private-')),
      );
    },
  );

  test('successful requests include method and path', () async {
    await client.get<dynamic>('/api/productos/catalogo');
    expect(
      calls.where((c) => c.method == 'noticeHttpTransaction'),
      hasLength(1),
    );
    final custom = calls.singleWhere((c) => c.method == 'recordCustomEvent');
    expect(
      custom.arguments['eventAttributes']['endpoint'],
      'GET /api/productos/catalogo',
    );
  });

  test('timeouts without an HTTP response are network failures', () async {
    code = null;
    await expectLater(
      client.get<dynamic>('/api/carrito'),
      throwsA(isA<DioException>()),
    );
    expect(
      calls.where((c) => c.method == 'noticeNetworkFailure'),
      hasLength(1),
    );
    expect(calls.where((c) => c.method == 'noticeHttpTransaction'), isEmpty);
  });

  test('SDK failure cannot change the response', () async {
    sdkFails = true;
    expect((await client.get<dynamic>('/api/carrito')).statusCode, 200);
  });
}
