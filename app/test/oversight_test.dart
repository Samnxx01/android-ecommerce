import 'dart:async';

import 'package:app/main.dart' show SessionWorkspace;
import 'package:app/features/menu/presentation/menu_view_model.dart';

import 'package:app/core/network/bearer_session.dart';
import 'package:app/core/network/socket_events.dart';
import 'package:app/features/governance/domain/governance.dart'
    show GovernanceFailure;
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/oversight/data/oversight_remote.dart';
import 'package:app/features/oversight/domain/oversight.dart';
import 'package:app/features/oversight/presentation/oversight_page.dart';
import 'package:app/features/oversight/presentation/oversight_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Assigned implements MenuRepository {
  final List<MenuItemRoute> links;
  _Assigned(this.links);
  @override
  Future<List<MenuItemRoute>> load() async => links;
  @override
  Stream<void> get changes => const Stream.empty();
}

class _Signals extends Fake implements SocketEvents {
  final signals = StreamController<void>.broadcast();
  @override
  Stream<void> auditChanges() => signals.stream;
  @override
  Stream<void> securityChanges() => signals.stream;
}

void main() {
  const audit = '/admin/dinamic/rutas/auditoria-vistas';
  const security = '/admin/dinamic/rutas/seguridad-web';
  const api = '/api/inventario/auditorias/crud';
  late _Signals events;
  late OversightRemote repository;
  late Dio dio;
  late List<RequestOptions> calls;
  late int status;
  late int checks;
  late bool full, writable;
  late String revision;
  Future<bool> validate() async {
    checks++;
    return true;
  }

  setUp(() {
    events = _Signals();
    calls = [];
    status = 200;
    checks = 0;
    full = false;
    writable = true;
    revision = '2026-01-01T00:00:00Z';
    dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          final data = switch (r.path) {
            '$api/catalogo-formularios' => {
              'vistas': [
                {
                  'rutaId': 'R',
                  'nombre': 'Ventas',
                  'formularios': [
                    {
                      'configId': 'F',
                      'nombre': 'Pedido',
                      'botones': [
                        {'titulo': 'Guardar', 'method': 'POST'},
                      ],
                    },
                  ],
                },
              ],
              'entidadesAuditoria': [
                {'_id': 'PEDIDO'},
              ],
            },
            api => {
              'pagina': r.queryParameters['pagina'],
              'totalPaginas': 2,
              'total': 12,
              'registros': [
                {
                  'accion': 'CREAR',
                  'entidad': 'PEDIDO',
                  'entidadId': '1',
                  'usuarioId': {'nombre': 'Prueba'},
                  'anterior': {'estado': 'Nuevo'},
                  'nuevo': {
                    'estado': 'Listo',
                    'password': 'no visible',
                    'nombre': {'token': 'no visible'},
                  },
                },
              ],
            },
            '/api/seguridad/rutas/mis-acciones' => {
              'metodos': ['GET', if (writable) 'PUT'],
            },
            '/api/seguridad/config-limitadores-alertas' => {
              if (full) ...{
                'actualizadoEl': revision,
                'ipsExcluidas': ['192.0.2.1'],
                'newRelic': {
                  'enviarEventosSeguridad': true,
                  'enviarEventosLimite': true,
                  'enviarEventosAlerta': false,
                },
                'catalogoTiempos': [
                  {'minutos': 15},
                ],
                'limites': {'minimo': 1, 'maximo': 100},
              },
              'limitadores': [
                {
                  'clave': 'login',
                  'grupo': 'Acceso',
                  'etiqueta': 'Inicio de sesión',
                  'activo': true,
                  'valor': 5,
                  'ventanaMinutos': 10,
                },
                if (full)
                  {
                    'clave': 'otra',
                    'grupo': 'Acceso',
                    'etiqueta': 'Otra',
                    'activo': true,
                    'valor': 7,
                    'ventanaMinutos': 10,
                  },
              ],
              'alertas': {
                if (full) ...{
                  'umbral': 10,
                  'ventanaMinutos': 10,
                  'cooldownMinutos': 30,
                },
                'activo': true,
                'correos': ['oculto@example.org'],
              },
              'estadoNewRelic': {'habilitado': true, 'conectado': true},
            },
            _ => throw StateError(r.path),
          };
          final response = Response<dynamic>(
            requestOptions: r,
            statusCode: status,
            data: {'data': data},
          );
          if (status != 200) {
            h.reject(
              DioException.badResponse(
                statusCode: status,
                requestOptions: r,
                response: response,
              ),
            );
            return;
          }
          h.resolve(response);
        },
      ),
    );
    repository = OversightRemote(
      GovernanceRemote(dio, BearerSession()..start('test')),
      events,
    );
  });
  tearDown(() async {
    dio.close(force: true);
    await events.signals.close();
  });

  test('Distingue ambos destinos administrativos y rechaza otros orígenes', () {
    ServicePage? target(String path, [String host = 'mabsbygabs.com']) =>
        NativeRoute.resolve(
          MenuItemRoute('Vista', Uri.https(host, path), const []),
        ).page;
    expect(target(audit), ServicePage.viewAudit);
    expect(target(security), ServicePage.webSecurity);
    expect(target(audit, 'example.org'), isNull);
    expect(target('/public/seguridad-web'), isNull);
  });

  test(
    'Historial paginado por acción y entidad, sin snapshots sensibles',
    () async {
      final result = await repository.history(
        audit,
        AuditAction.create,
        'PEDIDO',
        2,
      );
      expect(calls.single.queryParameters, {
        'pagina': 2,
        'limite': 10,
        'accion': 'CREAR',
        'entidad': 'PEDIDO',
      });
      expect(calls.single.headers['x-mabs-vista'], audit);
      expect(result.records.single.changes.single, (
        field: 'estado',
        before: 'Nuevo',
        after: 'Listo',
      ));
      expect(result.page, 2);
    },
  );

  test('Un 403 limpia los datos y solo un 401 revalida la sesión', () async {
    final vm = OversightViewModel(repository, security, false, validate);
    await vm.load();
    expect(vm.security!.connected, isTrue);
    status = 403;
    await vm.refresh();
    expect(vm.security, isNull);
    expect(checks, 0);
    status = 401;
    await vm.refresh();
    expect(checks, 1);
    vm.dispose();
  });

  testWidgets('Abre las dos vistas desde Mis módulos y vuelve al menú', (
    tester,
  ) async {
    final menu = _Assigned([
      MenuItemRoute(
        'Auditoria-vistas',
        Uri.https('mabsbygabs.com', audit),
        const [],
      ),
      MenuItemRoute(
        'seguridad-web',
        Uri.https('mabsbygabs.com', security),
        const [],
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            Provider<OversightRepository>.value(value: repository),
            ChangeNotifierProvider(
              create: (_) => MenuViewModel(WatchMenu(menu), () {}),
            ),
          ],
          child: SessionWorkspace(email: 'test@example.org', logout: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final link in menu.links) {
      if (find.text(link.name).evaluate().isEmpty) {
        await tester.tap(find.text('Rutas Dinámicas'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(link.name));
      await tester.pumpAndSettle();
      expect(find.byType(OversightPage), findsOneWidget);
      expect(calls.last.headers['x-mabs-vista'], link.uri!.path);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Mis módulos'), findsOneWidget);
    }
  });

  Widget page(bool history) => MaterialApp(
    home: Provider<OversightRepository>.value(
      value: repository,
      child: OversightPage(
        audit: history,
        view: history ? audit : security,
        back: () {},
        validate: validate,
      ),
    ),
  );
  test(
    'El editor conserva las demás reglas, exclusiones y opciones de monitoreo',
    () async {
      full = true;
      final snapshot = await repository.security(security);
      expect(snapshot.canEdit, isTrue);
      const change = SecurityChange(
        rule: 'login',
        enabled: true,
        value: 8,
        minutes: 15,
      );
      await repository.updateSecurity(security, snapshot, change);
      final put = calls.singleWhere((r) => r.method == 'PUT');
      expect(put.headers['x-mabs-vista'], security);
      expect(put.data['limitadores'], {'login': 8, 'otra': 7});
      expect(put.data['ventanasMinutos'], {'login': 15, 'otra': 10});
      expect(put.data['alertas']['correos'], ['oculto@example.org']);
      expect(put.data['newRelic']['enviarEventosLimite'], true);
      expect(put.data['ipsExcluidas'], ['192.0.2.1']);
    },
  );

  test('Bloquea tiempos ajenos al catálogo, cambios obsoletos y permisos revocados', () async {
    full = true;
    final snapshot = await repository.security(security);
    const change = SecurityChange(
      enabled: true,
      value: 8,
      minutes: 15,
      cooldown: 30,
    );
    const invalid = SecurityChange(
      enabled: true,
      value: 8,
      minutes: 17,
      cooldown: 30,
    );
    await expectLater(
      repository.updateSecurity(security, snapshot, invalid),
      throwsA(GovernanceFailure.invalid),
    );
    revision = '2026-01-02T00:00:00Z';
    await expectLater(
      repository.updateSecurity(security, snapshot, change),
      throwsA(GovernanceFailure.conflict),
    );
    writable = false;
    await expectLater(
      repository.updateSecurity(security, snapshot, change),
      throwsA(GovernanceFailure.denied),
    );
    expect(calls.any((r) => r.method == 'PUT'), isFalse);
  });

  testWidgets(
    'Solo se guarda tras revisar y confirmar la configuración global',
    (tester) async {
      full = true;
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Editar alertas'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '12');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revisar'));
      await tester.pumpAndSettle();
      expect(calls.any((r) => r.method == 'PUT'), isFalse);
      await tester.tap(find.text('Confirmar cambio'));
      await tester.pumpAndSettle();
      final put = calls.singleWhere((r) => r.method == 'PUT');
      expect(put.data['alertas']['umbral'], 12);
      expect(put.data['limitadores']['login'], 5);
    },
  );

  testWidgets('Sin PUT se puede leer sin controles de edición', (tester) async {
    full = true;
    writable = false;
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Editar alertas'), findsNothing);
    expect(find.text('Conectado'), findsOneWidget);
  });

  testWidgets('Seguridad consulta los límites sin mostrar direcciones', (
    tester,
  ) async {
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    expect(find.text('Conectado'), findsOneWidget);
    expect(find.textContaining('oculto@'), findsNothing);
    await tester.tap(find.text('Acceso'));
    await tester.pumpAndSettle();
    expect(find.text('5 / 10 min'), findsOneWidget);
    expect(calls.single.method, 'GET');
    expect(calls.single.headers['x-mabs-frontend-path'], security);
  });

  testWidgets(
    'Auditoría consulta el historial y agrupa invalidaciones del socket',
    (tester) async {
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Consultar historial'));
      await tester.pumpAndSettle();
      expect(find.text('CREAR · PEDIDO'), findsOneWidget);
      expect(calls.last.queryParameters, {'pagina': 1, 'limite': 10});
      events.signals
        ..add(null)
        ..add(null);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(calls.length, 3);
      await tester.pumpWidget(const SizedBox());
      expect(events.signals.hasListener, isFalse);
    },
  );
}
