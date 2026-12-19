import 'dart:async';

import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/admin/data/admin_repository_impl.dart';
import 'package:app/features/admin/domain/admin.dart';
import 'package:app/features/admin/presentation/admin_page.dart';

import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Access implements MenuRepository {
  final updates = StreamController<void>.broadcast(sync: true);
  bool allowed = true;
  String component = 'ProductosPrivado';

  @override
  Stream<void> get changes => updates.stream;

  @override
  Future<List<MenuItemRoute>> load() async => MenuDto.authorized(
    [
      {'name': 'Inventario', 'path': '/inventario', 'iud': 'product'},
    ],
    [
      if (allowed)
        {
          '_id': 'db',
          'iud': 'product',
          'path': '/ventas',
          'component': component,
        },
    ],
  );
}

void main() {
  late Dio client;
  late AdminRepositoryImpl repository;
  late List<RequestOptions> requests;
  int status = 200;
  setUp(() {
    requests = [];
    status = 200;
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final response = Response<dynamic>(
            requestOptions: request,
            statusCode: status,
            data: {
              'usuario': {
                'nombre': 'Ada',
                'correo': 'a@example.org',
                'token': 'secret',
                'password': 'password',
              },
              if (request.path == '/api/registro/listarRegistro')
                'usuarios': [
                  {
                    'nombre': 'Lina',
                    'correo': 'lina@example.org',
                    'estado': true,
                    'password': 'private',
                  },
                ]
              else
                'data': [
                  {'nombre': 'Brocha', 'sku': 'A15', 'precio': 0},
                  {'nombre': 'Labial', 'sku': 'L35'},
                ],
            },
          );
          if (status == 200) {
            handler.resolve(response);
          } else {
            handler.reject(
              DioException(requestOptions: request, response: response),
            );
          }
        },
      ),
    );
    repository = AdminRepositoryImpl(
      client,
      BearerSession()..start('test-token'),
    );
  });
  tearDown(() => client.close(force: true));

  Future<_Access> mount(
    WidgetTester tester, [
    String module = 'ProductosPrivado',
  ]) async {
    final access = _Access()..component = module;
    addTearDown(access.updates.close);
    await tester.pumpWidget(
      Provider<AdminRepository>.value(
        value: repository,
        child: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(access), () {}),
          child: MaterialApp(
            home: SessionWorkspace(email: 'a@example.org', logout: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    return access;
  }

  testWidgets('dashboard only loads users on explicit request', (tester) async {
    await mount(tester, 'DashboardAdmin');
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    await tester.tap(find.text('Usuarios'));
    await tester.pumpAndSettle();
    expect(requests.single.path, '/api/registro/listarRegistro');
    expect(find.text('Lina'), findsOneWidget);
    await tester.tap(find.text('Lina'));
    await tester.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Resumen de mis accesos'), findsOneWidget);
  });

  testWidgets('account shortcut uses the authenticated profile', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byTooltip('Mi perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    expect(requests.single.path, '/api/registro/sesion/actual');
  });

  testWidgets('authorized products use Flutter and disappear when revoked', (
    tester,
  ) async {
    final access = await mount(tester);
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminPage), findsOneWidget);
    expect(requests.single.path, '/api/productos/listar');
    expect(requests.single.headers['Authorization'], 'Bearer test-token');
    await tester.enterText(find.byType(TextField), 'l35');
    await tester.pumpAndSettle();
    expect(find.text('Labial'), findsOneWidget);
    expect(find.text('Brocha'), findsNothing);
    access.allowed = false;
    access.updates.add(null);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byType(AdminPage), findsNothing);
    expect(find.textContaining('ya no está disponible'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Inventario'), findsNothing);
  });
}
