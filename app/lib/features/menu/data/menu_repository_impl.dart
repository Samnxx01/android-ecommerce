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
    final rows = catalog
        .whereType<Map>()
        .where(
          (row) =>
              row['estadoRuta'] != false && row['mostrarEnSidebar'] != false,
        )
        .toList();
    final ids = <String, Map>{}, paths = <String, Map>{};
    for (final row in rows) {
      for (final key in _keys(row)) {
        ids[key] = row;
      }
      final path = _path(row['path']);
      if (path != null) paths[path] = row;
    }
    Map? match(Map row) =>
        _keys(row).map((id) => ids[id]).whereType<Map>().firstOrNull ??
        paths[_path(row['path'])];

    final nodes = <Map>[];
    final seen = <Map, Map>{};
    final parents = <Map, Map>{};
    void visit(Map row, [Map? parent]) {
      final allowed = match(row);
      final original = allowed ?? row;
      final node = seen.putIfAbsent(original, () {
        final merged = <dynamic, dynamic>{
          ...?allowed,
          ...row,
          'path': allowed?['path'],
          'component': allowed?['component'] ?? row['component'],
          'padreId':
              _parent(row) ?? (allowed == null ? null : _parent(allowed)),
          'children': <Map>[],
        };
        nodes.add(merged);
        return merged;
      });
      if (parent != null) parents[node] = parent;
      for (final key in ['children', 'hijos']) {
        final children = row[key];
        if (children is List) {
          for (final child in children.whereType<Map>()) {
            visit(child, node);
          }
        }
      }
    }

    if (tree.isNotEmpty) {
      for (final row in tree.whereType<Map>()) {
        visit(row);
      }
    } else {
      for (final row in rows) {
        final layout = row['layout']?.toString().trim().toLowerCase();
        if (row['estadoRuta'] == true &&
            (layout == 'adminlayout' || layout == 'privatelayout')) {
          visit(row);
        }
      }
    }
    // Ancestors absent from the tree are headings only, never new destinations.
    final byId = <String, Map>{};
    for (final entry in seen.entries) {
      for (final key in {..._keys(entry.key), ..._keys(entry.value)}) {
        byId[key] = entry.value;
      }
    }
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      if (parents.containsKey(node)) continue;
      final ref = _parent(node);
      if (ref == null) continue;
      final keys = ref is Map ? _keys(ref) : [ref.toString().trim()];
      var parent = keys.map((key) => byId[key]).whereType<Map>().firstOrNull;
      if (parent == null) {
        final source =
            keys.map((key) => ids[key]).whereType<Map>().firstOrNull ??
            (ref is Map && ref['name'] is String && keys.isNotEmpty
                ? ref
                : null);
        if (source == null) continue;
        parent = {...source, 'path': null, 'children': <Map>[]};
        nodes.add(parent);
        for (final key in _keys(source)) {
          byId[key] = parent;
        }
      }
      parents[node] = parent;
    }
    return parse(_hierarchy(nodes, parents));
  }

  static Iterable<String> _keys(Map row) sync* {
    for (final key in ['_id', 'iud', 'id']) {
      final value = row[key];
      if (value is String && value.trim().isNotEmpty) yield value.trim();
    }
  }

  static dynamic _parent(Map row) =>
      row['padreId'] ?? row['parentId'] ?? row['padre'];

  static List<Map> _hierarchy(List<Map> nodes, Map<Map, Map> parents) {
    final roots = <Map>[];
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
