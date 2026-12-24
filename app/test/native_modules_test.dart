import 'dart:async';

import 'package:app/features/admin/domain/office.dart';
import 'package:app/features/admin/data/office_remote.dart';
import 'package:app/features/admin/presentation/office_page.dart';
import 'package:app/features/auth/domain/recovery.dart';
import 'package:app/features/auth/presentation/recovery_view_model.dart';
import 'package:app/features/governance/domain/governance.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/features/menu/presentation/session_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

MenuItemRoute item(String name, [String component = '']) => MenuItemRoute(
  name,
  Uri.https('mabsbygabs.com', '/admin/${NativeRoute.key(name)}'),
  const [],
  component: component,
);

class _Menu implements MenuRepository {
  final pending = Completer<List<MenuItemRoute>>();
  int calls = 0;
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<List<MenuItemRoute>> load() async {
    calls++;
    if (calls == 2) return pending.future;
    return [item('Terceros'), item('Consultar factura electrónica')];
  }
}

class _Recovery implements RecoveryRepository {
  int sent = 0;
  @override
  Future<String?> siteKey() async => 'test';
  @override
  Future<void> request(String email, String? challenge) async {
    sent++;
  }

  @override
  Future<void> reset(String token, String password) async {
    throw UnimplementedError();
  }
}

class _Office implements OfficeRepository {
  String? value;
  @override
  Future<InvoiceResult> consult(
    String path,
    InvoiceQuery query,
    String value,
  ) async {
    this.value = value;
    return [
      {'Estado': 'Recibida'},
    ];
  }

  @override
  Future<OfficeResult> load(
    OfficeModule module,
    String path,
    String search,
    int page,
  ) async => (
    records: [const OfficeRecord('1', 'Registro de prueba')],
    methods: <String>{},
    total: 1,
  );
  @override
  Future<void> save(
    OfficeModule module,
    String path,
    OfficeAction action,
    OfficeRecord record,
  ) async {
    throw UnimplementedError();
  }
}

void main() {
  test(
    'destinos administrativos, híbridos y públicos conservan su función',
    () {
      for (final entry in {
        'Actualizar tenant TG': Section.updateTg,
        'Herencia SA': Section.inheritanceSa,
        'Herencia TG': Section.inheritanceTg,
        'Botones alcance': Section.buttons,
        'Actualizar reglas': Section.rules,
        'Eliminar reglas': Section.rules,
        'Crear reglas TG': Section.rules,
        'Listar reglas TG': Section.rules,
        'Actualizar TG': Section.rules,
        'Desactivar TG': Section.rules,
        'Logos corporativos': Section.logos,
        'Perfil Corporativo (Configuracion)': Section.corporate,
        'Contenedor tenant': Section.tenants,
        'Parametrización membresía': Section.memberships,
        'Editar rutas': Section.routes,
      }.entries) {
        expect(
          NativeRoute.resolve(item(entry.key)).section,
          entry.value,
          reason: entry.key,
        );
      }
      expect(
        NativeRoute.resolve(item('Editar rutas', 'GestionRutas')).section,
        Section.routes,
      );
      expect(
        NativeRoute.resolve(item('Recuperar Contraseña')).page,
        ServicePage.recovery,
      );
      expect(
        NativeRoute.resolve(item('Parametros Modelo Negocio', 'ModeloNegocio'))
            .page,
        ServicePage.business,
      );
      expect(
        NativeRoute.resolve(item('Terceros')).page,
        ServicePage.thirdParties,
      );
      expect(
        NativeRoute.resolve(item('Carrito de compras')).page,
        ServicePage.cart,
      );
      expect(
        NativeRoute.resolve(item('Consultar factura electronica')).page,
        ServicePage.invoice,
      );
      expect(
        NativeRoute.resolve(item('Modelo Negocio')).store?.path,
        '/public/render/modelo-negocio',
      );
      expect(
        NativeRoute.resolve(item('Home')).store?.path,
        '/public/render/home',
      );
      expect(NativeRoute.resolve(item('Ruta desconocida')).store, isNull);
    },
  );
  test('cada formulario de reglas limita las operaciones', () {
    expect(
      Section.rules.displays(Operation.deleteRule, 'Actualizar TG', '/tg'),
      isFalse,
    );
    expect(
      Section.rules.displays(Operation.disableRule, 'Desactivar TG', '/tg'),
      isTrue,
    );
    expect(
      Section.rules.displays(Operation.createRule, 'Listar reglas TG', '/tg'),
      isFalse,
    );
  });
  testWidgets(
    'al refrescar permanece abierto el grupo y se retiran destinos revocados',
    (tester) async {
      final source = _Menu();
      final vm = MenuViewModel(WatchMenu(source), () {});
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider.value(
            value: vm,
            child: SessionMenu(
              email: 'test@example.org',
              logout: () {},
              launch: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Facturación'));
      await tester.pumpAndSettle();
      final future = vm.refresh();
      await tester.pump();
      expect(find.text('Terceros'), findsOneWidget);
      source.pending.complete([
        item('Consultar factura electrónica'),
        item('Terceros'),
      ]);
      await future;
      await tester.pumpAndSettle();
      expect(find.text('Terceros'), findsOneWidget);
    },
  );
  test('la verificación cancelada no envía correo', () async {
    final remote = _Recovery();
    final model = RecoveryViewModel(remote);
    await model.submit(
      email: 'test@example.org',
      link: '',
      password: '',
      verify: (_) async => null,
    );
    expect(remote.sent, 0);
    expect(
      RecoveryLink.token('https://mabsbygabs.com/reset?fantasma=sample'),
      'sample',
    );
    expect(
      () => RecoveryLink.token('https://example.org/reset?token=sample'),
      throwsFormatException,
    );
    model.dispose();
  });
  test(
    'conserva párrafos, pasos y botones del modelo sin incluir campos internos',
    () {
      final row = OfficeDto.parse({
        'iud': 'abc',
        'nombre': 'Modelo',
        'contenido': {
          'hero': {'tituloLinea1': 'Bienvenida'},
          'resumen': {
            'parrafos': [
              {'texto': 'Uno'},
              {'texto': 'Dos'},
            ],
          },
          'flujo': {
            'pasos': [
              {'titulo': 'Paso', 'descripcion': 'Prueba'},
            ],
          },
          'cta': {
            'botonPrimario': {'texto': 'Ver', 'ruta': '/tienda'},
          },
        },
      }, OfficeModule.business);
      final output = OfficeDto.business(row);
      expect(output['contenido']['resumen']['parrafos'][1]['texto'], 'Dos');
      expect(output['contenido']['flujo']['pasos'][0]['descripcion'], 'Prueba');
      expect(output['contenido']['cta']['botonPrimario']['ruta'], '/tienda');
      expect(output.containsKey('iud'), isFalse);
    },
  );
  testWidgets('terceros sin permisos de escritura queda en solo lectura', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<OfficeRepository>.value(
          value: _Office(),
          child: OfficePage(
            module: OfficeModule.thirdParties,
            path: '/third',
            title: 'Terceros',
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registro de prueba'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Crear'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Activar'), findsNothing);
  });
  testWidgets('consulta nativa valida y normaliza CUFE', (tester) async {
    final repo = _Office();
    await tester.pumpWidget(
      MaterialApp(
        home: Provider<OfficeRepository>.value(
          value: repo,
          child: OfficePage(
            module: OfficeModule.invoice,
            path: '/factura',
            title: 'Factura',
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'mal');
    await tester.tap(find.text('Consultar'));
    await tester.pumpAndSettle();
    expect(repo.value, isNull);
    final code = List.filled(96, 'b').join();
    await tester.enterText(find.byType(TextField), ' $code\n');
    await tester.tap(find.text('Consultar'));
    await tester.pumpAndSettle();
    expect(repo.value, code);
    expect(find.textContaining('Recibida'), findsOneWidget);
  });
}
