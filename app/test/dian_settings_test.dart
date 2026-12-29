import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/dian/data/dian_settings_remote.dart';
import 'package:app/features/dian/domain/dian_settings.dart';
import 'package:app/features/dian/presentation/dian_settings_page.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const view =
    '/admin/inventory/dian/consultar-factura-electronica/configurar-archivo-dian';
const base = '/api/dian/configuracion';

Map<String, dynamic> config(int version) => {
  'version': version,
  'ambiente': 'HABILITACION',
  'vigenteDesde': '2026-01-01T00:00:00Z',
  'emisor': {
    'nit': '100',
    'dv': '0',
    'razonSocial': 'Empresa demo',
    'responsabilidadesFiscales': ['A', 'B'],
  },
  'certificado': {
    'configurado': true,
    'clave': 'private-test-value',
    'archivo': 'private-test-value',
  },
  'software': {
    'pinConfigurado': true,
    'pin': 'private-test-value',
    'nombre': 'Prueba',
  },
  'resoluciones': [
    {
      'tipoDocumento': 'FACTURA_VENTA',
      'numeroResolucion': 'ABC',
      'rangoDesde': 1,
      'rangoHasta': 100,
      'vigenciaDesde': '2026-01-01',
      'vigenciaHasta': '2026-12-31',
      'claveTecnicaConfigurada': true,
      'claveTecnica': 'private-test-value',
    },
  ],
};

void main() {
  late DianSettingsRemote remote;
  late Dio dio;
  late List<RequestOptions> requests;
  late bool write;
  late int revision;
  setUp(() {
    write = true;
    revision = 1;
    requests = [];
    dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          requests.add(r);
          final data = switch (r.path) {
            '/api/seguridad/rutas/mis-acciones' => {
              'metodos': ['GET', if (write) 'POST'],
            },
            base => config(r.method == 'POST' ? ++revision : revision),
            '$base/alertas' => [
              {
                'numeroResolucion': '123',
                'alertas': [
                  {'mensaje': 'Vence pronto'},
                ],
              },
            ],
            '$base/versiones' => [
              {'version': 1, 'ambiente': 'HABILITACION', 'emisorNit': '100'},
            ],
            '$base/resoluciones/FACTURA_VENTA/validar-numero' => {
              'valido': true,
              'alertas': [],
            },
            _ => throw StateError('Ruta inesperada'),
          };
          h.resolve(
            Response<dynamic>(
              requestOptions: r,
              statusCode: 200,
              data: {'ok': true, 'data': data},
            ),
          );
        },
      ),
    );
    remote = DianSettingsRemote(
      GovernanceRemote(dio, BearerSession()..start('test')),
    );
  });
  tearDown(() => dio.close());

  test('ambas rutas privadas resuelven configuración sin abrir la emisión', () {
    for (final path in [view, '/admin/dian/configuracion']) {
      expect(
        NativeRoute.resolve(
          MenuItemRoute(
            'Configuración DIAN',
            Uri.https('mabsbygabs.com', path),
            [],
          ),
        ).page,
        ServicePage.dianSettings,
      );
      expect(
        NativeRoute.resolve(
          MenuItemRoute(
            'Configuración DIAN',
            Uri.https('example.org', path),
            [],
          ),
        ).page,
        isNull,
      );
    }
  });
  test('un borrador independiente no copia secretos ni cambia la configuración cargada', () async {
    final current = await remote.load(view);
    final draft = current.copy();
    draft.issuer['razonSocial'] = 'Nuevo emisor';
    draft.resolutions.first.fields['rangoHasta'] = '500';
    expect(current.issuer['razonSocial'], 'Empresa demo');
    expect(current.resolutions.first.fields['rangoHasta'], '100');
    final saved = await SaveDianSettings(remote)(view, draft);
    expect(saved.version, 2);
    final post = requests.singleWhere((r) => r.method == 'POST');
    expect(post.headers['x-mabs-vista'], view);
    expect(post.headers['Idempotency-Key'], isNotEmpty);
    expect(post.data.toString(), isNot(contains('private-test-value')));
    expect(post.data['certificado'].containsKey('archivo'), false);
    expect(post.data['software'].containsKey('pin'), false);
    expect(post.data['resoluciones'].first.containsKey('claveTecnica'), false);
    expect(post.data['resoluciones'].first['rangoHasta'], 500);
    expect(post.data['emisor']['responsabilidadesFiscales'], ['A', 'B']);
  });
  test(
    'bloquea versiones desactualizadas y permisos retirados antes de escribir',
    () async {
      final draft = await remote.load(view);
      revision++;
      await expectLater(
        SaveDianSettings(remote)(view, draft),
        throwsA(DianFailure.conflict),
      );
      write = false;
      await expectLater(
        SaveDianSettings(remote)(view, draft),
        throwsA(DianFailure.denied),
      );
      expect(requests.every((r) => r.method == 'GET'), isTrue);
    },
  );
  test(
    'rechaza fechas imposibles y rangos invertidos sin enviar peticiones',
    () {
      final c = decodeSettings(config(1));
      final f = c.resolutions.single.fields;
      f['vigenciaHasta'] = '2026-02-31';
      expect(c.validate, throwsFormatException);
      f['vigenciaHasta'] = '2026-12-31';
      f['rangoDesde'] = '101';
      expect(c.validate, throwsFormatException);
      expect(requests, isEmpty);
    },
  );
  test('alertas, historial y validación solo consultan el servicio de configuración', () async {
    expect((await remote.alerts(view)).single, contains('Vence pronto'));
    expect((await remote.versions(view)).single.nit, '100');
    expect((await remote.check(view, 'FACTURA_VENTA', 42)).valid, isTrue);
    expect(requests.last.data, {'numero': 42});
    await expectLater(
      remote.check(view, '../otro', 42),
      throwsA(DianFailure.invalid),
    );
    expect(requests.length, 3);
  });
  testWidgets('modo de consulta sin controles de escritura', (tester) async {
    write = false;
    await tester.pumpWidget(
      Provider<DianSettingsRepository>.value(
        value: remote,
        child: MaterialApp(
          home: DianSettingsPage(
            view: view,
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Solo lectura'), findsOneWidget);
    expect(find.text('Editar configuración'), findsNothing);
    expect(find.text('Empresa demo'), findsOneWidget);
    expect(find.textContaining('private-test-value'), findsNothing);
  });
}
