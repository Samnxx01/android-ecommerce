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

  test('restores missing parent nodes without granting additional links', () {
    final menu = MenuDto.authorized(
      [
        {'name': 'Usuarios', 'path': '/admin/usuarios'},
        {'name': 'Oculto', 'path': '/admin/oculto'},
      ],
      [
        {'name': 'Gobernanza', '_id': 'root', 'path': '/admin'},
        {'name': 'Tenant', '_id': 'branch', 'iud': 'alias', 'parentId': 'root'},
        {
          'name': 'Usuarios',
          'path': '/admin/usuarios',
          'padreId': {'iud': 'alias'},
        },
      ],
    );
    expect(menu.single.name, 'Gobernanza');
    expect(menu.single.uri, isNull);
    final group = menu.single.children.single;
    expect(group.name, 'Tenant');
    expect(group.children.single.uri?.path, '/admin/usuarios');
  });

  test('keeps explicit nested routes even when catalog is flat', () {
    final menu = MenuDto.authorized(
      [
        {
          'name': 'Vistas privadas',
          'hijos': [
            {
              'name': 'Configuración',
              'children': [
                {'name': 'Logos', 'path': '/admin/logos'},
              ],
            },
          ],
        },
      ],
      [
        {'path': '/admin/logos'},
      ],
    );
    expect(menu.single.children.single.children.single.name, 'Logos');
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

  test(
    'resolves the configured background and honors disabled branding',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
      addTearDown(() => dio.close());
      final bg = <String, dynamic>{'imageUrl': '/media/login.png'};
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'branding': {
                    'widgets': {'loginBackground': bg},
                  },
                },
              ),
            );
          },
        ),
      );
      final source = RemoteLoginLogo(dio);
      expect(
        (await source.background()).toString(),
        'https://example.org/media/login.png',
      );
      bg['imageUrl'] = 'https://api.mabsbygabs.com/api/front/imgFondo/ver/id';
      expect(
        (await source.background()).toString(),
        'https://example.org/api/front/imgFondo/ver/id',
      );
      expect(await source.background(loading: true), isNull);
      bg['enabled'] = false;
      expect(await source.background(), isNull);
      bg
        ..['enabled'] = true
        ..['imageUrl'] = 'http://example.org/insecure.jpg';
      expect(await source.background(), isNull);
    },
  );

  test('reuses only successful logo downloads', () async {
    final client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    addTearDown(() => client.close());
    int requests = 0;
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests++;
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'logo': requests == 1
                    ? {}
                    : {'dataUrl': 'data:image/png;base64,AQID'},
              },
            ),
          );
        },
      ),
    );
    final source = RemoteLoginLogo(
      client,
      cacheDuration: const Duration(minutes: 5),
    );
    expect(await source.load(), isNull);
    await Future.wait([source.load(), source.load()]);
    expect(await source.load(), [1, 2, 3]);
    expect(requests, 2);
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
