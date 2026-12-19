import 'package:dio/dio.dart';
import 'package:app/core/network/bearer_session.dart';

import '../domain/menu.dart';

class MenuRemote {
  MenuRemote(this.client, this.session);
  final Dio client;
  final BearerSession session;
  Future<List<dynamic>> _get(String suffix) async {
    try {
      final response = await client.get<dynamic>(
        '/api/seguridad/rutas/listarRutas/$suffix',
        options: session.options,
      );
      final body = response.data;
      if (body is! Map ||
          body['success'] == false ||
          body['ok'] == false ||
          body['data'] is! List) {
        throw const MenuFailure(
          'El servidor no devolvió una lista de rutas válida.',
        );
      }
      return body['data'] as List;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) throw SessionExpired();
      throw MenuFailure(switch (status) {
        403 => 'Tu cuenta no tiene permiso para consultar el menú (403).',
        null => 'No se pudo conectar al servidor. Revisa tu conexión.',
        _ => 'No se pudo consultar el menú (HTTP $status).',
      });
    }
  }

  Future<List<MenuItemRoute>> fetch() async {
    final lists = await Future.wait([_get('arbol/admin'), _get('admin')]);
    final items = MenuDto.authorized(lists.first, lists.last);
    if (items.isEmpty && lists.last.isNotEmpty) {
      throw const MenuFailure(
        'El catálogo recibido no contiene rutas administrativas visibles. Revisa los permisos y la configuración del menú.',
      );
    }
    return items;
  }
}

abstract final class MenuDto {
  static String? _path(dynamic raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.hasScheme ||
        uri.hasAuthority ||
        uri.path.isEmpty ||
        uri.path.startsWith('//')) {
      return null;
    }
    final segments = uri.path
        .split('/')
        .where((s) => s.isNotEmpty)
        .map((s) => s.toLowerCase() == 'gobernaza' ? 'gobernanza' : s);
    return uri.replace(path: '/${segments.join('/')}').toString();
  }

  static List<MenuItemRoute> authorized(
    List<dynamic> tree,
    List<dynamic> catalog,
  ) {
    final ids = <String, Map>{}, paths = <String, Map>{};
    for (final row in catalog.whereType<Map>()) {
      if (row['estadoRuta'] == false || row['mostrarEnSidebar'] == false) {
        continue;
      }
      for (final key in ['_id', 'iud']) {
        final id = row[key]?.toString().trim();
        if (id != null && id.isNotEmpty) ids[id] = row;
      }
      final path = _path(row['path']);
      if (path != null) paths[path] = row;
    }
    final nested = tree.whereType<Map>().any(
      (row) => row['children'] is List && (row['children'] as List).isNotEmpty,
    );
    Map bindRow(Map row) {
      final match =
          ids[row['_id']?.toString().trim()] ??
          ids[row['iud']?.toString().trim()] ??
          paths[_path(row['path'])];
      final children = row['children'];
      return {
        ...row,
        'path': match == null ? null : match['path'] ?? row['path'],
        'component': match?['component'] ?? row['component'],
        if (children is List)
          'children': children.whereType<Map>().map(bindRow).toList(),
      };
    }

    final source = nested ? tree : _hierarchy(tree.whereType<Map>());
    final menu = parse(source.whereType<Map>().map(bindRow).toList());
    if (menu.isNotEmpty) return menu;
    final visible = catalog.whereType<Map>().where((row) {
      if (row['mostrarEnSidebar'] == false) return false;
      final layout = row['layout']?.toString().trim().toLowerCase();
      return row['estadoRuta'] == true &&
          (layout == 'adminlayout' || layout == 'privatelayout');
    });
    return parse(_hierarchy(visible));
  }

  // Some responses carry parent references instead of nested children.
  static List<Map> _hierarchy(Iterable<Map> rows) {
    final nodes = [
      for (final row in rows) {...row, 'children': <Map>[]},
    ];
    final byId = <String, Map>{};
    Iterable<String> keysOf(Map row) sync* {
      for (final key in ['_id', 'iud']) {
        final value = row[key]?.toString().trim();
        if (value != null && value.isNotEmpty) yield value;
      }
    }

    for (final node in nodes) {
      for (final id in keysOf(node)) {
        byId[id] = node;
      }
    }
    final roots = <Map>[];
    final parents = <Map, Map>{};
    for (final node in nodes) {
      final ref = node['padreId'];
      final Iterable<String?> ids = ref is Map
          ? keysOf(ref)
          : [ref?.toString().trim()];
      final parent = ids.map((id) => byId[id]).whereType<Map>().firstOrNull;
      if (parent != null) parents[node] = parent;
    }
    final cyclic = <Map>{};
    final checked = <Map>{};
    for (final node in nodes) {
      final branch = <Map>{};
      Map? current = node;
      while (current != null && !checked.contains(current)) {
        if (!branch.add(current)) {
          cyclic.addAll(branch.skipWhile((entry) => entry != current));
          break;
        }
        current = parents[current];
      }
      checked.addAll(branch);
    }
    for (final node in nodes) {
      final parent = parents[node];
      if (cyclic.contains(node)) continue;
      if (parent == null || cyclic.contains(parent)) {
        roots.add(node);
      } else {
        (parent['children'] as List<Map>).add(node);
      }
    }
    return roots;
  }

  static List<MenuItemRoute> parse(
    List<dynamic> rows, {
    bool Function(Map)? allowed,
  }) => _MenuParser.parse(rows, allowed: allowed);
}

class MenuRepositoryImpl implements MenuRepository {
  MenuRepositoryImpl(this.remote, this.changes);
  final MenuRemote remote;
  @override
  final Stream<void> changes;
  @override
  Future<List<MenuItemRoute>> load() async => remote.fetch();
}

abstract final class _MenuParser {
  static List<MenuItemRoute> parse(
    List<dynamic> rows, {
    bool Function(Map)? allowed,
  }) {
    final result = <MenuItemRoute>[];
    num order(Map row) => num.tryParse('${row['order']}') ?? 0;
    final sorted = rows.whereType<Map>().indexed.toList()
      ..sort((a, b) {
        final diff = order(a.$2).compareTo(order(b.$2));
        return diff == 0 ? a.$1.compareTo(b.$1) : diff;
      });
    for (final (_, row) in sorted) {
      if (row['estadoRuta'] == false) continue;
      final raw = row['children'];
      final children = raw is List
          ? parse(raw, allowed: allowed)
          : <MenuItemRoute>[];
      if (row['mostrarEnSidebar'] == false) {
        result.addAll(children);
        continue;
      }
      final type = row['tipoNodoId'];
      final code = (type is Map ? type['codigo'] : null) ?? row['tipoNodo'];
      final container =
          children.isNotEmpty &&
          code != null &&
          code.toString().trim().toUpperCase() != 'FORMULARIO';
      final path = !container && (allowed == null || allowed(row))
          ? MenuDto._path(row['path'])
          : null;
      final link = path is String ? Uri.tryParse(path.trim()) : null;
      final valid =
          link != null &&
          !link.hasScheme &&
          !link.hasAuthority &&
          link.path.isNotEmpty &&
          !link.path.startsWith('//') &&
          !link.pathSegments.any((part) => part.startsWith(':') || part == '*');
      final name = row['name'];
      if (name is! String || name.trim().isEmpty) {
        result.addAll(children);
      } else if (valid || children.isNotEmpty) {
        result.add(
          MenuItemRoute(
            name.trim(),
            valid
                ? Uri.parse('https://mabsbygabs.com/').resolveUri(link)
                : null,
            children,
            component: row['component'] is String
                ? (row['component'] as String).trim()
                : '',
          ),
        );
      }
    }
    return result;
  }
}
