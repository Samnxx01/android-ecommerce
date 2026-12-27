import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/features/menu/presentation/session_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _links = {
  '/admin/parametros/dashboard-admin': 'Dashboard-admin',
  '/admin/parametros/paletas-de-colores-web': 'Paletas de colores web',
  '/admin/inventory/ventas-productos/pedidos-car': 'Pedidos Car',
  '/admin/inventory/contable/reglas-contables': 'Reglas Contables',
  '/admin/inventory/dian/consultar-factura-electronica':
      'Consultar factura electrónica',
  '/admin/inventory/dian/configuracion-dian': 'Configuración DIAN',
  '/admin/multi-nivel/parametros-referidos/dashboard-referidos':
      'Dashboard de Referidos',
  '/admin/multi-nivel/parametros-referidos/configuracion-arbol':
      'Configuración Árbol',
  '/admin/bd/parametrizacion/contenedor-tenant': 'Contenedor tenant',
  '/admin/dinamic/rutas/administracion-accesos/editar-rutas': 'Editar rutas',
};

Map<String, dynamic> _form(int index, [List<Map> children = const []]) => {
  'name': _links.values.elementAt(index),
  '_id': 'f$index',
  'tipoNodo': 'FORMULARIO',
  'path': _links.keys.elementAt(index),
  'children': children,
};
Map<String, dynamic> _group(String name, List<Map> children) => {
  'name': name,
  'tipoNodo': 'MODULO',
  'children': children,
};

List<MenuItemRoute> _load() {
  final tree = [
    _group('Vistas Privadas', [
      _group('Parámetros', [_form(0), _form(1)]),
    ]),
    _group('Inventario', [
      _group('Ventas productos', [_form(2)]),
      _group('Contable', [_form(3)]),
      _group('DIAN', [
        _form(4, [_form(5)]),
      ]),
    ]),
    _group('Multi Nivel', [
      _group('Parámetros referidos', [
        _form(6, [_form(7)]),
      ]),
    ]),
    _group('BD conexión', [_form(8)]),
    _group('Rutas Dinámicas', [_form(9)]),
  ];
  return NativeRoute.groupLoose(
    MenuDto.authorized(tree, [
      for (var i = 0; i < _links.length; i++)
        {
          'iud': 'f$i',
          'path': _links.keys.elementAt(i),
          'layout': 'AdminLayout',
          'estadoRuta': true,
          'mostrarEnSidebar': false,
        },
      {
        'iud': 'extra',
        'path': '/admin/inventory/extra',
        'estadoRuta': true,
        'name': 'Sin asignar',
      },
    ]),
  );
}

class _Menu implements MenuRepository {
  @override
  Future<List<MenuItemRoute>> load() async => _load();
  @override
  Stream<void> get changes => const Stream.empty();
}

void main() {
  test('Conserva las ramas web, formularios con hijos y solo destinos presentes en la sesión', () {
    final menu = _load();
    expect(menu.map((n) => n.name), [
      'Vistas Privadas',
      'Inventario',
      'Multi Nivel',
      'BD conexión',
      'Rutas Dinámicas',
    ]);
    expect(
      MenuItemRoute.destinations(menu).map((n) => n.uri!.path),
      orderedEquals(_links.keys),
    );
    final dashboard = menu[2].children.single.children.single;
    expect(dashboard.uri, isNotNull);
    expect(dashboard.children.single.name, 'Configuración Árbol');
  });
  test('No recupera rutas ocultas, inactivas ni de otro identificador', () {
    final row = {..._form(0), 'estadoRuta': true, 'mostrarEnSidebar': false};
    for (final node in [
      {..._form(0), 'mostrarEnSidebar': false},
      {..._form(0), 'estadoRuta': false},
      {..._form(0), '_id': 'otro'},
      {..._form(0), 'path': '/admin/otro'},
    ]) {
      expect(MenuDto.authorized([node], [row]), isEmpty);
    }
    expect(MenuDto.authorized([], [row]), isEmpty);
  });
  testWidgets('Filtrar sin tildes muestra la rama y abre el enlace asignado', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider(
          create: (_) => MenuViewModel(WatchMenu(_Menu()), () {}),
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
    await tester.enterText(find.byType(TextField), 'configuracion arbol');
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Multi Nivel › Parámetros referidos › Dashboard de Referidos',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Configuración Árbol'));
    await tester.pumpAndSettle();
    expect(opened?.path, _links.keys.elementAt(7));
  });
}
