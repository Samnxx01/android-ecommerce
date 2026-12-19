import 'package:app/features/auth/data/remote_login_logo.dart';
import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rebuilds ordered nested nodes using both parent ID formats', () {
    const base = {'layout': 'AdminLayout', 'estadoRuta': true};
    final catalog = [
      {
        ...base,
        'name': 'B',
        'path': '/b',
        'padreId': {'iud': 'alias'},
        'order': 2,
      },
      {
        ...base,
        'name': 'Grupo',
        '_id': 'g',
        'tipoNodoId': {'codigo': 'GRUPO'},
        'path': '/grupo',
      },
      {...base, 'name': 'Carpeta', '_id': 'c', 'iud': 'alias', 'padreId': 'g'},
      {
        ...base,
        'name': 'A',
        'path': '/a',
        'padreId': {'_id': 'c'},
        'order': 1,
      },
      {
        ...base,
        'name': 'Oculto',
        'path': '/x',
        'padreId': 'c',
        'mostrarEnSidebar': false,
      },
      {
        ...base,
        'name': 'Ciclo',
        '_id': 'loop',
        'padreId': 'loop',
        'path': '/loop',
      },
    ];
    for (final tree in [[], catalog]) {
      final root = MenuDto.authorized(tree, catalog).single;
      expect(root.name, 'Grupo');
      expect(root.uri, isNull);
      final folder = root.children.single;
      expect(folder.name, 'Carpeta');
      expect(folder.children.map((child) => child.name), ['A', 'B']);
    }
  });

  test('matches normalized legacy admin routes', () {
    final menu = MenuDto.authorized(
      [
        {'name': 'Panel', 'path': 'admin/gobernaza//panel/'},
      ],
      [
        {'path': '/admin/gobernanza/panel'},
      ],
    );
    expect(menu.single.uri?.path, '/admin/gobernanza/panel');
  });

  test('empty tree uses only active visible private entries', () {
    final row = {
      'name': 'Ventas',
      'path': '/admin/ventas',
      'layout': 'PrivateLayout',
      'estadoRuta': true,
    };
    final menu = MenuDto.authorized([], [
      row,
      {...row, 'estadoRuta': false},
      {...row, 'mostrarEnSidebar': false},
      {...row, 'layout': 'PublicLayout'},
    ]);
    expect(menu.single.name, 'Ventas');
    expect(MenuDto.authorized([row], []), isEmpty);
  });

  test('login reads current public logo and respects deactivation', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
    addTearDown(() => dio.close());
    final logo = <String, dynamic>{'dataUrl': 'data:image/png;base64,AQID'};
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) {
          handler.resolve(
            Response(requestOptions: r, data: {'ok': true, 'logo': logo}),
          );
        },
      ),
    );
    final source = RemoteLoginLogo(dio);
    expect(await source.load(), [1, 2, 3]);
    logo['estadoActivo'] = false;
    expect(await source.load(), isNull);
  });
}
