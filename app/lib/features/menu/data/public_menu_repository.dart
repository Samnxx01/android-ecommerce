import 'package:dio/dio.dart';

import '../domain/menu.dart';

class PublicMenuRepository implements MenuRepository {
  const PublicMenuRepository(this.client);
  final Dio client;
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<List<MenuItemRoute>> load() async {
    try {
      final response = await client.get<dynamic>(
        '/api/seguridad/rutas/listarRutas/public',
      );
      final body = response.data;
      if (body is! Map || body['success'] == false || body['data'] is! List) {
        throw const FormatException();
      }
      return parse(body['data'] as List);
    } on DioException {
      throw const MenuFailure('No se pudieron consultar las vistas públicas.');
    }
  }

  static List<MenuItemRoute> parse(List rows) {
    final routes = <String, MenuItemRoute>{};
    for (final row in rows.whereType<Map>()) {
      final path = row['path'];
      final name = row['name'];
      if (path is! String ||
          name is! String ||
          name.trim().isEmpty ||
          row['estadoRuta'] == false ||
          !RegExp(r'^/[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*/?$').hasMatch(path)) {
        continue;
      }
      final normalized = path.toLowerCase().replaceFirst(RegExp(r'/$'), '');
      if (normalized.endsWith('/login') || normalized.endsWith('/logout')) {
        continue;
      }
      final home = normalized == '/public/render/home';
      final codes = row['accessTypeCodes'] ?? row['accessType'];
      final access = (codes is List ? codes : [?codes])
          .map(
            (e) => (e is Map ? e['accessType'] : e)
                .toString()
                .trim()
                .toUpperCase(),
          )
          .toSet();
      final public = access.contains('PUBLIC');
      final hybrid =
          public && access.any(const {'PRIVATE', 'AUTH', 'ADMIN'}.contains);
      final listed =
          row['mostrarEnNavbarPublico'] == true ||
          row['renderTag'] == 'publico-view';
      final legacy = normalized.startsWith('/public/render/') && access.isEmpty;
      if (!public && !legacy) continue;
      if (!home &&
          (row['mostrarEnNavbarPublico'] == false ||
              (!listed && !legacy) ||
              (row['mostrarEnSidebar'] == true && !hybrid))) {
        continue;
      }
      if ((normalized == '/admin' || normalized.startsWith('/admin/')) &&
          !(listed && hybrid)) {
        continue;
      }
      final item = MenuItemRoute(
        home ? 'Inicio' : name.trim(),
        Uri.https('mabsbygabs.com', path),
        const [],
      );
      routes[normalized] = item;
    }
    final home = routes.remove('/public/render/home');
    return [?home, ...routes.values];
  }
}
