import 'package:app/core/network/app_metrics.dart';
import 'package:app/features/menu/data/public_menu_repository.dart';
import 'package:app/features/menu/presentation/public_home.dart';
import 'package:app/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('guests see home first and no admin or login links', () {
    final items = PublicMenuRepository.parse([
      {'name': 'Contacto', 'path': '/public/render/contactanos'},
      {'name': 'Admin', 'path': '/admin/ventas'},
      {'name': 'Login', 'path': '/public/render/login'},
      {'name': 'Home', 'path': '/public/render/home'},
    ]);
    expect(items.map((item) => item.name), ['Inicio', 'Contacto']);
  });

  test('shows listed hybrid destinations and excludes private-only routes', () {
    final items = PublicMenuRepository.parse([
      {
        'name': 'Tienda',
        'path': '/tienda',
        'accessTypeCodes': ['PUBLIC', 'PRIVATE'],
        'mostrarEnNavbarPublico': true,
        'mostrarEnSidebar': true,
      },
      {
        'name': 'Ventas',
        'path': '/admin/ventas',
        'accessTypeCodes': ['PRIVATE'],
        'mostrarEnNavbarPublico': true,
      },
      {
        'name': 'Oculta',
        'path': '/public/render/oculta',
        'mostrarEnNavbarPublico': false,
      },
    ]);
    expect(items.single.uri?.path, '/tienda');
  });

  testWidgets('New Relic records login and back once per navigation', (
    tester,
  ) async {
    const channel = MethodChannel('newrelic_mobile');
    final messenger = tester.binding.defaultBinaryMessenger;
    final events = <(String, String, String)>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'recordBreadcrumb' &&
          call.arguments['name'] == 'navigation') {
        final attributes = call.arguments['eventAttributes'] as Map;
        events.add((
          attributes['methodType'] as String,
          attributes['from'] as String,
          attributes['to'] as String,
        ));
      }
      return true;
    });
    final metrics = AppMetrics(startAgent: (_) async {});
    expect(metrics.navigationObserver, isNull);
    final original = FlutterError.onError;
    try {
      await metrics.start(
        AppMetrics.configFor(TargetPlatform.android, android: 'test'),
      );
    } finally {
      FlutterError.onError = original;
    }
    await tester.pumpWidget(
      MyApp(metrics: metrics, apiBaseUrl: 'https://api.example.org'),
    );
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(events, [
      ('didPush', '/', '/'),
      ('didPush', '/', '/login'),
      ('didPop', '/login', '/'),
    ]);
  });

  testWidgets('Login validates input before calling the API', (tester) async {
    await tester.pumpWidget(const MyApp(apiBaseUrl: 'https://api.example.org'));
    expect(find.byType(PublicHome), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Explorar'), findsOneWidget);
    expect(find.byTooltip('Mi carrito'), findsOneWidget);
    final icons = [
      Icons.home_outlined,
      Icons.grid_view_rounded,
      Icons.shopping_cart_outlined,
      Icons.person_outline,
    ].map((icon) => tester.getCenter(find.byIcon(icon))).toList();
    final spacing = icons[1].dx - icons.first.dx;
    for (var i = 1; i < icons.length; i++) {
      expect(icons[i].dy, closeTo(icons.first.dy, 0.5));
      expect(icons[i].dx - icons[i - 1].dx, closeTo(spacing, 0.5));
    }
    expect(
      tester.getCenter(find.text('Carrito')).dy,
      closeTo(tester.getCenter(find.text('Inicio')).dy, 0.5),
    );
    expect(find.byIcon(Icons.language), findsNothing);
    expect(find.byTooltip('Abrir sitio web'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Correo electrónico'), findsWidgets);
    await tester.tap(find.text('Ingresar'));
    await tester.pump();
    expect(find.text('Ingresa un correo válido.'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña.'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'cliente@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PublicHome), findsOneWidget);
  });
}
