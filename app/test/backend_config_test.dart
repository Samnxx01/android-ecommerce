import 'package:app/core/network/backend.dart';
import 'package:app/core/network/web_session.dart';
import 'package:app/env.dart' as env;
import 'package:app/features/menu/presentation/public_home.dart';
import 'package:app/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('Flutter backend takes precedence over the legacy variable', () {
    const configured = bool.hasEnvironment('API_BASE_URL_FLUTTER');
    const flutter = String.fromEnvironment('API_BASE_URL_FLUTTER');
    const legacy = String.fromEnvironment('API_BASE_URL');
    expect(env.apiBaseUrl, configured ? flutter : legacy);
  });

  test('backend is a single HTTPS origin', () {
    expect(
      backendOrigin(' https://stage.example.org:8443/ '),
      'https://stage.example.org:8443',
    );
    for (final invalid in [
      '',
      'http://api.test',
      'https://',
      'https://host.test/api',
      'https://user@host.test',
      'https://host.test?query',
      'https://host.test/#fragment',
      'https://host.test:99999',
    ]) {
      expect(backendOrigin(invalid), isNull);
    }
  });

  test('media follows the configured API without redirecting CDN images', () {
    const base = 'https://stage.example.org:8443';
    expect(
      backendMedia(base, '/images/photo')?.toString(),
      '$base/images/photo',
    );
    expect(
      backendMedia(
        base,
        'https://old.example.org/api/front/imgFondo/ver/logo?v=2',
      )?.toString(),
      '$base/api/front/imgFondo/ver/logo?v=2',
    );
    const cdn = 'https://images.example.org/asset.png';
    expect(backendMedia(base, cdn)?.toString(), cdn);
    expect(backendMedia(base, 'http://example.org/x'), isNull);
    expect(backendMedia(base, 'https://user@example.org/x'), isNull);
  });

  testWidgets('missing API configuration does not contact a default server', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp(apiBaseUrl: ''));
    expect(find.byType(PublicHome), findsNothing);
    expect(find.textContaining('API_BASE_URL_FLUTTER'), findsOneWidget);
  });

  testWidgets('Dio and the session use the configured origin', (tester) async {
    const checkEnv = bool.fromEnvironment('CHECK_BACKEND_ENV');
    const source = checkEnv
        ? env.apiBaseUrl
        : 'https://stage.example.org:8443/';
    final origin = backendOrigin(source);
    expect(origin, isNotNull);
    await tester.pumpWidget(
      checkEnv ? const MyApp() : const MyApp(apiBaseUrl: source),
    );
    // Let Dio finish its queued work against Flutter's test HTTP client.
    await tester.pump(const Duration(seconds: 1));
    final context = tester.element(find.byType(PublicHome));
    expect(context.read<Dio>().options.baseUrl, origin);
    expect(context.read<WebSession>().origin, origin);
  });
}
