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
    // Some private routes have a legacy visibility flag in the flat catalog.
    // Only a matching, active node in this session's tree can restore one.
    final treeOnly = <String, Map>{};
    if (tree.isNotEmpty) {
      for (final row in catalog.whereType<Map>()) {
        if (row['estadoRuta'] != true || row['mostrarEnSidebar'] != false) {
          continue;
        }
        final path = _path(row['path']);
        if (path == null || !path.startsWith('/admin/')) continue;
        for (final id in _keys(row)) {
          treeOnly[id] = row;
        }
      }
    }

    Map? match(Map row) {
      final path = _path(row['path']);
      final byId = _keys(row).map((id) => ids[id]).whereType<Map>().firstOrNull;
      if (byId != null) return byId;
      final byPath = paths[path];
      if (byPath != null) {
        return byPath;
      }
      if (path == null ||
          row['estadoRuta'] == false ||
          row['mostrarEnSidebar'] == false ||
          (row['children'] is! List &&
              row['hijos'] is! List &&
              row['mostrarEnSidebar'] != true)) {
        return null;
      }
      for (final id in _keys(row)) {
        final candidate = treeOnly[id];
        if (candidate != null && _path(candidate['path']) == path) {
          return candidate;
        }
      }
      return null;
    }

    final nodes = <Map>[];
    final seen = <Map, Map>{};
    final parents = <Map, Map>{};
    final visiting = <Map>{};
    void visit(Map row, [Map? parent]) {
      if (!visiting.add(row)) return;
      final allowed = match(row);
      final original = allowed ?? row;
      final node = seen.putIfAbsent(original, () {
        final merged = <dynamic, dynamic>{
          ...?allowed,
          if (allowed?['mostrarEnSidebar'] == false) 'mostrarEnSidebar': true,
          ...row,
          'name': [
            row['name'],
            row['label'],
            allowed?['name'],
          ].whereType<String>().where((s) => s.trim().isNotEmpty).firstOrNull,
          if (allowed?['tipoNodoId'] is Map && row['tipoNodoId'] is! Map)
            'tipoNodoId': allowed!['tipoNodoId'],
          'path': allowed?['esAncestroDeHerencia'] == true
              ? null
              : allowed?['path'],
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
      visiting.remove(row);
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
    // The same destination can arrive both as a root and as a nested grant.
    final emitted = <Uri>{};
    List<MenuItemRoute> unique(List<MenuItemRoute> items) {
      final result = <MenuItemRoute>[];
      for (final item in items) {
        final children = unique(item.children);
        final link = item.uri;
        final destination = link != null && emitted.add(link) ? link : null;
        if (destination != null || children.isNotEmpty) {
          result.add(
            MenuItemRoute(
              item.name,
              destination,
              children,
              component: item.component,
            ),
          );
        }
      }
      return result;
    }

    return unique(parse(_hierarchy(nodes, parents)));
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
  // Some catalogs reuse one code for every level. Prefer the node's name.
  static String? _kind(Map row) {
    const kinds = ['SUITE', 'MODULO', 'FORMULARIO', 'SUBFORMULARIO'];
    final ref = row['tipoNodoId'];
    final type = ref is Map ? ref : const {};
    String? fallback;
    for (final value in [
      type['nombre'],
      type['codigo'],
      row['tipoNodoCodigo'],
      row['tipoNodo'],
    ]) {
      if (value is! String || value.trim().isEmpty) continue;
      final key = value
          .trim()
          .toUpperCase()
          .replaceAll('Ó', 'O')
          .replaceAll(RegExp('[ _-]'), '');
      if (kinds.contains(key)) return key;
      fallback ??= key;
    }
    final level = int.tryParse('${type['order']}') ?? 0;
    return level > 0 && level <= kinds.length ? kinds[level - 1] : fallback;
  }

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
      final raw = row['children'] ?? row['hijos'];
      final children = raw is List
          ? parse(raw, allowed: allowed)
          : <MenuItemRoute>[];
      if (row['mostrarEnSidebar'] == false) {
        result.addAll(children);
        continue;
      }
      final code = _kind(row);
      final container =
          children.isNotEmpty &&
          code != null &&
          code != 'FORMULARIO' &&
          code != 'SUBFORMULARIO';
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
          !link.pathSegments.any(
            (part) =>
                part.startsWith(':') ||
                part == '*' ||
                part == '..' ||
                part == '.' ||
                part.contains('\\'),
          );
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
