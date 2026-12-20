import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:newrelic_mobile/config.dart';
import 'package:newrelic_mobile/newrelic_mobile.dart';
import 'package:newrelic_mobile/newrelic_navigation_observer.dart';

import '../../env.dart' as env;

/// Custom metrics include fixed operation labels, status codes and durations only.
class AppMetrics extends Interceptor {
  AppMetrics({Future<void> Function(Config)? startAgent})
    : _startAgent = startAgent ?? NewrelicMobile.instance.startAgent;

  final Future<void> Function(Config) _startAgent;
  Config? _active;
  late final _navigationObserver = NewRelicNavigationObserver();

  NavigatorObserver? get navigationObserver =>
      _active == null ? null : _navigationObserver;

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

  Future<void> _record(String type, String name, int ms, {int? status}) async {
    if (kDebugMode) debugPrint('MABS $name ${ms}ms ${status ?? ""}');
    if (_active == null) return;
    try {
      await NewrelicMobile.instance.recordCustomEvent(
        type,
        eventName: name,
        eventAttributes: {'durationMs': ms, 'statusCode': ?status},
      );
    } catch (_) {
      // Telemetry failures must never change the result of a request.
    }
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_timer] = Stopwatch()..start();
    handler.next(options);
  }

  void _finish(RequestOptions request, int? status) {
    final clock = request.extra.remove(_timer);
    if (clock is! Stopwatch) return;
    final name = switch (request.uri.path) {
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
        clock.elapsedMilliseconds,
        status: status ?? 0,
      ),
    );
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _finish(response.requestOptions, response.statusCode);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _finish(err.requestOptions, err.response?.statusCode);
    handler.next(err);
  }
}
