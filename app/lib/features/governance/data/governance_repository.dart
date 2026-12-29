import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/bearer_session.dart';
import '../domain/governance.dart';
import 'governance_dto.dart';

class GovernanceRemote {
  const GovernanceRemote(this.client, this.session);
  final Dio client;
  final BearerSession session;

  Future<dynamic> request(
    Selection scope,
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? rule,
  }) => requestPath(
    scope.path,
    endpoint,
    method: method,
    query: query,
    body: body,
    rule: rule,
  );

  Future<Set<String>> methodsFor(String view) async {
    try {
      final result = await requestPath(
        view,
        '/api/seguridad/rutas/mis-acciones',
        query: {'paths': view},
      );
      if (result is Map) {
        final data = result['data'] ?? result;
        final methods = data is Map ? data['metodos'] : null;
        if (methods is List) {
          return methods
              .whereType<String>()
              .map((e) => e.toUpperCase())
              .toSet();
        }
      }
    } on GovernanceFailure catch (e) {
      if (e == GovernanceFailure.unauthorized) rethrow;
    }
    return {};
  }

  Future<dynamic> requestPath(
    String viewPath,
    String endpoint, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? rule,
    String? idempotencyKey,
  }) async {
    final options = session.options;
    options.method = method;
    options.headers!.addAll({
      'x-mabs-vista': viewPath,
      'x-mabs-frontend-path': viewPath,
      'x-regla-id': ?rule,
      'Idempotency-Key': ?idempotencyKey,
    });
    try {
      final response = await client.request<dynamic>(
        endpoint,
        options: options,
        queryParameters: query,
        data: body,
      );
      final result = response.data;
      if (response.statusCode == 204 && method != 'GET') return {};
      if (result is Map &&
          (result['ok'] == false || result['success'] == false)) {
        throw GovernanceFailure.invalid;
      }
      if (result is! List && result is! Map) throw GovernanceFailure.invalid;
      return result;
    } on DioException catch (e) {
      throw switch (e.response?.statusCode) {
        401 => GovernanceFailure.unauthorized,
        403 => GovernanceFailure.denied,
        400 || 422 => GovernanceFailure.invalid,
        409 => GovernanceFailure.conflict,
        _ => GovernanceFailure.unavailable,
      };
    }
  }
}

class GovernanceRepositoryImpl implements GovernanceRepository {
  const GovernanceRepositoryImpl(this.remote);
  final GovernanceRemote remote;
  static const _tenant = '/api/config/tenant';
  static const _tg = '$_tenant/global/reglas';
  static const _inheritance =
      '/api/config/permisos/creacion/admin/tenant/global';
  static const _global = '/api/config/permisos/herencia-global';
  static const _affiliates = '/api/config/marco-permisos-afiliado';
  static const _sa = '$_tenant/tipo/dios/sa/scope/jerarquia';
  static const _tenants = '$_tenant/tipo/listar/globales/contexto/roles';
  static const _globalForms = '/api/config/global/creacion/usu/tenant/global';
  static const _selects = '$_globalForms/selects';
  static const _brand = '/api/config/parametrizacion';
  static const _logos = '$_brand/listar/logos/coporativa';
  static const _routes = '/api/seguridad/rutas/listarRutas/admin';

  String _segment(String id) {
    if (id.isEmpty || id == '.' || id == '..') throw GovernanceFailure.invalid;
    return Uri.encodeComponent(id);
  }

  @override
  Future<List<Choice>> tenants(Selection selection) async {
    final path = switch (selection.section) {
      Section.rulesSa || Section.inheritanceSa => _sa,
      Section.affiliates => '$_affiliates/roles',
      Section.globalAssignment => '$_global/tenants',
      Section.inheritanceTg => _tenants,
      Section.rules => '$_tg/tenants',
      _ => throw GovernanceFailure.invalid,
    };
    final raw = await remote.request(selection, path);
    return GovernanceDto.choices(
      GovernanceDto.rows(raw, const ['tenants', 'tenantGlobales', 'roles']),
    );
  }

  @override
  Future<Panel> read(Selection selection) async {
    final panel = await _read(selection);
    if (selection.section != Section.rules &&
        !panel.rows.any((r) => r.actions.isNotEmpty)) {
      return panel;
    }
    final methods = <String>{};
    try {
      final res = await remote.request(
        selection,
        '/api/seguridad/rutas/mis-acciones',
        query: {'paths': selection.path},
      );
      final values = GovernanceDto.data(res)['metodos'];
      if (values is List) {
        methods.addAll(values.whereType<String>().map((m) => m.toUpperCase()));
      }
    } on GovernanceFailure {
      // A failed permission lookup must not expose editing controls.
      return panel;
    }
    String method(Operation action) => switch (action) {
      Operation.createRule => 'POST',
      Operation.assign =>
        selection.section == Section.globalAssignment ||
                selection.section == Section.affiliates
            ? 'POST'
            : 'PUT',
      Operation.disableRule ||
      Operation.deleteRule ||
      Operation.revoke ||
      Operation.deleteSa => 'DELETE',
      Operation.enableSa || Operation.disableSa => 'PATCH',
      _ => 'PUT',
    };
    return Panel(
      panel.rows,
      views: panel.views,
      methods: panel.methods,
      options: panel.options,
      targets: panel.targets,
      allowed: Operation.values
          .where((action) => methods.contains(method(action)))
          .toSet(),
    );
  }

  Future<Panel> _read(Selection selection) async {
    final section = selection.section;
    final tenant = selection.tenant;
    if (section.scoped && tenant.isEmpty) throw GovernanceFailure.invalid;
    Future<dynamic> get(String url, [Map<String, dynamic>? query]) =>
        remote.request(selection, url, query: query);
    final query = {'tenantGlobal': tenant};
    switch (section) {
      case Section.inheritanceSa:
      case Section.inheritanceTg:
        final sa = section == Section.inheritanceSa;
        final list = GovernanceDto.rows(
          await get(_inheritance, {
            if (sa) 'tenantSuperTenant': tenant else 'tenantGlobal': tenant,
            'incluirSuperAdmin': sa,
            'soloActivos': true,
          }),
          const ['herencias'],
        );
        final filtered = list.where((row) {
          final global = GovernanceDto.id(row['tenantGlobal']);
          final parent = GovernanceDto.id(row['tenantSuperTenant']);
          return sa
              ? global.isEmpty && (parent.isEmpty || parent == tenant)
              : global == tenant;
        }).toList();
        // Only offer choices inside the actor's visible scope.
        final catalog = <String, dynamic>{};
        if (filtered.isNotEmpty) {
          try {
            final options = await Future.wait([get(_routes), get(_selects)]);
            catalog['vistas'] = GovernanceDto.rows(options.first);
            catalog['acciones'] = GovernanceDto.data(options.last)['acciones'];
          } on GovernanceFailure catch (e) {
            if (e != GovernanceFailure.denied) rethrow;
          }
        }
        return GovernanceDto.permissions(section, filtered, catalog);
      case Section.affiliates:
        final results = await Future.wait([
          get('$_affiliates/activo', {
            'bootstrap': false,
            'rolCorporativoId': tenant,
          }),
          get(_routes),
          get('$_affiliates/catalogo'),
        ]);
        final current = GovernanceDto.data(results.first);
        final role = GovernanceDto.id(current['rolCorporativoId']);
        if (role.isNotEmpty && role != tenant) throw GovernanceFailure.denied;
        return GovernanceDto.permissions(section, [], {
          'marco': current['marco'],
          'vistas': GovernanceDto.rows(results[1]),
          'acciones': GovernanceDto.rows(results.last, const [
            'acciones',
          ]).where((a) => a['estadoAccion'] != false).toList(),
        });
      case Section.globalAssignment:
        return GovernanceDto.permissions(
          section,
          [],
          GovernanceDto.data(await get('$_global/catalogo', query)),
        );
      case Section.rules:
        final values = await Future.wait([
          get('$_tenant/global/listar/reglas', query),
          get('$_tg/catalogo', query),
        ]);
        return GovernanceDto.permissions(
          section,
          GovernanceDto.rows(values.first, const ['reglas']),
          GovernanceDto.data(values.last),
        );
      case Section.rulesSa:
        final scope = GovernanceDto.rows(await get(_sa), const [
          'tenants',
        ]).where((r) => GovernanceDto.id(r) == tenant).firstOrNull;
        if (scope == null) throw GovernanceFailure.denied;
        final path = 'dios/reglas/jerarquia/roles/${_segment(tenant)}';
        final active = GovernanceDto.rows(
          await get('$_tenant/tipo/listar/$path'),
          const ['reglas'],
        );
        final canEdit = scope['puedeManipularDios'] == true;
        final inactive = canEdit
            ? GovernanceDto.rows(
                await get('$_tenant/tipo/listar/desactivadas/$path'),
                const ['reglas'],
              )
            : <Map>[];
        return GovernanceDto.permissions(section, [
          for (final row in active) {...row, 'puedeManipularDios': canEdit},
          for (final row in inactive)
            {...row, 'estado': false, 'puedeManipularDios': canEdit},
        ], {});
      case Section.updateTg:
        final catalog = GovernanceDto.data(await get(_selects));
        final targets = GovernanceDto.globalTargets(catalog);
        final selected = tenant.isEmpty && targets.length == 1
            ? targets.single
            : targets.where((t) => t.id == tenant).firstOrNull;
        if (selected == null) {
          if (tenant.isNotEmpty) throw GovernanceFailure.denied;
          return Panel(const [], targets: targets);
        }
        final detail = GovernanceDto.data(
          await get('$_globalForms/${_segment(selected.id)}/formulario'),
        );
        return GovernanceDto.globalForm(catalog, targets, selected, detail);
      case Section.tenants:
        final list = GovernanceDto.rows(await get(_tenants));
        final options = <String, List<Choice>>{};
        if (list.isNotEmpty) {
          try {
            final data = GovernanceDto.data(await get(_selects));
            for (final key in const {
              'tipo_tenant': 'tiposTenant',
              'rolesMabs': 'rolesMabs',
              'apisDominios': 'dominios',
            }.entries) {
              final choices = GovernanceDto.choices(data[key.value]);
              if (choices.isNotEmpty) options[key.key] = choices;
            }
          } on GovernanceFailure catch (e) {
            if (e != GovernanceFailure.denied) rethrow;
          }
        }
        return GovernanceDto.list(section, list, options: options);
      case Section.catalog:
        return GovernanceDto.catalog(
          GovernanceDto.data(
            await get('/api/catalogo-tenant', {'todos': true}),
          ),
        );
      default:
        final (url, keys) = switch (section) {
          Section.logos => (_logos, ['logos']),
          Section.buttons => (
            '/api/config/global/gobernanza/botones/catalogo',
            ['botones'],
          ),
          Section.corporate => ('$_brand/listarPerfil', ['perfiles']),
          Section.companies => (
            '/api/config/permisos/corporativo/listar/tenant',
            ['tenantCorporativos', 'tenants', 'corporativos'],
          ),
          Section.memberships => (
            '/api/membresia/seguridad/crear/parametrizacion/membresia',
            ['precios', 'preciosMembresia', 'membresias', 'parametrizaciones'],
          ),
          Section.hierarchy => (
            '/api/registro/jerarquia/usuarios',
            ['usuarios', 'jerarquia', 'users'],
          ),
          Section.routes => (_routes, ['rutas']),
          _ => throw GovernanceFailure.invalid,
        };
        final raw = await get(url);
        if (section == Section.hierarchy) return GovernanceDto.hierarchy(raw);
        return GovernanceDto.list(section, GovernanceDto.rows(raw, keys));
    }
  }

  @override
  Future<List<int>> logo(Selection selection, String id) async {
    if (selection.section != Section.logos) throw GovernanceFailure.denied;
    final data = GovernanceDto.data(
      await remote.request(selection, '$_logos/${_segment(id)}'),
    );
    final value = data['logo']?['base64'];
    if (value is! String || value.length > 12000000) {
      throw GovernanceFailure.invalid;
    }
    return base64Decode(value);
  }

  @override
  Future<void> save(Selection selection, Edit edit) async {
    final row = edit.row;
    final tenant = selection.tenant;
    final permissions = [
      for (final view in edit.views)
        {'vistaId': view, 'accionId': edit.methods},
    ];
    Future<void> send(
      String method,
      String path, {
      Map<String, dynamic>? body,
      String? rule,
    }) async {
      await remote.request(
        selection,
        path,
        method: method,
        body: body,
        rule: rule,
      );
    }

    switch (edit.action) {
      case Operation.createRule:
      case Operation.editRule:
        final creating = edit.action == Operation.createRule;
        final path = creating
            ? 'crear/globales/reglas/jerarquia/roles'
            : 'actualizar/globales/reglas/jerarquia';
        await send(
          creating ? 'POST' : 'PUT',
          '$_tenant/tipo/$path',
          rule: creating ? null : row.id,
          body: {
            'tenantGlobal': tenant,
            if (creating) 'contextoDefi': null,
            'permisos': permissions,
            'politicasRuntimeIds': row.policies,
          },
        );
      case Operation.deleteRule:
      case Operation.disableRule:
        final operation = edit.action == Operation.deleteRule
            ? 'eliminar'
            : 'desactivar';
        await send(
          'DELETE',
          '$_tenant/tipo/$operation/globales/reglas/jerarquia',
          rule: row.id,
        );
      case Operation.assign:
        if (selection.section == Section.affiliates) {
          await send(
            'POST',
            '$_affiliates/guardar',
            body: {
              'rolCorporativoId': tenant,
              'vistas': edit.views,
              'acciones': edit.methods,
            },
          );
        } else if (selection.section == Section.globalAssignment) {
          await send(
            'POST',
            _global,
            body: {
              'tenantGlobal': tenant,
              'alcance': row.subject.isEmpty ? 'TENANT' : 'USUARIO',
              if (row.subject.isNotEmpty) 'usuarioId': row.subject,
              'vistas': edit.views,
              'acciones': edit.methods,
            },
          );
        } else {
          await send(
            'PUT',
            '$_inheritance/${_segment(row.id)}',
            body: {'permisos': permissions},
          );
        }
      case Operation.revoke:
        final base = selection.section == Section.globalAssignment
            ? _global
            : _inheritance;
        await send('DELETE', '$base/${_segment(row.id)}');
      case Operation.enableLogo:
      case Operation.disableLogo:
        final operation = edit.action == Operation.enableLogo
            ? 'activar'
            : 'desactivar';
        await send(
          'PUT',
          '$_brand/$operation/logos/coporativa/${_segment(row.id)}',
        );
      case Operation.deleteSa:
        await send(
          'DELETE',
          '$_tenant/tipo/eliminar/dios/reglas/jerarquia/roles/${_segment(tenant)}/${_segment(row.id)}',
        );
      case Operation.enableSa:
      case Operation.disableSa:
        final op = edit.action == Operation.enableSa ? 'activar' : 'desactivar';
        await send(
          'PATCH',
          '$_tenant/tipo/$op/dios/reglas/jerarquia/roles/${_segment(tenant)}/${_segment(row.id)}',
        );
      case Operation.updateTenant:
        if (selection.section == Section.updateTg && tenant != row.id) {
          throw GovernanceFailure.denied;
        }
        await send(
          'PUT',
          '/api/config/global/actualizar/tenant/global/${_segment(row.id)}',
          body: {
            ...edit.fields,
            if (selection.section == Section.updateTg &&
                edit.methods.isNotEmpty)
              'accionesUsu': edit.methods,
          },
        );
      case Operation.editRoute:
        await send(
          'PUT',
          '/api/seguridad/rutas/modificar/${_segment(row.id)}',
          body: {
            if (edit.fields.containsKey('name')) 'name': edit.fields['name'],
            if (edit.fields.containsKey('order'))
              'order': int.parse(edit.fields['order']!),
          },
        );
      case Operation.makeDefault:
      case Operation.unsetDefault:
        await send(
          'PUT',
          '/api/membresia/seguridad/crear/parametrizacion/membresia/${_segment(row.id)}',
          body: {'esPrecioDefault': edit.action == Operation.makeDefault},
        );
      case Operation.updateProfile:
        await send(
          'PUT',
          '/api/configuracion/parametrizacion/actualizar/corporativo/perfil/${_segment(row.id)}',
          body: edit.fields,
        );
    }
  }
}
