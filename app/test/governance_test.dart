import 'dart:async';

import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/governance/domain/governance.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/governance/presentation/governance_page.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Menu implements MenuRepository {
  final events = StreamController<void>.broadcast(sync: true);
  bool enabled = true;
  @override
  Stream<void> get changes => events.stream;
  @override
  Future<List<MenuItemRoute>> load() async => [
    if (enabled)
      MenuItemRoute(
        'Herencia SA',
        Uri.https('mabsbygabs.com', '/admin/herencia-sa'),
        const [],
        component: 'GobernanzaModuloDinamico',
      ),
    MenuItemRoute(
      'Sin adaptador',
      Uri.https('mabsbygabs.com', '/admin/desconocido'),
      const [],
    ),
  ];
}

void main() {
  late Dio client;
  late GovernanceRepository repository;
  late List<RequestOptions> calls;
  late Map<String, dynamic> responses;
  setUp(() {
    calls = [];
    responses = {
      '/api/seguridad/rutas/mis-acciones': {
        'data': {
          'metodos': ['GET', 'PUT'],
        },
      },
      '/api/config/tenant/tipo/dios/sa/scope/jerarquia': {
        'data': {
          'tenants': [
            {'id': 'sa1', 'codigoJerarquia': 'Sede sur'},
          ],
        },
      },
      '/api/config/permisos/creacion/admin/tenant/global': {
        'data': [
          {
            'iud': 'id1',
            'tenantSuperTenant': 'sa1',
            'usuarioId': {'nombre': 'Persona A'},
            'vistas': ['v'],
            'acciones': ['a'],
            'password': 'oculto',
          },
          {
            'iud': 'id2',
            'tenantSuperTenant': 'sa2',
            'usuarioId': {'nombre': 'Persona B'},
          },
          {
            'iud': 'id3',
            'tenantGlobal': 'tg1',
            'usuarioId': {'nombre': 'Persona C'},
          },
        ],
      },
      '/api/seguridad/rutas/listarRutas/admin': {
        'data': [
          {'iud': 'v', 'name': 'Tienda'},
        ],
      },
      '/api/config/global/creacion/usu/tenant/global/selects': {
        'data': {
          'acciones': [
            {'iud': 'a', 'method': 'GET'},
          ],
        },
      },
      '/api/config/tenant/global/listar/reglas': {
        'data': [
          {
            'x-regla-id': 'opaque',
            'recurso': ['v'],
            'accionesUsu': ['a'],
            'politicasRuntimeIds': ['p'],
          },
        ],
      },
      '/api/config/tenant/global/reglas/catalogo': {
        'data': {
          'vistas': [
            {'id': 'v', 'name': 'Tienda'},
          ],
          'acciones': [
            {'id': 'a', 'method': 'GET'},
          ],
        },
      },
    };
    client = Dio(BaseOptions(baseUrl: 'https://test.example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: responses[r.path] ?? {'ok': true},
            ),
          );
        },
      ),
    );
    repository = GovernanceRepositoryImpl(
      GovernanceRemote(client, BearerSession()..start('demo-token')),
    );
  });
  tearDown(() => client.close(force: true));

  const tgPath = '/admin/tenant-global-actualizar-propio';
  const selects = '/api/config/global/creacion/usu/tenant/global/selects';
  const form = '/api/config/global/creacion/usu/tenant/global/tg1/formulario';
  const update = Selection(Section.updateTg, tgPath);

  void configureTg({String? own = 'tg1', bool multiple = false}) {
    responses[selects] = {
      'data': {
        'actor': {'tenantGlobalId': own},
        'tenantGlobalesDesdeJerarquiaCounters': [
          if (multiple) ...[
            {'id': 'tg1', 'label': 'Sede centro'},
            {'id': 'tg2', 'label': 'Sede norte'},
          ],
        ],
        'tiposTenant': [
          {'iud': 'type', 'tipo_acceso_apis': 'Comercio'},
        ],
        'dominiosScope': [
          {'id': 'd1', 'dominio': 'tienda.example.org'},
        ],
        'rolesMabs': [
          {'id': 'role', 'rol': 'Ventas'},
          {'id': 'other', 'rol': 'Soporte'},
        ],
        'acciones': [
          {'id': 'r', 'method': 'GET'},
          {'id': 'w', 'method': 'PUT'},
        ],
      },
    };
    responses[form] = {
      'data': {
        'iud': 'tg1',
        'tipo_tenant': 'type',
        'apisDominios': 'd1',
        'rolesMabs': 'role',
        'accionesUsu': ['r'],
        'password': 'oculto',
      },
    };
  }

  Future<void> showTg(WidgetTester tester) async {
    await tester.pumpWidget(
      Provider<GovernanceRepository>.value(
        value: repository,
        child: MaterialApp(
          home: GovernancePage(
            title: 'Actualizar tenant TG',
            section: Section.updateTg,
            path: tgPath,
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('TG form resolves independently of role lists and rules', () {
    expect(
      Section.resolve('TenantGlobalActualizarPropioForm', '/custom', 'Editar'),
      Section.updateTg,
    );
    expect(
      Section.resolve(
        'GobernanzaModuloDinamico',
        '/custom',
        'Actualizar tenant TG',
      ),
      Section.updateTg,
    );
    expect(Section.resolve('', tgPath, ''), Section.updateTg);
    expect(
      Section.resolve('', '/admin/tenant-global', 'Contenedor tenant'),
      Section.tenants,
    );
  });

  testWidgets(
    'own TG opens its populated form even when the role list is empty',
    (tester) async {
      configureTg(multiple: true);
      await showTg(tester);
      expect(find.text('Mi tenant global'), findsNothing);
      expect(find.text('Sede centro'), findsOneWidget);
      expect(find.text('Sede norte'), findsNothing);
      expect(find.text('Comercio'), findsOneWidget);
      expect(find.text('Ventas'), findsOneWidget);
      expect(find.text('tienda.example.org'), findsOneWidget);
      expect(find.text('Acciones de usuario (1)'), findsOneWidget);
      expect(find.text('Revisar cambios'), findsOneWidget);
      expect(find.textContaining('0 de 0'), findsNothing);
      expect(calls.map((c) => c.path), [
        selects,
        form,
        '/api/seguridad/rutas/mis-acciones',
      ]);
      for (final call in calls) {
        expect(call.headers['x-mabs-vista'], tgPath);
        expect(call.headers['Authorization'], 'Bearer demo-token');
      }
    },
  );

  testWidgets(
    'multiple targets require selection and GET alone stays read only',
    (tester) async {
      configureTg(own: null, multiple: true);
      responses['/api/seguridad/rutas/mis-acciones'] = {
        'metodos': ['GET'],
      };
      await showTg(tester);
      expect(calls.single.path, selects);
      await tester.tap(find.text('Tenant global'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sede centro').last);
      await tester.pumpAndSettle();
      expect(find.text('Solo lectura'), findsOneWidget);
      expect(find.text('Ventas'), findsOneWidget);
      expect(find.text('Revisar cambios'), findsNothing);
      expect(find.text('oculto'), findsNothing);
    },
  );

  testWidgets('no authorized tenant shows a scope message', (tester) async {
    configureTg(own: null);
    await showTg(tester);
    expect(find.textContaining('no tiene un tenant global'), findsOneWidget);
    expect(calls.single.path, selects);
  });

  test(
    'a target outside scope or mismatching response cannot be edited',
    () async {
      configureTg(multiple: true);
      await expectLater(
        repository.read(
          const Selection(Section.updateTg, tgPath, tenant: 'tg2'),
        ),
        throwsA(GovernanceFailure.denied),
      );
      expect(calls.single.path, selects);
      responses[form] = {'id': 'tg2'};
      await expectLater(
        repository.read(update),
        throwsA(GovernanceFailure.invalid),
      );
      expect(calls.every((r) => r.method == 'GET'), isTrue);
    },
  );

  test('only validated TG fields and selected actions are submitted', () async {
    configureTg();
    const scope = Selection(Section.updateTg, tgPath, tenant: 'tg1');
    final panel = await repository.read(scope);
    final row = panel.rows.single;
    final save = ApplyChange(repository);
    expect(
      () => save(
        scope,
        panel,
        Edit(Operation.updateTenant, row, methods: ['outside']),
      ),
      throwsA(GovernanceFailure.invalid),
    );
    await save(
      scope,
      panel,
      Edit(
        Operation.updateTenant,
        row,
        fields: const {'rolesMabs': 'other'},
        methods: const ['r', 'w'],
      ),
    );
    expect(calls.last.method, 'PUT');
    expect(calls.last.path, '/api/config/global/actualizar/tenant/global/tg1');
    expect(calls.last.data, {
      'rolesMabs': 'other',
      'accionesUsu': ['r', 'w'],
    });
  });

  test('resolves private views by path, component or legacy label', () {
    expect(
      Section.resolve('PermisosGlobal', '/admin/herencia-sa', 'Herencia'),
      Section.inheritanceSa,
    );
    expect(
      Section.resolve('', '/admin/custom', 'Herencia TG'),
      Section.inheritanceTg,
    );
    expect(
      Section.resolve('admin/LogosCorporativos.tsx', '/admin/custom', 'Marca'),
      Section.logos,
    );
    expect(
      Section.resolve(
        '',
        '/admin/gobernanza/reglas-tenant/reglas-sa/eliminar-reglas',
        '',
      ),
      Section.rulesSa,
    );
    expect(
      Section.resolve(
        '',
        '/admin/gobernanza/reglas-tenant/reglas-tenant-global/actualizar-tg',
        '',
      ),
      Section.rules,
    );
    expect(Section.resolve('', '/admin/unknown', 'Otro'), isNull);
  });

  test(
    'SA and TG are scoped separately, private fields are excluded',
    () async {
      const sa = Selection(
        Section.inheritanceSa,
        '/admin/herencia-sa',
        tenant: 'sa1',
      );
      final panel = await repository.read(sa);
      expect(panel.rows.single.title, 'Persona A');
      expect(panel.rows.single.fields.toString(), isNot(contains('oculto')));
      expect(calls.first.queryParameters['tenantSuperTenant'], 'sa1');
      expect(calls.first.queryParameters['incluirSuperAdmin'], true);
      const tg = Selection(
        Section.inheritanceTg,
        '/admin/herencia-tg',
        tenant: 'tg1',
      );
      final global = await repository.read(tg);
      expect(global.rows.single.title, 'Persona C');
      expect(
        calls.every(
          (r) =>
              r.headers['Authorization'] == 'Bearer demo-token' &&
              !r.followRedirects,
        ),
        isTrue,
      );
      expect(calls.last.headers['x-mabs-frontend-path'], tg.path);
    },
  );

  test(
    'updates a selected rule with opaque header and preserves policies',
    () async {
      const selection = Selection(
        Section.rules,
        '/admin/reglas-tenant',
        tenant: 'tg',
      );
      final panel = await repository.read(selection);
      final row = panel.rows.single;
      final apply = ApplyChange(repository);
      expect(
        () => apply(
          selection,
          panel,
          Edit(Operation.editRule, row, views: ['outside'], methods: ['a']),
        ),
        throwsA(GovernanceFailure.invalid),
      );
      expect(
        () => apply(selection, panel, Edit(Operation.revoke, row)),
        throwsA(GovernanceFailure.denied),
      );
      expect(calls.length, 3);
      await apply(
        selection,
        panel,
        Edit(Operation.editRule, row, views: ['v'], methods: ['a']),
      );
      expect(calls.last.method, 'PUT');
      expect(calls.last.headers['x-regla-id'], 'opaque');
      expect(calls.last.data, {
        'tenantGlobal': 'tg',
        'politicasRuntimeIds': ['p'],
        'permisos': [
          {
            'vistaId': 'v',
            'accionId': ['a'],
          },
        ],
      });
    },
  );

  test(
    'route changes require a PUT grant and send only the changed fields',
    () async {
      const scope = Selection(Section.routes, '/admin/editar-rutas');
      const grants = '/api/seguridad/rutas/mis-acciones';
      responses[grants] = {
        'data': {
          'metodos': ['GET'],
        },
      };
      final readOnly = await repository.read(scope);
      final apply = ApplyChange(repository);
      expect(
        () => apply(
          scope,
          readOnly,
          Edit(
            Operation.editRoute,
            readOnly.rows.single,
            fields: {'order': '2'},
          ),
        ),
        throwsA(GovernanceFailure.denied),
      );
      expect(calls.every((r) => r.method == 'GET'), isTrue);
      responses[grants] = {
        'data': {
          'metodos': ['PUT'],
        },
      };
      final write = await repository.read(scope);
      expect(
        () => apply(
          scope,
          write,
          Edit(
            Operation.editRoute,
            write.rows.single,
            fields: {'path': '/otro'},
          ),
        ),
        throwsA(GovernanceFailure.invalid),
      );
      await apply(
        scope,
        write,
        Edit(Operation.editRoute, write.rows.single, fields: {'order': '2'}),
      );
      expect(calls.last.path, '/api/seguridad/rutas/modificar/v');
      expect(calls.last.data, {'order': 2});
    },
  );

  test('hierarchy reads nested users and removes duplicates', () async {
    responses['/api/registro/jerarquia/usuarios'] = {
      'superAdminTree': [
        {
          'tenantsGlobales': [
            {
              'usuarios': [
                {'correo': 'x@example.org'},
              ],
            },
          ],
        },
      ],
      'usuariosRolCorporativo': [
        {'correo': 'x@example.org'},
      ],
    };
    final panel = await repository.read(
      const Selection(Section.hierarchy, '/admin/usuarios'),
    );
    expect(panel.rows.single.title, 'x@example.org');
  });

  test(
    'global inheritance targets only the user selected by the administrator',
    () async {
      const scope = Selection(
        Section.globalAssignment,
        '/admin/herencia-global',
        tenant: 'tg',
      );
      responses['/api/seguridad/rutas/mis-acciones'] = {
        'data': {
          'metodos': ['POST'],
        },
      };
      responses['/api/config/permisos/herencia-global/catalogo'] = {
        'data': {
          'vistas': [
            {'id': 'v', 'name': 'Tienda'},
          ],
          'acciones': [
            {'id': 'a', 'method': 'GET'},
          ],
          'usuarios': [
            {'id': 'u1', 'nombre': 'Ana', 'asignacion': null},
          ],
        },
      };
      final panel = await repository.read(scope);
      await ApplyChange(repository)(
        scope,
        panel,
        Edit(Operation.assign, panel.rows.last, views: ['v'], methods: ['a']),
      );
      expect(calls.last.data, {
        'tenantGlobal': 'tg',
        'alcance': 'USUARIO',
        'usuarioId': 'u1',
        'vistas': ['v'],
        'acciones': ['a'],
      });
    },
  );

  test('affiliate permissions stay within the selected role', () async {
    const base = '/api/config/marco-permisos-afiliado';
    const scope = Selection(
      Section.affiliates,
      '/admin/afiliados-mabs',
      tenant: 'role1',
    );
    responses['/api/seguridad/rutas/mis-acciones'] = {
      'data': {
        'metodos': ['POST'],
      },
    };
    responses['$base/roles'] = {
      'roles': [
        {'iud': 'role1', 'rol': 'Cliente'},
      ],
    };
    responses['$base/activo'] = {'rolCorporativoId': 'role1', 'marco': null};
    responses['$base/catalogo'] = {
      'acciones': [
        {'iud': 'a', 'method': 'GET'},
      ],
    };
    expect((await repository.tenants(scope)).single.label, 'Cliente');
    final panel = await repository.read(scope);
    await ApplyChange(repository)(
      scope,
      panel,
      Edit(Operation.assign, panel.rows.single, views: ['v'], methods: ['a']),
    );
    expect(calls.last.path, '$base/guardar');
    expect(calls.last.data, {
      'rolCorporativoId': 'role1',
      'vistas': ['v'],
      'acciones': ['a'],
    });
    responses['$base/activo'] = {'rolCorporativoId': 'role2'};
    await expectLater(
      repository.read(scope),
      throwsA(GovernanceFailure.denied),
    );
  });

  testWidgets(
    'private routes never start a WebView and revoked data is removed',
    (tester) async {
      final menu = _Menu();
      addTearDown(menu.events.close);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<GovernanceRepository>.value(value: repository),
            ChangeNotifierProvider(
              create: (_) => MenuViewModel(WatchMenu(menu), () {}),
            ),
          ],
          child: MaterialApp(
            home: SessionWorkspace(email: 'a@example.org', logout: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sin adaptador'));
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView), findsNothing);
      expect(calls, isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Herencia SA'));
      await tester.pumpAndSettle();
      expect(find.byType(GovernancePage), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.text('Persona A'), findsWidgets);
      expect(find.text('Persona B'), findsNothing);
      expect(calls.every((r) => r.method == 'GET'), isTrue);
      menu.enabled = false;
      menu.events.add(null);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.byType(GovernancePage), findsNothing);
      expect(find.textContaining('ya no está disponible'), findsOneWidget);
    },
  );
}
