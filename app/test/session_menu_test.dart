import 'package:app/core/network/bearer_session.dart';
import 'package:dio/dio.dart';

import 'dart:async';

import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/features/menu/presentation/session_menu.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'intersects authenticated tree with allowed routes and keeps ancestors',
    () async {
      final client = Dio(BaseOptions(baseUrl: 'https://example.com'));
      final session = BearerSession()..start('test');
      final requests = <RequestOptions>[];
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (r, h) {
            requests.add(r);
            h.resolve(
              Response(
                requestOptions: r,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': r.path.endsWith('/arbol/admin')
                      ? [
                          {
                            'name': 'Grupo',
                            'path': '/grupo',
                            'children': [
                              {'name': 'Pedidos', 'path': '/pedidos'},
                              {'name': 'Oculto', 'path': '/otro'},
                            ],
                          },
                        ]
                      : [
                          {'path': '/pedidos'},
                        ],
                },
              ),
            );
          },
        ),
      );
      final menu = await MenuRemote(client, session).fetch();
      expect(
        requests.map((r) => r.path),
        unorderedEquals([
          '/api/seguridad/rutas/listarRutas/arbol/admin',
          '/api/seguridad/rutas/listarRutas/admin',
        ]),
      );
      expect(
        requests.every((r) => r.headers['Authorization'] == 'Bearer test'),
        isTrue,
      );
      expect(menu.single.uri, isNull);
      expect(menu.single.children.single.name, 'Pedidos');
      client.close();
    },
  );
  test('rejects external URLs and hidden entries', () {
    final routes = MenuDto.parse([
      {'name': 'External', 'path': '//example.org'},
      {'name': 'Script', 'path': 'javascript:alert(1)'},
      {'name': 'Hidden', 'path': '/private', 'mostrarEnSidebar': false},
      {'name': 'Perfil', 'path': '/perfil'},
    ]);
    expect(routes.single.uri.toString(), 'https://mabsbygabs.com/perfil');
  });

  testWidgets('expands children and removes revoked routes after refresh', (
    tester,
  ) async {
    final repo = FakeMenu();
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(repo), () {}),
          child: SessionMenu(
            email: 'test@example.org',
            logout: () {},
            launch: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ventas'));
    await tester.pumpAndSettle();
    expect(find.text('Pedidos'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '/pedidos');
    await tester.pumpAndSettle();
    expect(find.text('Pedidos'), findsOneWidget);
    expect(find.text('Ventas'), findsNothing);
    repo.enabled = false;
    await tester.tap(find.byTooltip('Actualizar menú'));
    await tester.pumpAndSettle();
    expect(find.text('Pedidos'), findsNothing);
    expect(find.text('No tienes módulos asignados.'), findsOneWidget);
  });
  testWidgets('groups socket events and unsubscribes on disposal', (
    tester,
  ) async {
    final repo = FakeMenu();
    final vm = MenuViewModel(WatchMenu(repo), () {});
    await tester.pump();
    repo.controller.add(null);
    repo.controller.add(null);
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.calls, 2);
    vm.dispose();
    expect(repo.controller.hasListener, isFalse);
    await repo.controller.close();
  });
}

class FakeMenu implements MenuRepository {
  bool enabled = true;
  int calls = 0;
  final controller = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get changes => controller.stream;
  @override
  Future<List<MenuItemRoute>> load() async {
    calls++;
    return enabled
        ? MenuDto.parse([
            {
              'name': 'Ventas',
              'children': [
                {'name': 'Pedidos', 'path': '/pedidos'},
              ],
            },
          ])
        : [];
  }
}
