import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Shares server-issued cookies with the embedded browser. No bearer token
/// is included in a URL or an injected script.
class WebSession {
  WebSession(String baseUrl) : origin = Uri.parse(baseUrl).origin;
  final String origin;

  // The deployed SPA uses same-origin /api and /socket.io. Only pair the
  // production API with its web proxy, never arbitrary environments.
  static const site = 'https://mabsbygabs.com';
  String get cookieOrigin =>
      origin == 'https://api-azure.mabsbygabs.com' ? site : origin;

  static const names = {
    'mabs_sess',
    'mabs_sess_1',
    'mabs_sess_2',
    'mabs_sess_3',
    'mabs_sess_4',
    'mabs_sess_5',
    'mabs_csrf',
  };
  Map<String, String> _cookies = const {};
  Future<void>? _pending;

  static Map<String, String> parse(List<String> headers) {
    final result = <String, String>{};
    for (final header in headers) {
      if (!names.contains(header.split('=').first.trim())) continue;
      try {
        final cookie = io.Cookie.fromSetCookieValue(header);
        if (cookie.value.isEmpty || cookie.maxAge == 0) {
          result.remove(cookie.name);
        } else if (cookie.name == 'mabs_csrf' || cookie.httpOnly) {
          result[cookie.name] = cookie.value;
        }
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  void capture(List<String> headers) {
    _cookies = parse(headers);
  }

  Future<void> _erase() async {
    final manager = CookieManager.instance();
    for (final host in {origin, site}) {
      for (final name in names) {
        await manager.deleteCookie(url: WebUri(host), name: name, path: '/');
      }
    }
  }

  Future<void> clear() async {
    _cookies = const {};
    final previous = _pending;
    if (previous == null) return;
    _pending = null;
    try {
      await previous;
    } catch (_) {}
    await _erase();
  }

  Future<void> _install(bool authenticated) async {
    if (!origin.startsWith('https://')) throw StateError('Se requiere HTTPS');
    final values = _cookies;
    await _erase();
    if (!authenticated) return;
    if (!values.containsKey('mabs_sess') || !values.containsKey('mabs_csrf')) {
      throw StateError('Faltan cookies de sesión');
    }
    for (final entry in values.entries) {
      final saved = await CookieManager.instance().setCookie(
        url: WebUri(cookieOrigin),
        name: entry.key,
        value: entry.value,
        path: '/',
        isSecure: true,
        isHttpOnly: entry.key != 'mabs_csrf',
        sameSite: HTTPCookieSameSitePolicy.LAX,
      );
      if (!saved) throw StateError('No se pudo preparar la sesión');
    }
  }

  Future<String> prepare(
    String sessionId,
    bool authenticated, {
    bool refresh = false,
  }) async {
    // Only refresh after the native session has been validated. A new
    // document will also receive a fresh sessionStorage bootstrap.
    if (refresh && authenticated) _pending = null;
    final pending = _pending ??= _install(authenticated);
    try {
      await pending;
    } catch (_) {
      if (identical(_pending, pending)) _pending = null;
      rethrow;
    }
    if (!identical(_pending, pending)) throw StateError('Sesión reemplazada');
    return script(
      sessionId,
      authenticated && cookieOrigin == site ? _cookies['mabs_csrf'] : null,
    );
  }

  static String script(String id, String? csrf) =>
      """
(() => {
  if(window.top !== window || location.origin !== 'https://mabsbygabs.com') return;
  const id = ${jsonEncode(id)};
  if(localStorage.getItem('mabs_cart_session_id') !== id) {
    localStorage.removeItem('user');
    localStorage.removeItem('mabs_cart_attribution_session');
    sessionStorage.removeItem('mabs_guest_session_id');
  }
  localStorage.setItem('mabs_cart_session_id',id);
  localStorage.removeItem('token');
  const csrf = ${jsonEncode(csrf)};
  if(csrf) {
    // The web logout endpoint clears cookies but may leave a valid JWT.
    // Preserve the explicit action across the SPA's redirect.
    if (typeof PerformanceObserver !== 'undefined') {
      const observer = new PerformanceObserver(list => {
        if (list.getEntries().some(e =>
          e.name === location.origin + '/api/registro/logout' &&
          (e.initiatorType === 'fetch' || e.initiatorType === 'xmlhttprequest')
        )) sessionStorage.setItem('mabs_flutter_logout', id);
      });
      observer.observe({entryTypes: ['resource']});
    }
    if(sessionStorage.getItem('mabs_flutter_session') !== id) {
      localStorage.setItem('mabs_sesion','1');
      sessionStorage.setItem('mabs_csrf_token',csrf);
      sessionStorage.setItem('mabs_flutter_session',id);
    }
  } else {
    sessionStorage.removeItem('mabs_flutter_logout');
    sessionStorage.removeItem('mabs_flutter_session');
    localStorage.removeItem('mabs_sesion');
    sessionStorage.removeItem('mabs_csrf_token');
  }
})();
""";
}
