import 'dart:typed_data';

import 'package:app/core/network/web_session.dart';
import 'package:app/features/auth/domain/auth.dart';
import 'package:app/features/auth/domain/login_logo.dart';
import 'package:app/features/auth/presentation/auth_view_model.dart';
import 'package:app/features/auth/presentation/login_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Brand implements LoginLogo {
  @override
  Future<Uri?> background({bool loading = false}) async =>
      Uri.https('example.org', '/artwork.png');

  @override
  Future<Uint8List?> load() async => null;
}

class _UnusedAuth extends Fake implements AuthRepository {}

void main() {
  test('only production maps to the MABS web proxy', () {
    expect(
      WebSession('https://api-azure.mabsbygabs.com/').cookieOrigin,
      'https://mabsbygabs.com',
    );
    for (final origin in [
      'https://api-azure.mabsbygabs.com.example.org',
      'https://api-azure.mabsbygabs.com:8443',
      'https://test.example.org',
    ]) {
      expect(WebSession(origin).cookieOrigin, origin);
    }
  });

  testWidgets('login artwork fits portrait and stays stable with keyboard', (
    tester,
  ) async {
    final view = tester.view;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
    addTearDown(view.resetViewInsets);
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(360, 800);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<LoginLogo>.value(value: _Brand()),
          ChangeNotifierProvider(create: (_) => AuthViewModel(_UnusedAuth())),
        ],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pump();
    final image = find.byType(Image);
    expect(tester.widget<Image>(image).fit, BoxFit.contain);
    final rect = tester.getRect(image);
    expect(rect, tester.getRect(find.byType(Scaffold)));
    expect(rect.contains(tester.getCenter(find.byType(Form))), isTrue);
    view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(tester.getRect(image), rect);
    await tester.ensureVisible(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Ingresar')).dy, lessThan(500));
    view.resetViewInsets();
    view.physicalSize = const Size(800, 360);
    await tester.pump();
    expect(tester.widget<Image>(image).fit, BoxFit.contain);
    expect(tester.getRect(image), tester.getRect(find.byType(Scaffold)));
    expect(tester.takeException(), isNull);
  });
}
