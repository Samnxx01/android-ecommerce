import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/routes.dart';

class RoutesRemote implements RoutesRepository {
  const RoutesRemote(this.api);
  final GovernanceRemote api;
  static const base = '/api/seguridad/rutas';
  static const options = {
    'tipoNodoId': '$base/tipos-nodo',
    'accessType': '$base/listarTiposRutas/admin',
    'acciones': '$base/acciones',
    'allowedRoles': '/api/seguridad/roles/admin',
  };
  String _value(dynamic v) =>
      v is String || v is num ? v.toString().trim() : '';
  String _ref(dynamic v) =>
      v is Map ? _value(v['_id'] ?? v['iud'] ?? v['id']) : _value(v);
  List<Map> _list(dynamic v) {
    final data = v is Map ? v['data'] ?? v['roles'] ?? v['rutas'] : v;
    if (data is! List) throw GovernanceFailure.invalid;
    return data.whereType<Map>().toList();
  }

  String _path(String id) {
    if (id.isEmpty || id == '.' || id == '..') throw GovernanceFailure.invalid;
    return Uri.encodeComponent(id);
  }

  RouteEntry _entry(Map r) {
    final mode = _value(r['accionBajaPermitida']).toUpperCase();
    Set<String> ids(dynamic value) => (value is List ? value : [value])
        .map(_ref)
        .where((s) => s.isNotEmpty)
        .toSet();
    return RouteEntry(
      _ref(r),
      {
        for (final key in [
          'name',
          'component',
          'layout',
          'path',
          'icon',
          'tipoNodo',
        ])
          key: _value(r[key]),
        'order': _value(r['order'] ?? 0),
        'padreId': _ref(r['padreId'] ?? r['parentId']),
        'tipoNodoId': _ref(r['tipoNodoId']),
        'isActive': ((r['estadoRuta'] ?? r['isActive']) == true).toString(),
        for (final key in [
          'mostrarEnSidebar',
          'mostrarEnNavbarPublico',
          'mostrarEnMenuUsuario',
        ])
          key: (r[key] == true).toString(),
      },
      aliases: ids([r['_id'], r['iud'], r['id']]),
      grants: {
        for (final k in ['acciones', 'accessType', 'allowedRoles'])
          k: ids(r[k]),
      },
      restrictions: {
        if (r['puedeEditar'] == false) RouteCommand.edit,
        if (r['puedeCambiarEstado'] == false) ...[
          RouteCommand.enable,
          RouteCommand.disable,
        ],
        if (r['puedeGestionarBaja'] == false || mode != 'DESACTIVAR')
          RouteCommand.retire,
        if (r['puedeGestionarBaja'] == false ||
            mode != 'ELIMINAR' && mode.isNotEmpty)
          RouteCommand.remove,
      },
    );
  }

  @override
  Future<RouteCatalog> list(String view) async {
    final raw = await api.requestPath(view, '$base/listarRutas/admin');
    return RouteCatalog(
      _list(raw).map(_entry).toList(),
      await api.methodsFor(view),
    );
  }

  @override
  Future<RouteForm> form(String view, RouteEntry? row) async {
    RouteEntry detail = const RouteEntry('', {
      'layout': 'AdminLayout',
      'order': '0',
      'isActive': 'false',
      'mostrarEnSidebar': 'true',
      'icon': 'fa-solid fa-route',
    });
    if (row != null) {
      final raw = await api.requestPath(
        view,
        '$base/listar/especifico/${_path(row.id)}',
      );
      if (raw is! Map || raw['data'] is! Map) throw GovernanceFailure.invalid;
      final current = _entry(raw['data']);
      if (!row.matches(current.id) && !current.matches(row.id)) {
        throw GovernanceFailure.conflict;
      }
      if (current.restrictions.contains(RouteCommand.edit)) {
        throw GovernanceFailure.denied;
      }
      detail = current;
    }
    final choices = <String, Map<String, String>>{};
    await Future.wait(
      options.entries.map((option) async {
        try {
          final values = _list(await api.requestPath(view, option.value));
          choices[option.key] = {
            for (final r in values)
              if (_ref(r).isNotEmpty &&
                  r['estado'] != false &&
                  r['estadoAcces'] != false &&
                  r['estadoAccion'] != false)
                _ref(r): [
                  _value(
                    r['nombre'] ??
                        r['name'] ??
                        r['nombreRol'] ??
                        r['rol'] ??
                        r['accessType'] ??
                        r['method'] ??
                        r['codigo'] ??
                        _ref(r),
                  ),
                  _value(r['etiquetas'] ?? r['layout'] ?? r['path']),
                ].where((s) => s.isNotEmpty).join(' · '),
          };
        } on GovernanceFailure catch (e) {
          if (e == GovernanceFailure.unauthorized) rethrow;
        }
      }),
    );
    return RouteForm(detail, choices);
  }

  @override
  Future<void> apply(String view, RouteChange change) async {
    final cmd = change.command;
    final id = cmd == RouteCommand.create ? '' : _path(change.row!.id);
    final suffix = switch (cmd) {
      RouteCommand.create => 'permisos',
      RouteCommand.edit => 'modificar/$id',
      RouteCommand.enable || RouteCommand.disable => 'modificar/estados/$id',
      RouteCommand.retire || RouteCommand.remove => 'inactivo/sistema/$id',
    };
    final body = <String, dynamic>{};
    switch (cmd) {
      case RouteCommand.enable:
      case RouteCommand.disable:
        body['isActive'] = cmd == RouteCommand.enable;
      case RouteCommand.retire:
      case RouteCommand.remove:
        body['accion'] = cmd == RouteCommand.remove ? 'ELIMINAR' : 'DESACTIVAR';
      case RouteCommand.create:
      case RouteCommand.edit:
        for (final e in change.fields.entries) {
          body[e.key] = switch (e.key) {
            'name' ||
            'path' ||
            'component' ||
            'layout' ||
            'icon' ||
            'tipoNodoId' => e.value,
            'padreId' => e.value.isEmpty ? null : e.value,
            'order' => int.parse(e.value),
            'mostrarEnSidebar' ||
            'mostrarEnNavbarPublico' ||
            'mostrarEnMenuUsuario' => e.value == 'true',
            'isActive' when cmd == RouteCommand.create => e.value == 'true',
            _ => throw GovernanceFailure.invalid,
          };
        }
        for (final e in change.grants.entries) {
          if (!const {
            'accessType',
            'allowedRoles',
            'acciones',
          }.contains(e.key)) {
            throw GovernanceFailure.invalid;
          }
          if (cmd == RouteCommand.create &&
              e.value.isEmpty &&
              e.key != 'allowedRoles') {
            continue;
          }
          body[e.key] = e.key == 'accessType' && e.value.length == 1
              ? e.value.single
              : e.value.toList();
        }
    }
    await api.requestPath(
      view,
      '$base/$suffix',
      method: cmd.method,
      body: body,
    );
  }
}
