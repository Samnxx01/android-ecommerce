import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/accounting/data/accounting_remote.dart';
import 'package:app/features/accounting/domain/accounting.dart';
import 'package:app/features/accounting/presentation/accounting_page.dart';
import 'package:app/features/accounting/presentation/accounting_view_model.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  const base = '/api/inventario/config';
  const path = '/admin/inventory/contable';
  const voucher = {
    'document': 'CE',
    'warehouse': 'Principal',
    'direction': 'IN',
    'date': '2026-08-01',
    'sku': 'abc',
    'quantity': '2',
    'cost': '1,50',
    'reason': 'Compra',
  };
  late AccountingRemote repo;
  late Dio dio;
  late List<RequestOptions> calls;
  late List<String> methods;
  late int status;
  setUp(() {
    methods = ['GET', 'POST', 'PUT', 'DELETE'];
    status = 200;
    calls = [];
    dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          if (status != 200 && !r.path.endsWith('mis-acciones')) {
            h.reject(
              DioException(
                requestOptions: r,
                response: Response<dynamic>(
                  requestOptions: r,
                  statusCode: status,
                ),
              ),
            );
            return;
          }
          final dynamic data = switch (r.path) {
            '/api/seguridad/rutas/mis-acciones' => {
              'data': {'metodos': methods},
            },
            '$base/comprobantes-contables' => {
              'data': [
                {'tipo': 'CE', 'numero': '22', 'totalProductos': 2},
              ],
              'total': 45,
            },
            '$base/comprobantes-contables/siguiente-numero' => {
              'data': {'siguienteFormateado': 'CE-0023'},
            },
            '$base/reglas-contables/admin' => {
              'data': [
                {
                  'codigo': 'A/B',
                  'nombre': 'Regla general',
                  'tipo': 'T',
                  'aplicaEn': 'VENTA',
                  'baseCalculo': 'COSTO',
                  'tarifa': 19,
                  'productosAplicacion': ['p1'],
                  'esSistema': true,
                },
                {'codigo': 'Z', 'nombre': 'Inactiva', 'estado': false},
              ],
            },
            '$base/metodos-pago/admin' => {
              'data': [
                {
                  'codigo': 'PSE',
                  'nombre': 'Pago en línea',
                  'esPse': true,
                  'bancosPse': ['B'],
                  'medioPagoDian': '10',
                },
                {'codigo': 'T', 'nombre': 'Tarjeta', 'puedeEditar': false},
              ],
            },
            '$base/metodos-pago/padres' => {
              'data': [
                {
                  'iud': 'g1',
                  'nombreMetodoPago': 'Pasarela 1',
                  'catalogoMetodoCodigo': 'PSE',
                  'pasarelaPago': 'prueba',
                },
              ],
            },
            '/api/productos/listar' => {
              'data': [
                {'sku': 'sku1', 'nombre': 'Producto'},
                {'sku': 'b', 'estadoCatalogo': 'INACTIVO'},
              ],
            },
            '/api/inventario/bodegas' => {
              'data': [
                {'nombre': 'Principal'},
                {'nombre': 'Vieja', 'estado': false},
              ],
            },
            '$base/documentos-soporte' => {
              'data': [
                {'codigo': 'CE', 'activo': true},
                {'codigo': 'X', 'activo': false},
              ],
            },
            '/api/perfil/seguridad/listar/bancos-colombia' => {
              'bancos': [
                {'sfcId': 'B', 'nombre': 'Banco demo'},
              ],
            },
            _ => {'data': []},
          };
          h.resolve(
            Response<dynamic>(requestOptions: r, data: data, statusCode: 200),
          );
        },
      ),
    );
    repo = AccountingRemote(
      GovernanceRemote(dio, BearerSession()..start('test')),
    );
  });
  tearDown(() => dio.close());
  Future<AccountingList> listing(AccountingArea a, {String q = ''}) =>
      repo.list(path, a, page: 2, period: DateTime(2026, 8), search: q);

  test('solo resuelve destinos contables bajo la ruta interna', () {
    for (final entry in {
      'reglas-contables': ServicePage.accountingRules,
      'comprobantes-contables': ServicePage.vouchers,
      'metodo-pago': ServicePage.paymentMethods,
    }.entries) {
      NativeRoute route(String host, String prefix) => NativeRoute.resolve(
        MenuItemRoute('Ir', Uri.parse('https://$host$prefix/${entry.key}'), []),
      );
      expect(route('mabsbygabs.com', path).page, entry.value);
      expect(route('example.org', path).page, isNull);
      expect(route('mabsbygabs.com', '/public').page, isNot(entry.value));
    }
  });

  test(
    'comprobantes conserva periodo y página y asigna número solo en servidor',
    () async {
      final result = await listing(AccountingArea.vouchers, q: 'CE');
      expect(result.total, 45);
      expect(result.actions, {AccountingAction.create});
      expect(
        calls
            .singleWhere((r) => r.path.endsWith('/comprobantes-contables'))
            .queryParameters,
        {'anio': 2026, 'mes': 8, 'page': 2, 'limit': 20, 'q': 'CE'},
      );
      final catalog = await repo.options(path, AccountingArea.vouchers);
      expect(catalog.choices['sku'], {'sku1': 'Producto'});
      expect(catalog.choices['warehouse'], {'Principal': 'Principal'});
      expect(catalog.choices['document']!.keys, ['CE']);
      expect(
        calls
            .singleWhere((r) => r.path.endsWith('/productos/listar'))
            .queryParameters['estadoCatalogo'],
        'ACTIVO',
      );
      expect(await repo.preview(path, 'CE'), 'CE-0023');
      await SaveAccounting(repo)(
        path,
        result,
        const AccountingChange(
          AccountingArea.vouchers,
          AccountingAction.create,
          values: voucher,
        ),
      );
      final post = calls.singleWhere((r) => r.method == 'POST');
      expect(post.headers['x-mabs-vista'], path);
      expect(post.data, {
        'sku': 'ABC',
        'bodega': 'Principal',
        'direction': 'IN',
        'quantity': 2,
        'unitCost': 1.5,
        'reason': 'Compra',
        'documentoCodigo': 'CE',
        'usarSecuenciaAutomatica': true,
        'referenceDocument': {'type': 'CE', 'issuedAt': '2026-08-01'},
      });
    },
  );

  test('rechaza montos no finitos, fechas imposibles y selección inválida de bancos', () async {
    for (final fields in [
      {'cost': 'NaN'},
      {'date': '2026-02-31'},
      {'quantity': '0'},
      {'direction': 'otro'},
    ]) {
      await expectLater(
        repo.save(
          path,
          AccountingChange(
            AccountingArea.vouchers,
            AccountingAction.create,
            values: {...voucher, ...fields},
          ),
        ),
        throwsFormatException,
      );
    }
    await expectLater(
      repo.save(
        path,
        const AccountingChange(
          AccountingArea.payments,
          AccountingAction.create,
          values: {'code': 'PSE', 'name': 'PSE', 'dian': '10', 'mode': 'UNICO'},
          banks: {'a', 'b'},
        ),
      ),
      throwsFormatException,
    );
    expect(calls, isEmpty);
  });

  test('edición de regla conserva asociaciones externas y protege registros del sistema', () async {
    final result = await listing(AccountingArea.rules, q: 'GENERAL');
    final rule = result.items.single;
    expect(
      result.allows(AccountingArea.rules, AccountingAction.delete, rule),
      isFalse,
    );
    await SaveAccounting(repo)(
      path,
      result,
      AccountingChange(
        AccountingArea.rules,
        AccountingAction.edit,
        entry: rule,
        values: {...rule.fields, 'rate': '10,5'},
      ),
    );
    expect(calls.last.path, '$base/reglas-contables/A%2FB');
    expect(calls.last.method, 'PUT');
    expect(calls.last.data['tarifa'], 10.5);
    expect(calls.last.data.containsKey('productosAplicacion'), isFalse);
    expect(calls.last.data.containsKey('categoriasAplicacion'), isFalse);
  });

  test('revalida permisos al guardar y respeta puedeEditar', () async {
    final result = await listing(AccountingArea.payments);
    final pse = result.items.first;
    expect(pse.banks, {'B'});
    expect((await repo.options(path, AccountingArea.payments)).banks, {
      'B': 'Banco demo',
    });
    expect(
      result.allows(
        AccountingArea.payments,
        AccountingAction.edit,
        result.items.last,
      ),
      isFalse,
    );
    methods = ['GET'];
    await expectLater(
      SaveAccounting(repo)(
        path,
        result,
        AccountingChange(
          AccountingArea.payments,
          AccountingAction.edit,
          entry: pse,
          values: pse.fields,
          banks: pse.banks,
        ),
      ),
      throwsA(AccountingFailure.denied),
    );
    expect(calls.every((r) => r.method == 'GET'), isTrue);
  });

  test(
    'pasarelas antiguas cubren ambos usos y se actualizan por identificador',
    () async {
      final data = await listing(AccountingArea.gateways);
      final row = data.items.single;
      expect(row.uses, {'MEMBRESIA', 'PRODUCTOS'});
      await SaveAccounting(repo)(
        path,
        data,
        AccountingChange(
          AccountingArea.gateways,
          AccountingAction.edit,
          entry: row,
          values: row.fields,
          uses: const {'PRODUCTOS'},
        ),
      );
      expect(calls.last.path, '$base/metodos-pago/padres/g1');
      expect(calls.last.data['aplicaA'], ['PRODUCTOS']);
      expect(calls.last.data['nombreMetodoPago'], 'Pasarela 1');
    },
  );

  test('solo un 401 solicita validar la sesión', () async {
    var checks = 0;
    final model = AccountingViewModel(
      repo,
      AccountingArea.rules,
      path,
      () async {
        checks++;
        return true;
      },
    );
    addTearDown(model.dispose);
    status = 403;
    await model.load();
    expect(checks, 0);
    expect(model.data, isNull);
    status = 401;
    await model.load();
    expect(checks, 1);
  });

  testWidgets(
    'métodos y pasarelas se consultan sin mostrar acciones de escritura en modo lectura',
    (tester) async {
      methods = ['GET'];
      await tester.pumpWidget(
        Provider<AccountingRepository>.value(
          value: repo,
          child: MaterialApp(
            home: AccountingPage(
              area: AccountingArea.payments,
              view: path,
              back: () {},
              validate: () async => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pago en línea'), findsOneWidget);
      expect(find.text('Crear método'), findsNothing);
      await tester.tap(find.text('Pasarelas'));
      await tester.pumpAndSettle();
      expect(find.text('Pasarela 1'), findsOneWidget);
      expect(find.text('Crear pasarela'), findsNothing);
    },
  );
}
