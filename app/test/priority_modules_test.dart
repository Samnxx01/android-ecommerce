import 'package:app/features/auth/domain/auth.dart';
import 'package:app/features/auth/presentation/auth_view_model.dart';
import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/cart/presentation/cart_view_model.dart';
import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/admin/data/invoicing_remote.dart';
import 'package:app/features/admin/domain/invoicing.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/governance/domain/governance.dart';
import 'package:app/features/inventory/data/inventory_remote.dart';
import 'package:app/features/inventory/domain/inventory.dart';
import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/routes/data/routes_remote.dart';
import 'package:app/features/routes/domain/routes.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:app/features/admin/presentation/invoicing_page.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/features/menu/presentation/session_menu.dart';
import 'package:app/features/routes/presentation/routes_page.dart';

void main() {
  const view = '/admin/facturacion-dian';
  const base = '/api/seguridad/rutas';
  const orders = '/api/carrito/admin/pedidos-aprobados';
  const trace = '/api/dian/trazabilidad';
  late Dio client;
  late GovernanceRemote api;
  late Map<String, Object> results;
  late List<RequestOptions> calls;
  setUp(() {
    results = {
      '$base/mis-acciones': {
        'data': {
          'metodos': ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'],
        },
      },
      '/api/dian/configuracion/entorno': {
        'data': {
          'efectivo': {'ambiente': 'pruebas'},
        },
      },
    };
    calls = [];
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          h.resolve(
            Response<dynamic>(
              requestOptions: r,
              statusCode: 200,
              data: results[r.path] ?? {'data': []},
            ),
          );
        },
      ),
    );
    api = GovernanceRemote(client, BearerSession()..start('test'));
  });
  tearDown(() => client.close(force: true));

  test(
    'El árbol reconstruye 25 destinos únicos con dos identificadores de padre',
    () {
      final catalog = [
        for (var i = 0; i < 5; i++)
          {
            '_id': 'g$i',
            'iud': 'alias$i',
            'name': 'Grupo $i',
            'tipoNodo': 'MODULO',
            'order': i,
          },
        for (var i = 0; i < 25; i++)
          {
            'iud': 'id$i',
            'name': 'Vista $i',
            'path': '/admin/v$i',
            'padreId': {'iud': 'alias${i ~/ 5}'},
            'order': i,
            'tipoNodo': 'FORMULARIO',
          },
        {
          'iud': 'hidden',
          'name': 'Oculta',
          'path': '/admin/oculta',
          'mostrarEnSidebar': false,
        },
        {
          'iud': 'withoutGrant',
          'name': 'Sin asignar',
          'path': '/admin/privada',
        },
      ];
      final menu = MenuDto.authorized([
        for (var i = 24; i >= 0; i--) {'iud': 'id$i'},
        {'iud': 'id2'},
        {'iud': 'hidden'},
        {'name': 'Otra', 'path': '/admin/otra'},
      ], catalog);
      expect(menu.length, 5);
      for (var i = 0; i < 5; i++) {
        expect(menu[i].name, 'Grupo $i');
        expect(menu[i].children.map((c) => c.name), [
          for (var j = 0; j < 5; j++) 'Vista ${5 * i + j}',
        ]);
      }
      expect(
        MenuItemRoute.destinations(menu).map((e) => e.uri).toSet().length,
        25,
      );
    },
  );
  test('Conserva formularios con subformularios cuando el código de nodo es compartido', () {
    final menu = MenuDto.authorized(
      [
        {
          'iud': 'f',
          'tipoNodoId': 'ref',
          'children': [
            {'iud': 'sub'},
          ],
        },
      ],
      [
        {
          'iud': 'f',
          'name': 'Formulario',
          'path': '/admin/form',
          'tipoNodoId': {'codigo': 'MABS', 'nombre': 'Formulario'},
        },
        {
          'iud': 'sub',
          'name': 'Hijo',
          'path': '/admin/hijo',
          'tipoNodoId': {'codigo': 'MABS', 'order': 4},
        },
      ],
    );
    expect(MenuItemRoute.destinations(menu).map((e) => e.name), [
      'Formulario',
      'Hijo',
    ]);
  });
  test('Distingue trazabilidad, emisión, consulta y edición de rutas', () {
    NativeRoute route(String slug) => NativeRoute.resolve(
      MenuItemRoute(
        slug,
        Uri.parse('https://mabsbygabs.com/admin/$slug'),
        const [],
      ),
    );
    expect(route('facturacion-dian').page, ServicePage.dian);
    expect(route('emitir-factura').page, ServicePage.issue);
    expect(route('consultar-factura-electronica').page, ServicePage.invoice);
    expect(route('gestion-de-rutas').section, Section.routes);
  });
  test('DIAN usa el pedido aprobado para emitir y el identificador electrónico para transmitir', () async {
    results[orders] = {
      'data': [
        {'carritoId': 'car', 'invoiceId': 'interno'},
        {
          'carritoId': 'otro',
          'facturaElectronica': {'id': 'electronic'},
        },
      ],
      'total': 22,
    };
    final repo = InvoicingRemote(api);
    final action = InvoiceAction(repo);
    final data = await repo.list(SalesResource.orders, view, 'buscar', 2);
    expect(calls.first.queryParameters, {
      'skip': 20,
      'limit': 20,
      'q': 'buscar',
    });
    expect(data.environment, 'pruebas');
    expect(action.allowed(SalesResource.orders, data, data.rows.last), isFalse);
    await action(SalesResource.orders, view, data, data.rows.first);
    expect(calls.last.path, '$orders/car/factura-electronica');
    expect(calls.last.method, 'POST');
    results['$trace/facturas'] = {
      'data': [
        {
          'iud': 'electronic',
          'transmission': {'status': 'NOT_REQUESTED'},
        },
        {
          'iud': 'accepted',
          'transmission': {'status': 'ACCEPTED'},
        },
      ],
    };
    final invoices = await repo.list(SalesResource.invoices, view, 'ABC', 1);
    expect(
      action.allowed(SalesResource.invoices, invoices, invoices.rows.last),
      isFalse,
    );
    await action(SalesResource.invoices, view, invoices, invoices.rows.first);
    expect(calls.last.path, '/api/invoices/electronic/transmit');
    expect(calls.last.method, 'POST');
    results['$trace/factura/electronic'] = {
      'data': [
        {'tipoEvento': 'estado', 'estadoNuevo': 'PENDING'},
      ],
    };
    final events = await repo.history(view, 'electronic', 2);
    expect(events.single.status, 'PENDING');
    expect(calls.last.queryParameters['skip'], 20);
    expect(
      calls.every(
        (c) =>
            c.headers['Authorization'] == 'Bearer test' &&
            c.headers['x-mabs-vista'] == view,
      ),
      isTrue,
    );
  });
  test('Pedidos Car solo permite reenviar correo con factura y exige confirmación del servidor', () async {
    const scope = InventoryScope(
      InventoryArea.sales,
      '/admin/inventory/ventas-productos/pedidos-car',
    );
    results[orders] = {
      'data': [
        {'carritoId': 'first'},
        {
          'carritoId': 'last',
          'facturaElectronica': {'id': 'electronic'},
          'seguimiento': {
            'estadoActual': {'esFinal': true},
          },
        },
      ],
    };
    final repo = InventoryRemote(api);
    final data = await repo.load(scope, '', 1);
    final first = data.rows.first, last = data.rows.last;
    expect(first.actions, isNot(contains(InventoryAction.resend)));
    expect(last.actions, isNot(contains(InventoryAction.issue)));
    expect(last.actions, isNot(contains(InventoryAction.status)));
    await ManageInventory(repo)(
      scope,
      data,
      InventoryChange(InventoryAction.issue, row: first),
      {},
    );
    expect(calls.last.path, '$orders/first/factura-electronica');
    const resend = '$orders/last/reenviar-correo-factura';
    final command = InventoryChange(InventoryAction.resend, row: last);
    await expectLater(
      repo.save(scope, command),
      throwsA(InventoryFailure.unavailable),
    );
    results[resend] = {
      'data': {'enviado': true},
    };
    await ManageInventory(repo)(scope, data, command, {});
    expect(calls.last.path, resend);
    expect(calls.last.method, 'POST');
    expect(calls.last.data, isEmpty);
  });
  test('Las rutas aplican los cambios por separado, preservan permisos y evitan ciclos', () async {
    const routeView = '/admin/gestion-rutas';
    const fields = {
      'name': 'Padre',
      'order': '1',
      'path': '/admin/padre',
      'layout': 'AdminLayout',
      'tipoNodoId': 'modulo',
      'component': 'Padre',
    };
    results['$base/listarRutas/admin'] = {
      'data': [
        {
          ...fields,
          '_id': 'p',
          'iud': 'alias',
          'estadoRuta': true,
          'accionBajaPermitida': 'ELIMINAR',
        },
        {
          ...fields,
          '_id': 'child',
          'path': '/admin/hijo',
          'padreId': {'iud': 'alias'},
          'puedeGestionarBaja': false,
        },
      ],
    };
    final repo = RoutesRemote(api);
    final catalog = await repo.list(routeView);
    final parent = catalog.rows.first, child = catalog.rows.last;
    expect(catalog.allows(RouteCommand.remove, child), isFalse);
    expect(catalog.allows(RouteCommand.disable, parent), isTrue);
    expect(catalog.allows(RouteCommand.enable, child), isTrue);
    expect(
      () => RouteChange(
        RouteCommand.edit,
        parent,
        fields: {'padreId': 'child'},
      ).validate(catalog),
      throwsFormatException,
    );
    final add = RouteChange(
      RouteCommand.create,
      null,
      fields: {...fields, 'path': '/admin/new', 'padreId': 'p'},
      grants: {
        'allowedRoles': {'admin'},
        'acciones': {'read'},
        'accessType': {'private'},
      },
    );
    add.validate(catalog);
    await repo.apply(routeView, add);
    expect(calls.last.method, 'POST');
    expect(calls.last.path, '$base/permisos');
    expect(calls.last.data['accessType'], 'private');
    expect(calls.last.data['allowedRoles'], ['admin']);
    expect(calls.last.data['order'], 1);
    final edit = RouteChange(
      RouteCommand.edit,
      child,
      fields: {'padreId': '', 'component': 'Vista'},
    );
    edit.validate(catalog);
    await repo.apply(routeView, edit);
    expect(calls.last.data, {'padreId': null, 'component': 'Vista'});
    expect(calls.last.path, '$base/modificar/child');
    for (final cmd in [RouteCommand.disable, RouteCommand.enable]) {
      final row = cmd == RouteCommand.enable ? child : parent;
      await repo.apply(routeView, RouteChange(cmd, row));
      expect(calls.last.method, 'PUT');
      expect(calls.last.path, '$base/modificar/estados/${row.id}');
      expect(calls.last.data, {'isActive': cmd == RouteCommand.enable});
    }
    await repo.apply(routeView, RouteChange(RouteCommand.remove, parent));
    expect(calls.last.method, 'DELETE');
    expect(calls.last.path, '$base/inactivo/sistema/p');
    expect(calls.last.data, {'accion': 'ELIMINAR'});
    results['$base/mis-acciones'] = {'data': {}};
    expect((await repo.list(routeView)).allows(RouteCommand.create), isFalse);
  });

  test(
    'Un 401 del carrito comprueba la sesión antes de cerrar la cuenta',
    () async {
      final session = _Session();
      final auth = AuthViewModel(session);
      await auth.login('test@example.org', 'test', (_) async => null);
      late Future<SessionStatus> checked;
      final vm = CartViewModel(_DeniedCart(), 'guest', () {
        checked = auth.checkSession();
      });
      for (final status in [
        SessionStatus.active,
        SessionStatus.unavailable,
        SessionStatus.expired,
      ]) {
        session.status = status;
        expect(await vm.refresh(), isFalse);
        expect(await checked, status);
        expect(auth.user == null, status == SessionStatus.expired);
      }
      expect(session.cleared, 1);
      auth.dispose();
      vm.dispose();
    },
  );
  test(
    'Pedidos y DIAN respetan el bloqueo por pedido y el ID de factura',
    () async {
      results[orders] = {
        'data': [
          {'carritoId': 'blocked', 'puedeGenerarFacturaElectronica': false},
          {
            'carritoId': 'done',
            'facturaElectronica': {'_id': 'documento'},
          },
        ],
      };
      final repo = InvoicingRemote(api);
      final data = await repo.list(SalesResource.orders, view, '', 1);
      expect(data.canSubmit, isTrue);
      expect(data.rows.last.invoiceId, 'documento');
      final action = InvoiceAction(repo);
      expect(
        () => action(SalesResource.orders, view, data, data.rows.first),
        throwsStateError,
      );
      final sales = await InventoryRemote(api).load(
        const InventoryScope(InventoryArea.sales, '/admin/pedidos-car'),
        '',
        1,
      );
      expect(sales.rows.first.actions, isNot(contains(InventoryAction.issue)));
      expect(calls.every((r) => r.method == 'GET'), isTrue);
    },
  );
  test('El árbol privado de inventario manda sobre el indicador del catálogo plano', () {
    const path = '/admin/inventory/ventas-productos/pedidos-car';
    const order = {
      '_id': 'order',
      'path': path,
      'name': 'Pedidos Car',
      'estadoRuta': true,
      'layout': 'AdminLayout',
      'mostrarEnSidebar': false,
    };
    const catalog = [
      order,
      {
        '_id': 'extra',
        'name': 'Bodegas',
        'path': '/admin/inventory/bodegas',
        'estadoRuta': true,
      },
    ];
    const node = {'_id': 'order', 'path': path, 'children': []};
    final tree = MenuDto.authorized([node], catalog);
    expect(MenuItemRoute.destinations(tree).single.uri?.path, path);
    expect(
      MenuDto.authorized([
        {...node, 'estadoRuta': false},
      ], catalog),
      isEmpty,
    );
    expect(
      MenuDto.authorized([
        {...node, 'mostrarEnSidebar': false},
      ], catalog),
      isEmpty,
    );
    expect(
      MenuDto.authorized(
        [node],
        [
          {...order, 'estadoRuta': false},
        ],
      ),
      isEmpty,
    );
    expect(MenuDto.authorized([], [order]), isEmpty);
    expect(
      MenuDto.authorized([
        {...node, '_id': 'other'},
      ], catalog),
      isEmpty,
    );
  });

  test('Conserva un único Inventario cuando el árbol usa hijos y no hay enlaces sueltos', () {
    const path = '/admin/inventory/ventas-productos/pedidos-car';
    const entry = {
      '_id': 'pedido',
      'name': 'Pedidos Car',
      'path': path,
      'estadoRuta': true,
      'mostrarEnSidebar': false,
    };
    final tree = MenuDto.authorized(
      [
        {
          'name': 'Inventario',
          'hijos': [
            {'_id': 'pedido', 'path': path, 'hijos': []},
            {
              '_id': 'revocado',
              'path': '/admin/inventory/bodegas',
              'hijos': [],
              'estadoRuta': false,
            },
          ],
        },
      ],
      [
        entry,
        {...entry, '_id': 'revocado', 'path': '/admin/inventory/bodegas'},
        {
          ...entry,
          '_id': 'extra',
          'path': '/admin/inventory/stock',
          'mostrarEnSidebar': true,
        },
      ],
    );
    final group = NativeRoute.groupLoose(tree).single;
    expect(group.name, 'Inventario');
    expect(group.children.single.name, 'Ventas productos');
    final target = MenuItemRoute.destinations([group]).single;
    expect(target.uri?.path, path);
    expect(NativeRoute.resolve(target).inventory, InventoryArea.sales);
  });

  testWidgets('Inventario agrupa las vistas privadas sin cambiar su destino', (
    tester,
  ) async {
    const root = '/admin/inventory';
    const cart = '$root/ventas-productos/carrito-de-compras';
    final items = MenuDto.parse([
      {'name': 'Terceros', 'path': '$root/ventas-productos/terceros'},
      {'name': 'Carrito de compras', 'path': cart},
      {
        'name': 'Consultar factura electronica',
        'path': '$root/dian/consultar-factura-electronica',
      },
      {'name': 'Home', 'path': '/public/render/home'},
      {'name': 'Carrito', 'path': '/public/render/carrito'},
    ]);
    final groups = NativeRoute.groupLoose(items);
    expect(groups.map((g) => g.name), ['Inventario', 'Vistas públicas']);
    final inventory = groups.first;
    expect(inventory.uri, isNull);
    expect(inventory.children.map((c) => c.name), ['Ventas productos', 'DIAN']);
    expect(
      MenuItemRoute.destinations(inventory.children)
          .map((r) => NativeRoute.resolve(r).page),
      [ServicePage.thirdParties, ServicePage.cart, ServicePage.invoice],
    );
    expect(
      MenuItemRoute.destinations(groups).map((i) => i.uri),
      unorderedEquals(items.map((i) => i.uri)),
    );

    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(_Menu(items)), () {}),
          child: SessionMenu(
            email: 'test@example.org',
            logout: () {},
            launch: (uri) async {
              opened = uri;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final name in [
      'Inventario',
      'Ventas productos',
      'Carrito de compras',
    ]) {
      await tester.ensureVisible(find.text(name));
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect(opened?.path, cart);
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Inventario'),
      ),
      findsOneWidget,
    );
  });

  test('Conserva una sola carpeta y solo los destinos recibidos', () {
    final items = MenuDto.parse([
      {
        'name': 'Pedidos Car',
        'path': '/admin/inventory/ventas-productos/pedidos-car',
      },
    ]);
    final group = NativeRoute.groupLoose(items).single;
    expect(group.name, 'Inventario');
    expect(MenuItemRoute.destinations([group]).single, same(items.single));
    final existing = MenuDto.parse([
      {
        'name': 'Inventario',
        'children': [
          {
            'name': 'Ventas productos',
            'children': [
              {
                'name': 'Terceros',
                'path': '/admin/inventory/ventas-productos/terceros',
              },
            ],
          },
        ],
      },
    ]);
    final merged = NativeRoute.groupLoose([...existing, ...items]).single;
    expect(merged.children.single.name, 'Ventas productos');
    expect(merged.children.single.children.map((i) => i.name), [
      'Terceros',
      'Pedidos Car',
    ]);
    expect(NativeRoute.groupLoose(const []), isEmpty);
  });

  testWidgets('Revisa rutas autorizadas sin mostrar parámetros de consulta', (
    tester,
  ) async {
    final data = MenuDto.parse([
      {
        'name': 'Ventas',
        'children': [
          {'name': 'Emitir factura', 'path': '/admin/emitir-factura'},
          {'name': 'Próximamente', 'path': '/admin/pendiente?token=privado'},
        ],
      },
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(_Menu(data)), () {}),
          child: SessionMenu(
            email: 'test@example.org',
            logout: () {},
            launch: (_) async {},
            onExplore: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Revisar jerarquía'));
    await tester.pumpAndSettle();
    expect(find.text('2 rutas · 1 sin pantalla nativa'), findsOneWidget);
    expect(find.text('Ventas › Emitir factura'), findsOneWidget);
    expect(find.text('/admin/pendiente'), findsOneWidget);
    expect(find.textContaining('privado'), findsNothing);
  });

  testWidgets('Menú y revisión de jerarquía coinciden en Inventario', (
    tester,
  ) async {
    final data = MenuDto.parse([
      {
        'name': 'Terceros',
        'path': '/admin/inventory/ventas-productos/terceros',
      },
      {
        'name': 'Carrito de compras',
        'path': '/admin/inventory/ventas-productos/carrito-de-compras',
      },
      {
        'name': 'Consultar factura',
        'path': '/admin/inventory/dian/consultar-factura-electronica',
      },
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(_Menu(data)), () {}),
          child: SessionMenu(
            email: 'test@example.org',
            logout: () {},
            launch: (_) async {},
            onExplore: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    expect(find.text('Ventas productos'), findsOneWidget);
    expect(find.text('DIAN'), findsOneWidget);
    await tester.tap(find.byTooltip('Revisar jerarquía'));
    await tester.pumpAndSettle();
    expect(
      find.text('Inventario › Ventas productos › Terceros'),
      findsOneWidget,
    );
    expect(find.text('Inventario › DIAN › Consultar factura'), findsOneWidget);
  });

  testWidgets('El editor de rutas permite cancelar sin guardar', (
    tester,
  ) async {
    results['$base/tipos-nodo'] = {
      'data': [
        {'_id': 'tipo', 'nombre': 'Formulario'},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<RoutesRepository>.value(
          value: RoutesRemote(api),
          child: RoutesPage(
            view: '/admin/gestion-rutas',
            back: () {},
            validate: () async => true,
            reloadMenu: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear ruta'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva ruta'), findsOneWidget);
    expect(find.text('Componente'), findsOneWidget);
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva ruta'), findsNothing);
    expect(calls.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('Se puede revisar y cancelar la emisión desde DIAN', (
    tester,
  ) async {
    results[orders] = {
      'data': [
        {'carritoId': 'unico', 'ventaReferencia': 'PED-5'},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<InvoicingRepository>.value(
          value: InvoicingRemote(api),
          child: DianWorkspace(
            view: view,
            back: () {},
            validate: () async => true,
            issue: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emitir factura'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pedido PED-5'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(calls.every((r) => r.method == 'GET'), isTrue);
  });
}

class _Menu implements MenuRepository {
  const _Menu(this.rows);
  final List<MenuItemRoute> rows;
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<List<MenuItemRoute>> load() async => rows;
}

class _DeniedCart extends Fake implements CartRepository {
  @override
  Future<Cart> fetch() async => throw CartFailure.expired;
}

class _Session extends Fake implements AuthRepository {
  SessionStatus status = SessionStatus.active;
  int cleared = 0;
  @override
  Future<String?> turnstileSiteKey() async => null;
  @override
  Future<SessionUser> login(
    String email,
    String password, {
    String? turnstileToken,
  }) async => SessionUser(email);
  @override
  Future<SessionStatus> checkSession() async => status;
  @override
  Future<void> clearSession() async {
    cleared++;
  }
}
