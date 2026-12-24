import '../domain/governance.dart';

/// Only explicitly named business fields reach presentation.
abstract final class GovernanceDto {
  static String text(dynamic value) =>
      value is String || value is num ? value.toString().trim() : '';

  static String id(dynamic value) => value is Map
      ? text(
          value['iud'] ??
              value['id'] ??
              value['_id'] ??
              value['tenantGlobalId'] ??
              value['tenantSuperAdminId'],
        )
      : text(value);

  static String name(dynamic value) {
    if (value is! Map) return text(value);
    for (final key in const [
      'label',
      'nombre',
      'name',
      'nombre_documento',
      'nombreMembresia',
      'razon_social',
      'titulo',
      'title',
      'codigoJerarquia',
      'correo',
      'etiqueta',
      'method',
      'buttonId',
      'codigo',
      'path',
      'rid',
      'rol',
      'dominio',
      'tipo_tenant',
      'tipo_acceso_apis',
    ]) {
      final v = text(value[key]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static List<String> ids(dynamic list) => list is List
      ? list.map(id).where((s) => s.isNotEmpty).toSet().toList()
      : [];

  static List<Choice> choices(dynamic list) {
    if (list is! List) return [];
    return {
      for (final v in list)
        if (id(v).isNotEmpty)
          id(v): Choice(id(v), name(v).isEmpty ? id(v) : name(v)),
    }.values.toList();
  }

  static List<Map> rows(dynamic raw, [List<String> keys = const []]) {
    if (raw is List) return raw.whereType<Map>().toList();
    if (raw is Map) {
      for (final key in [...keys, 'items', 'data']) {
        if (raw[key] is List) return rows(raw[key]);
      }
      if (raw['data'] is Map) return rows(raw['data'], keys);
    }
    throw GovernanceFailure.invalid;
  }

  static Map data(dynamic raw) {
    if (raw is! Map) throw GovernanceFailure.invalid;
    return raw['data'] is Map ? raw['data'] as Map : raw;
  }

  static const profileFields = {
    'razon_social': 'Razón social',
    'titulo': 'Título',
    'descripcion': 'Descripción',
    'movil_corporativo': 'Teléfono',
    'descripcion_mision_empresa': 'Misión',
    'descripcion_vision_empresa': 'Visión',
  };
  static const labels = {
    ...profileFields,
    'correo': 'Correo',
    'apellidos': 'Apellidos',
    'rol': 'Rol',
    'codigo': 'Código',
    'path': 'Ruta',
    'method': 'Método',
    'component': 'Componente',
    'estado': 'Activo',
    'estadoActivo': 'Activo',
    'estadoPublico': 'Público',
    'disponible': 'Disponible',
    'publicar': 'Publicado',
    'updatedAt': 'Actualización',
    'estadoPrecio': 'Activo',
    'esPrecioDefault': 'Precio predeterminado',
    'order': 'Orden',
    'precioMembresia': 'Precio',
    'tipoPagos': 'Tipo de pago',
    'duracionVigenciaHoras': 'Vigencia en horas',
    'nit_ruc_rtn': 'Identificación fiscal',
    'codigoJerarquia': 'Jerarquía',
    'codigoPadre': 'Jerarquía superior',
    'corporativo': 'Corporativo',
    'fechaAsignacion': 'Fecha de asignación',
    'buttonId': 'Botón',
    'rutaPath': 'Ruta',
    'rutaNombre': 'Formulario',
    'seccion': 'Sección',
    'description': 'Descripción',
    'tipo_tenant': 'Tipo de tenant',
    'rolesMabs': 'Rol',
    'apisDominios': 'Dominio',
    'tenantGlobal': 'Tenant global',
    'tenantSuperTenant': 'SuperAdmin',
    'tenantCorporativo': 'Tenant corporativo',
    'usuarioId': 'Usuario',
    'rolIds': 'Roles',
    'rolGlobalIds': 'Roles globales',
    'usuarioIds': 'Usuarios',
    'tenantGlobalIds': 'Tenants globales',
    'tenantSuperAdminIds': 'SuperAdmins',
  };

  static Map<String, String> fields(Map row) {
    final result = <String, String>{};
    for (final entry in labels.entries) {
      final v = row[entry.key];
      final label = v is bool
          ? (v ? 'Sí' : 'No')
          : v is List
          ? '${v.length}'
          : name(v);
      if (label.isNotEmpty) result[entry.value] = label;
    }
    return result;
  }

  static Panel list(
    Section section,
    List<Map> source, {
    Map<String, List<Choice>> options = const {},
  }) {
    return Panel([
      for (final (index, row) in source.indexed)
        RecordItem(
          id(row),
          name(row).isEmpty ? 'Registro ${index + 1}' : name(row),
          fields(row),
          actions: [
            if (id(row).isNotEmpty) ...[
              if (section == Section.logos && row['estadoActivo'] is bool)
                row['estadoActivo'] == true
                    ? Operation.disableLogo
                    : Operation.enableLogo,
              if (section == Section.routes) Operation.editRoute,
              if (section == Section.memberships &&
                  row['esPrecioDefault'] is bool &&
                  row['estadoPrecio'] != false)
                row['esPrecioDefault'] == true
                    ? Operation.unsetDefault
                    : Operation.makeDefault,
              if (section == Section.corporate) Operation.updateProfile,
              if (section == Section.tenants && options.isNotEmpty)
                Operation.updateTenant,
            ],
          ],
          editable: {
            if (section == Section.routes) ...{
              'name': text(row['name']),
              'order': text(row['order']),
            },
            if (section == Section.corporate)
              for (final key in profileFields.keys) key: text(row[key]),
            for (final key in options.keys) key: id(row[key]),
          },
        ),
    ], options: options);
  }

  static List<Choice> globalTargets(Map catalog) {
    final actor = catalog['actor'];
    if (actor is! Map) throw GovernanceFailure.invalid;
    final own = id(actor['tenantGlobalId']);
    final hierarchy = choices(catalog['tenantGlobalesDesdeJerarquiaCounters']);
    final targets = hierarchy.isNotEmpty
        ? hierarchy
        : choices(catalog['tenantGlobalesRegistrados']);
    if (own.isEmpty) return targets;
    return [
      targets.where((t) => t.id == own).firstOrNull ??
          Choice(own, 'Mi tenant global'),
    ];
  }

  static Panel globalForm(
    Map catalog,
    List<Choice> targets,
    Choice selected,
    Map detail,
  ) {
    if (id(detail) != selected.id) throw GovernanceFailure.invalid;
    final labels = detail['labels'] is Map ? detail['labels'] as Map : const {};
    final options = <String, List<Choice>>{};
    final editable = <String, String>{};
    final fields = <String, String>{};
    final sources = {
      'tipo_tenant': catalog['tiposTenant'],
      'rolesMabs': catalog['rolesMabs'] ?? catalog['roles'],
      'apisDominios': [
        for (final key in ['dominios', 'dominiosScope'])
          if (catalog[key] is List) ...(catalog[key] as List),
      ],
    };
    for (final entry in sources.entries) {
      final key = entry.key;
      final current = id(detail[key]);
      final values = choices(entry.value);
      final label = text(labels[key]);
      if (current.isNotEmpty) {
        final match = values.where((c) => c.id == current).firstOrNull;
        final currentLabel = label.isNotEmpty ? label : match?.label ?? current;
        fields[GovernanceDto.labels[key]!] = currentLabel;
        if (match == null && values.isNotEmpty) {
          values.insert(0, Choice(current, currentLabel));
        }
      }
      if (values.isNotEmpty) {
        options[key] = values;
        editable[key] = current;
      }
    }
    final assigned = ids(detail['accionesUsu']);
    final methods = choices(catalog['accionesCatalogo'] ?? catalog['acciones']);
    for (final action in assigned) {
      if (!methods.any((m) => m.id == action)) {
        methods.add(Choice(action, action));
      }
    }
    if (assigned.isNotEmpty) {
      fields['Acciones de usuario'] = methods
          .where((c) => assigned.contains(c.id))
          .map((c) => c.label)
          .join(', ');
    }
    return Panel(
      [
        RecordItem(
          selected.id,
          selected.label,
          fields,
          actions: [
            if (options.isNotEmpty || methods.isNotEmpty)
              Operation.updateTenant,
          ],
          editable: editable,
          methods: assigned,
        ),
      ],
      targets: targets,
      options: options,
      methods: methods,
    );
  }

  static Panel hierarchy(dynamic raw) {
    final users = <Map>[];
    final seen = <String>{};
    void visit(dynamic node) {
      if (node is List) {
        for (final child in node) {
          visit(child);
        }
      } else if (node is Map) {
        if (text(node['correo']).isNotEmpty && seen.add(text(node['correo']))) {
          users.add(node);
        }
        for (final key in const [
          'data',
          'usuarios',
          'usuariosTenantSuperAdmin',
          'usuariosRolCorporativo',
          'superAdminTree',
          'tenantsGlobales',
          'subTenantGlobales',
          'corporativos',
          'hijos',
          'jerarquia',
          'users',
          'usuariosPorNivel',
          'superAdmins',
          'globales',
          'usuarioPrincipal',
        ]) {
          if (node[key] != null) visit(node[key]);
        }
      }
    }

    visit(raw);
    return list(Section.hierarchy, users);
  }

  static Panel catalog(Map raw) => Panel([
    for (final group in const {
      'secciones': 'Sección',
      'endpoints': 'Operación',
      'metodos': 'Método',
    }.entries)
      for (final row in rows(raw[group.key] ?? []))
        RecordItem(text(row['codigo']), name(row), {
          'Tipo': group.value,
          ...fields(row),
        }),
  ]);

  static String describe(List<String> selected, List<Choice> catalog) {
    final byId = {for (final option in catalog) option.id: option.label};
    return selected.isEmpty
        ? 'Ninguna'
        : selected.map((key) => byId[key] ?? key).join(', ');
  }

  static Panel permissions(Section section, List<Map> source, Map catalog) {
    final views = choices(catalog['vistas']);
    final methods = choices(catalog['acciones']);
    final global = section == Section.globalAssignment;
    final rules = section == Section.rules;
    final items = <RecordItem>[];
    void add(Map row, String label, {String subject = ''}) {
      final ref = rules
          ? text(row['x-regla-id'] ?? row['iud'] ?? row['reglaIdEncrypted'])
          : id(row);
      final selected = ids(row['vistas'] ?? row['recurso'] ?? row['vistasIds']);
      final actions = ids(
        row['acciones'] ?? row['accionesUsu'] ?? row['accionesIds'],
      );
      final editable =
          views.isNotEmpty &&
          methods.isNotEmpty &&
          selected.every((key) => views.any((v) => v.id == key)) &&
          actions.every((key) => methods.any((m) => m.id == key));
      items.add(
        RecordItem(
          ref,
          label,
          {
            ...fields(row),
            if (global)
              'Asignación': ref.isEmpty ? 'Sin asignar' : 'Configurada',
            'Vistas (${selected.length})': describe(selected, views),
            'Acciones (${actions.length})': describe(actions, methods),
            if (rules) 'Políticas': '${ids(row['politicasRuntimeIds']).length}',
          },
          subject: subject,
          views: selected,
          methods: actions,
          policies: ids(row['politicasRuntimeIds']),
          actions: [
            if ((global || section == Section.affiliates) && editable)
              Operation.assign,
            if (ref.isNotEmpty) ...[
              if (global ||
                  section == Section.inheritanceTg ||
                  section == Section.inheritanceSa)
                Operation.revoke,
              if ((section == Section.inheritanceTg ||
                      section == Section.inheritanceSa) &&
                  editable)
                Operation.assign,
              if (rules) ...[
                if (editable) Operation.editRule,
                Operation.disableRule,
                Operation.deleteRule,
              ],
              if (section == Section.rulesSa &&
                  row['puedeManipularDios'] == true) ...[
                row['estado'] == false
                    ? Operation.enableSa
                    : Operation.disableSa,
                Operation.deleteSa,
              ],
            ],
          ],
        ),
      );
    }

    if (section == Section.affiliates) {
      add(catalog['marco'] as Map? ?? {}, 'Marco de permisos del rol');
    } else if (global) {
      add(catalog['tenantAsignacion'] as Map? ?? {}, 'Marco del tenant');
      for (final user in rows(catalog['usuarios'] ?? [])) {
        if (id(user).isEmpty) continue;
        add(
          user['asignacion'] as Map? ?? {},
          [
            name(user),
            text(user['correo']),
          ].where((e) => e.isNotEmpty).toSet().join(' · '),
          subject: id(user),
        );
      }
    } else {
      for (final (i, row) in source.indexed) {
        final title = name(row['usuarioId']);
        final prefix = rules || section == Section.rulesSa
            ? 'Regla'
            : 'Herencia';
        add(
          row,
          title.isNotEmpty
              ? title
              : '$prefix ${text(row['rid']).isEmpty ? i + 1 : text(row['rid'])}',
        );
      }
    }
    return Panel(items, views: views, methods: methods);
  }
}
