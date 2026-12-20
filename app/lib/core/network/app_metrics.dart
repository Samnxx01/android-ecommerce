import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:newrelic_mobile/network_failure.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:newrelic_mobile/config.dart';
import 'package:newrelic_mobile/newrelic_mobile.dart';
import 'package:newrelic_mobile/newrelic_navigation_observer.dart';

import '../../env.dart' as env;
import 'metric_path.dart';

class _DefaultHttpOverrides extends HttpOverrides {}

/// API events use normalized paths, never raw request data.
class AppMetrics extends Interceptor {
  AppMetrics({Future<void> Function(Config)? startAgent})
    : _startAgent = startAgent ?? NewrelicMobile.instance.startAgent;

  final Future<void> Function(Config) _startAgent;
  Config? _active;
  late final _navigationObserver = NewRelicNavigationObserver();

  NavigatorObserver? get navigationObserver =>
      _active == null ? null : _navigationObserver;

  // Capture the application's transport before startAgent installs its global
  // HttpOverrides. Only this Dio instance reports HTTP transactions manually.
  final _transport = HttpOverrides.current ?? _DefaultHttpOverrides();

  void attach(Dio client) {
    if (client.interceptors.contains(this)) return;
    if (_active != null && !kIsWeb) {
      final adapter = client.httpClientAdapter;
      if (adapter is IOHttpClientAdapter) {
        adapter.createHttpClient = () =>
            _transport.createHttpClient(null)
              ..idleTimeout = const Duration(seconds: 3);
      }
    }
    client.interceptors.add(this);
  }

  static const _trace = 'mabs.request.trace';
  static const _timer = 'mabs.request.timer';

  @visibleForTesting
  static String tokenFor(
    TargetPlatform platform, {
    required String android,
    required String ios,
  }) => switch (platform) {
    TargetPlatform.android => android.trim(),
    TargetPlatform.iOS => ios.trim(),
    _ => '',
  };

  static Config? get mobileConfig =>
      kIsWeb ? null : configFor(defaultTargetPlatform);

  /// A missing mobile token must not prevent the storefront from opening.
  static Config? configFor(
    TargetPlatform platform, {
    String android = env.newRelicAndroidToken,
    String ios = env.newRelicIosToken,
  }) {
    final token = tokenFor(platform, android: android, ios: ios);
    if (token.isEmpty) return null;
    return Config(
      accessToken: token,
      analyticsEventEnabled: true,
      networkErrorRequestEnabled: true,
      networkRequestEnabled: true,
      crashReportingEnabled: true,
      interactionTracingEnabled: true,
      httpResponseBodyCaptureEnabled: true,
      loggingEnabled: true,
      webViewInstrumentation: true,
      printStatementAsEventsEnabled: true,
      httpInstrumentationEnabled: true,
    );
  }

  Future<void> start(Config? config) async {
    if (config == null || _active != null) return;
    try {
      await _startAgent(config).timeout(const Duration(seconds: 8));
      _active = config;
      FlutterError.onError = NewrelicMobile.onError;
    } catch (_) {
      if (kDebugMode) debugPrint('No se pudo iniciar New Relic.');
    }
  }

  void reportError(Object error, StackTrace stack) {
    if (_active != null) {
      NewrelicMobile.instance.recordError(error, stack);
    }
    FlutterError.presentError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  }

  // startAgent does not install the print hook provided by the SDK's start().
  void onPrint(Zone self, ZoneDelegate parent, Zone zone, String line) {
    if (_active?.printStatementAsEventsEnabled == true) {
      NewrelicMobile.instance.logInfo(line);
    }
    parent.print(zone, line);
  }

  /// Measure once, through the frame that paints data or the error state.
  void observeScreen(String name, Listenable model, bool Function() ready) {
    final watch = Stopwatch()..start();
    void check() {
      if (!ready()) return;
      model.removeListener(check);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_record('MabsScreen', name, watch.elapsedMilliseconds));
      });
    }

    model.addListener(check);
  }

  void firstFrame(Stopwatch watch) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_record('MabsScreen', 'firstFrame', watch.elapsedMilliseconds));
    });
  }

  Future<void> _record(
    String type,
    String name,
    int ms, {
    int? status,
    Map<String, Object> details = const {},
  }) async {
    if (kDebugMode) {
      debugPrint(
        'MABS $name ${ms}ms ${status ?? ""} ${details['endpoint'] ?? ""} ${details['reason'] ?? ""}',
      );
    }
    if (_active == null) return;
    try {
      final recorded = await NewrelicMobile.instance.recordCustomEvent(
        type,
        eventName: name,
        eventAttributes: {'durationMs': ms, 'statusCode': ?status, ...details},
      );
      if (!recorded && kDebugMode) debugPrint('New Relic rechazó $type.');
    } catch (_) {
      if (kDebugMode) debugPrint('No se pudo registrar $type en New Relic.');
    }
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_active?.distributedTracingEnabled == true) {
      try {
        final trace = await NewrelicMobile.instance
            .noticeDistributedTrace({})
            .timeout(const Duration(milliseconds: 250));
        options.extra[_trace] = trace;
        for (final key in const ['traceparent', 'tracestate', 'newrelic']) {
          final value = trace[key];
          if (value is String && value.isNotEmpty) {
            options.headers.putIfAbsent(key, () => value);
          }
        }
      } catch (_) {
        // Trace metadata is optional. Always let the underlying request run.
      }
    }
    options.extra[_timer] = Stopwatch()..start();
    handler.next(options);
  }

  Future<void> _network({
    required String url,
    required String method,
    required int duration,
    required RequestOptions request,
    Response<dynamic>? response,
    DioExceptionType? failure,
  }) async {
    if (_active == null) return;
    final end = DateTime.now().millisecondsSinceEpoch;
    final start = end - duration;
    final status = response?.statusCode;
    try {
      if (status != null) {
        final sent =
            int.tryParse('${request.headers[Headers.contentLengthHeader]}') ??
            0;
        final received =
            int.tryParse(
              response!.headers[Headers.contentLengthHeader]?.firstOrNull ?? '',
            ) ??
            0;
        await NewrelicMobile.instance.noticeHttpTransaction(
          url,
          method,
          status,
          start,
          end,
          sent,
          received,
          request.extra.remove(_trace) as Map<String, dynamic>?,
        );
      } else if (failure != null && failure != DioExceptionType.cancel) {
        final cause = switch (failure) {
          DioExceptionType.connectionTimeout ||
          DioExceptionType.sendTimeout ||
          DioExceptionType.receiveTimeout => NetworkFailure.timedOut,
          DioExceptionType.badCertificate =>
            NetworkFailure.secureConnectionFailed,
          DioExceptionType.connectionError =>
            NetworkFailure.cannotConnectToHost,
          _ => NetworkFailure.unknown,
        };
        await NewrelicMobile.instance.noticeNetworkFailure(
          url,
          method,
          start,
          end,
          cause,
        );
      }
    } catch (_) {
      if (kDebugMode) {
        debugPrint('No se pudo registrar la solicitud HTTP en New Relic.');
      }
    }
  }

  void _finish(
    RequestOptions request,
    Response<dynamic>? response, [
    DioExceptionType? failure,
  ]) {
    final clock = request.extra.remove(_timer);
    if (clock is! Stopwatch) return;
    final duration = clock.elapsedMilliseconds;
    final uri = request.uri;
    final path = metricPath(uri);
    final method = request.method.toUpperCase();
    final status = response?.statusCode ?? 0;
    final name = switch (path) {
      '/api/config/parametrizacion/widget/branding/publico' => 'branding',
      '/api/productos/catalogo' => 'catalog',
      '/api/productos/categorias' => 'categories',
      '/api/colores-app/publica' => 'palette',
      '/api/config/parametrizacion/listar/logos/coporativo' => 'logo',
      '/api/configuration/contenido/destacado/lista' => 'campaigns',
      '/api/seguridad/rutas/listarRutas/admin' => 'adminRoutes',
      '/api/seguridad/rutas/listarRutas/arbol/admin' => 'adminTree',
      '/api/seguridad/rutas/listarRutas/public' => 'publicMenu',
      final path when path.startsWith('/api/carrito') => 'cart',
      final path when path.startsWith('/api/front/imgFondo') =>
        'loginBackground',
      _ => 'other',
    };
    unawaited(
      _record(
        'MabsRequest',
        name,
        duration,
        status: status,
        details: {
          if (status == 403) 'reason': blockedReason(response?.data),
          'operation': name,
          'method': method,
          'path': path,
          'endpoint': '$method $path',
          'domain': uri.host,
          'outcome': status >= 400
              ? 'httpError'
              : status > 0
              ? 'response'
              : failure?.name ?? 'unknown',
        },
      ),
    );
    if (uri.isScheme('https') || uri.isScheme('http')) {
      unawaited(
        _network(
          url: '${uri.origin}$path',
          method: method,
          duration: duration,
          request: request,
          response: response,
          failure: failure,
        ),
      );
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _finish(response.requestOptions, response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _finish(err.requestOptions, err.response, err.type);
    handler.next(err);
  }
}
