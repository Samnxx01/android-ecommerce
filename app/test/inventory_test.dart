import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/inventory/data/inventory_remote.dart';
import 'package:app/features/inventory/data/manual_sale_remote.dart';
import 'package:app/features/inventory/domain/inventory.dart';
import 'package:app/features/inventory/domain/manual_sale.dart';
import 'package:app/features/inventory/presentation/inventory_page.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/cart/domain/guest_billing.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late Dio client;
  late InventoryRemote api;
  late List<RequestOptions> calls;
  late Map<String, Object> answers;
  const path = '/admin/inventory/ventas-productos/pedidos-car';
  const sales = InventoryScope(InventoryArea.sales, path);
  setUp(() {
    calls = [];
    answers = {
      '/api/seguridad/rutas/mis-acciones': {
        'data': {
          'metodos': ['GET', 'POST', 'PUT', 'PATCH'],
        },
      },
    };
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          h.resolve(
            Response<dynamic>(
              requestOptions: r,
              statusCode: 200,
              data: answers[r.path] ?? {'data': []},
            ),
          );
        },
      ),
    );
    api = InventoryRemote(
      GovernanceRemote(client, BearerSession()..start('test')),
    );
  });
  tearDown(() => client.close(force: true));

  test(
    'El menú de inventario conserva sus rutas aunque usen otras pantallas',
    () {
      MenuItemRoute entry(String name, String path) =>
          MenuItemRoute(name, Uri.https('mabsbygabs.com', path), const []);
      final items = [
        entry('Terceros', '/admin/inventory/ventas-productos/terceros'),
        entry(
          'Carrito de compras',
          '/admin/inventory/ventas-productos/carrito-de-compras',
        ),
        entry(
          'Consultar factura electronica',
          '/admin/inventory/dian/consultar-factura-electronica',
        ),
        entry('Home', '/public/render/home'),
        entry('Carrito', '/public/render/carrito'),
      ];
      final groups = NativeRoute.groupLoose(items);
      expect(groups.map((i) => i.name), ['Inventario', 'Vistas públicas']);
      expect(groups.first.children.map((i) => i.name), [
        'Ventas productos',
        'DIAN',
      ]);
      expect(MenuItemRoute.destinations(groups), orderedEquals(items));
      expect(NativeRoute.groupLoose([items.first]).single.name, 'Inventario');
      expect(NativeRoute.groupLoose([items.last]).single, items.last);
    },
  );

  test('Abre las rutas de inventario sin suplantar la tienda', () {
    for (final e in {
      path: InventoryArea.sales,
      '/admin/inventory/inventario-fisico/inventarios/proovedores':
          InventoryArea.suppliers,
      '/admin/inventory/inventario-fisico/inventarios/ajuste-de-inventario':
          InventoryArea.adjustments,
      '/admin/inventory/inventario-fisico/inventarios/kardex-inventario':
          InventoryArea.ledger,
      '/admin/inventory/inventario-fisico/inventarios/orden-de-compras':
          InventoryArea.purchases,
      '/admin/inventarios/administracion/stock': InventoryArea.stock,
      '/admin/inventarios/administracion/movimientos': InventoryArea.ledger,
      '/admin/inventarios/administracion/orden-compras':
          InventoryArea.purchases,
      '/admin/inventarios/administracion/ajustes': InventoryArea.adjustments,
      '/admin/inventarios/administracion/bodegas': InventoryArea.warehouses,
      '/admin/inventarios/administracion/conciliacion':
          InventoryArea.reconciliation,
      '/admin/inventory/permisos-de-formularios': InventoryArea.permissions,
      '/admin/inventory/productos': InventoryArea.products,
      '/admin/inventory/proveedores': InventoryArea.suppliers,
    }.entries) {
      expect(
        NativeRoute.resolve(
          MenuItemRoute('Vista', Uri.https('mabsbygabs.com', e.key), const []),
        ).inventory,
        e.value,
      );
    }
    expect(
      NativeRoute.resolve(
        MenuItemRoute(
          'Productos',
          Uri.https('mabsbygabs.com', '/productos'),
          const [],
        ),
      ).inventory,
      isNull,
    );
  });
  test('El traslado no permite la misma bodega ni cantidades negativas', () {
    for (final v in [('Centro', '3'), ('Norte', '-1'), ('Norte', 'NaN')]) {
      expect(
        () => ManageInventory.validate(
          InventoryArea.ledger,
          InventoryChange(
            InventoryAction.transfer,
            fields: {
              'sku': 'A',
              'cantidad': v.$2,
              'bodega': 'Centro',
              'bodegaDestino': v.$1,
              'tipo': 'TR',
              'numero': '1',
            },
          ),
          {},
        ),
        throwsFormatException,
      );
    }
  });
  test(
    'La recepción parcial mantiene la posición y limita lo pendiente',
    () async {
      const location = InventoryScope(InventoryArea.purchases, '/compras');
      const row = InventoryRow(
        'id',
        'OC',
        {},
        actions: {InventoryAction.delivery},
        lines: [
          {'sku': 'A', 'cantidadOrdenada': '5', 'cantidadRecibida': '3'},
        ],
      );
      const data = InventoryData([row], 1, {'POST'});
      InventoryChange change(String quantity) => InventoryChange(
        InventoryAction.delivery,
        row: row,
        fields: {'numeroRecepcion': 'R', 'tipo': 'F', 'numero': '1'},
        lines: [
          {'sku': 'A', 'cantidadRecibida': quantity, 'ordenItemIndex': '0'},
        ],
      );
      expect(
        () => ManageInventory(api)(location, data, change('3'), {}),
        throwsFormatException,
      );
      expect(calls, isEmpty);
      await ManageInventory(api)(location, data, change('2'), {});
      expect(
        calls.single.path,
        '/api/inventario/compras/ordenes/id/recepciones',
      );
      expect(calls.single.data['items'].single['cantidadRecibida'], 2);
    },
  );
  test(
    'Busca código de barras y conserva la ruta y sesión al editar',
    () async {
      const scope = InventoryScope(InventoryArea.products, '/admin/productos');
      answers['/api/productos/listar'] = {
        'data': [
          {
            'iud': 'one',
            'nombre': 'Labial',
            'sku': 'M1',
            'precio': 10,
            'codigoBarras': 'ABC12345',
          },
        ],
      };
      final data = await api.load(scope, 'abc12345', 1);
      final row = data.rows.single;
      await ManageInventory(api)(
        scope,
        data,
        InventoryChange(InventoryAction.edit, row: row, fields: row.values),
        {},
      );
      expect(calls.last.method, 'PUT');
      expect(calls.last.headers['x-mabs-vista'], scope.path);
      expect(calls.last.data['codigoBarras'], 'ABC12345');
    },
  );
  test(
    'Solo permite reaplicar a pedidos habilitados y usa carritoId',
    () async {
      const base = '/api/carrito/admin/pedidos-aprobados';
      answers[base] = {
        'data': [
          {'id': 'a', 'carritoId': 'cart', 'puedeReaplicarKardex': true},
          {'id': 'b', 'carritoId': 'other'},
        ],
        'total': 22,
      };
      final data = await api.load(sales, 'M', 2);
      expect(calls.first.queryParameters['skip'], 20);
      expect(
        ManageInventory.allowed(
          InventoryArea.sales,
          data,
          InventoryAction.reconcile,
          data.rows.last,
        ),
        isFalse,
      );
      await ManageInventory(api)(
        sales,
        data,
        InventoryChange(InventoryAction.reconcile, row: data.rows.first),
        {},
      );
      expect(calls.last.path, '$base/cart/reaplicar-kardex');
      expect(calls.last.method, 'POST');
    },
  );
  test('No elimina permisos fuera del alcance visible', () async {
    answers['/api/inventario/config/formularios-autorizacion/opciones'] = {
      'data': {
        'policy': {'esDios': true},
        'formularios': [
          {
            'id': 'form',
            'formulariosConfig': {
              'usuarioIds': ['hidden'],
            },
          },
        ],
        'usuarios': [],
        'tenantGlobales': [],
      },
    };
    final data = await api.load(
      const InventoryScope(InventoryArea.permissions, '/permisos'),
      '',
      1,
    );
    expect(data.rows.single.actions, isEmpty);
  });
  test('Valida disponibilidad agregada, cotiza y distingue el efectivo del pago pendiente', () async {
    const base = '/api/carrito/admin/venta-manual';
    const customer = GuestBilling(
      documentType: 'CC',
      number: '10',
      name: 'Test',
      email: 'test@example.org',
      phone: '1',
      address: 'Test',
      department: (id: '1', name: 'D'),
      city: (id: '2', name: 'C'),
    );
    const SaleLine line = (
      product: (
        id: 'p',
        sku: 'S',
        available: 3,
        label: 'S',
        colors: <String, String>{},
      ),
      units: 2,
      color: null,
    );
    final service = RegisterSale(ManualSaleRemote(api), sales);
    expect(() => service.quote([line, line]), throwsFormatException);
    expect(calls, isEmpty);
    answers['$base/previsualizar'] = {
      'data': {'subtotal': 100, 'totalImpuestos': 19, 'total': 119},
    };
    answers[base] = {
      'data': {'reference': 'R'},
    };
    final quote = await service.quote([line]);
    const cash = (code: 'C', label: 'Caja', cash: true);
    expect(
      () => service.submit([line], cash, customer, quote, 118),
      throwsFormatException,
    );
    await service.submit([line], cash, customer, quote, 120);
    expect(calls.last.data['efectivoRecibido'], 120);
    await service.submit(
      [line],
      (code: 'W', label: 'Wompi', cash: false),
      customer,
      quote,
      120,
    );
    expect(calls.last.data['pagoYaRecibido'], isFalse);
    expect(calls.last.data.containsKey('efectivoRecibido'), isFalse);
  });
  test('Las solicitudes de ajuste se aprueban por su identificador y motivo de rechazo obligatorio', () async {
    const scope = InventoryScope(InventoryArea.adjustments, '/ajustes');
    answers['/api/inventario/ajustes'] = {
      'data': [
        {'iud': 'adj', 'estado': 'SOLICITADO', 'sku': 'P01'},
      ],
    };
    final result = await api.load(scope, '', 1);
    final item = result.rows.single;
    expect(
      () => ManageInventory(api)(
        scope,
        result,
        InventoryChange(InventoryAction.reject, row: item),
        {},
      ),
      throwsFormatException,
    );
    await ManageInventory(api)(
      scope,
      result,
      InventoryChange(InventoryAction.approve, row: item),
      {},
    );
    expect(calls.last.path, '/api/inventario/ajustes/adj/aprobar');
    expect(calls.last.method, 'POST');
  });
  test(
    'La conciliación consulta el documento y sus movimientos sin escribir',
    () async {
      const scope = InventoryScope(
        InventoryArea.reconciliation,
        '/conciliacion',
      );
      expect((await api.load(scope, '', 1)).rows, isEmpty);
      expect(calls, isEmpty);
      answers['/api/inventario/ledger/by-invoice/F01'] = {
        'data': {
          'invoiceId': 'F01',
          'validada': true,
          'movements': [
            {'sku': 'S', 'direction': 'OUT', 'quantity': 2, 'totalCost': 10},
          ],
        },
      };
      final result = await api.load(scope, 'F01', 1);
      expect(result.rows.single.fields['Costo total'], '10');
      expect(result.summary, contains('F01'));
      expect(calls.single.method, 'GET');
    },
  );
  test('La venta manual suma lotes, excluye inactivos y reconoce efectivo por catálogo', () async {
    answers['/api/productos/admin/ventas/listar'] = {
      'data': [
        {
          'id': 'ok',
          'nombre': 'Prueba',
          'sku': 'A',
          'productoVentaRelacion': {'manejaVentas': true},
          'estadoCatalogo': 'ACTIVO',
        },
        {
          'id': 'off',
          'sku': 'A',
          'productoVentaRelacion': {'manejaVentas': false},
          'estadoCatalogo': 'ACTIVO',
        },
      ],
    };
    answers['/api/inventario/reportes/stock-actual'] = {
      'data': [
        {'sku': 'A', 'cantidadDisponible': 1},
        {'sku': 'A', 'cantidadDisponible': 2},
      ],
    };
    answers['/api/inventario/config/metodos-pago/padres'] = {
      'data': [
        {'codigo': 'E', 'catalogoMetodoCodigo': 'EFECTIVO'},
        {'codigo': 'Z', 'estado': false},
      ],
    };
    final result = await ManualSaleRemote(api).catalog(sales);
    expect(result.products.single.available, 3);
    expect(result.payments.single.cash, isTrue);
  });
  testWidgets('Una bodega requiere confirmación antes del envío', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<InventoryRepository>.value(
        value: api,
        child: MaterialApp(
          home: InventoryPage(
            scope: const InventoryScope(InventoryArea.warehouses, '/bodegas'),
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Centro');
    await tester.tap(find.text('Revisar'));
    await tester.pumpAndSettle();
    expect(calls.where((r) => r.method == 'POST'), isEmpty);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(
      calls.where((r) => r.method == 'POST').single.data['nombre'],
      'Centro',
    );
  });
  testWidgets('La vista de stock sin permiso de escritura oculta acciones', (
    tester,
  ) async {
    answers['/api/inventario/reportes/stock-actual'] = {
      'data': [
        {
          'sku': 'SKU01',
          'cantidadDisponible': 5,
          'bodega': 'Centro',
          'proveedorNombre': 'Fábrica',
        },
      ],
    };
    answers['/api/seguridad/rutas/mis-acciones'] = {
      'data': {
        'metodos': ['GET'],
      },
    };
    await tester.pumpWidget(
      Provider<InventoryRepository>.value(
        value: api,
        child: MaterialApp(
          home: InventoryPage(
            scope: const InventoryScope(InventoryArea.stock, '/stock'),
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SKU01'), findsOneWidget);
    await tester.tap(find.text('SKU01'));
    await tester.pumpAndSettle();
    expect(find.text('Proveedor · Fábrica'), findsOneWidget);
    expect(find.text('Entrada'), findsNothing);
  });
}
