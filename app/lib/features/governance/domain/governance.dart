enum Section {
  inheritanceSa,
  inheritanceTg,
  globalAssignment,
  rules,
  rulesSa,
  tenants,
  updateTg,
  buttons,
  catalog,
  corporate,
  logos,
  memberships,
  companies,
  hierarchy,
  affiliates,
  routes;

  bool get scoped => switch (this) {
    inheritanceSa ||
    inheritanceTg ||
    affiliates ||
    globalAssignment ||
    rules ||
    rulesSa => true,
    _ => false,
  };

  // A dedicated form narrows the actions granted by the server.
  bool displays(Operation operation, String title, String path) {
    if (this != rules) return true;
    for (final raw in [path.split('/').last, title]) {
      final value = raw.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
      if (value.startsWith('listar')) return false;
      if (value.startsWith('crear')) return operation == Operation.createRule;
      if (value.startsWith('actualizar')) {
        return operation == Operation.editRule;
      }
      if (value.startsWith('desactivar')) {
        return operation == Operation.disableRule;
      }
      if (value.startsWith('eliminar')) {
        return operation == Operation.deleteRule;
      }
    }
    return true;
  }

  // Only dispatch to known capabilities. Never execute URLs from the menu.
  static Section? resolve(String component, String path, String title) {
    String key(String raw) => raw
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll(RegExp('[^a-z0-9]'), '');
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    final view = component.split('/').last.split('.').first;
    if (parts.contains('reglas-sa') ||
        RegExp(r'^reglas(actualizar|crear|listar|eliminar)(sa|dios)form$')
            .hasMatch(key(view))) {
      return rulesSa;
    }
    if (parts.contains('reglas-tenant-global') ||
        RegExp(r'^reglas(actualizar|crear|desactivar|eliminar)globalform$')
            .hasMatch(key(view))) {
      return rules;
    }
    if (parts.contains('herencia-sa')) return inheritanceSa;
    if (parts.contains('herencia-tg')) return inheritanceTg;
    const tgForms = {
      'tenantglobalactualizarpropioform',
      'tenantglobalactualizarpropioembeddedform',
      'tenantglobalactualizarpropio',
      'gobernanzaformtenantglobalactualizar',
      'actualizartenanttg',
    };
    if ([view, parts.lastOrNull ?? '', title].map(key).any(tgForms.contains)) {
      return updateTg;
    }
    for (final value in [parts.lastOrNull ?? '', view, title]) {
      final result = switch (key(value)) {
        'herenciasgeneralsa' ||
        'herenciasa' ||
        'herenciassuperadmin' ||
        'herenciasuperadmin' ||
        'herenciatenantsuperadmin' ||
        'permisossuperadmin' => inheritanceSa,
        'permisostenant' ||
        'herenciatg' ||
        'herenciatenantglobal' ||
        'permisosglobal' ||
        'herencias' ||
        'permisos' => inheritanceTg,
        'marcopermisosafiliadoparametrizacion' ||
        'afiliadosmabs' ||
        'marcopermisosafiliado' => affiliates,
        'herenciaglobalregla' || 'herenciaglobal' => globalAssignment,
        'reglastenantsuperadmin' || 'reglasdios' || 'reglassa' => rulesSa,
        'crearreglastg' ||
        'listarreglastg' ||
        'actualizartg' ||
        'desactivartg' ||
        'actualizarreglastg' ||
        'eliminarreglastg' ||
        'desactivarreglastg' ||
        'reglastgpanel' ||
        'reglaslistartenantform' ||
        'reglastenant' ||
        'reglastenantadmin' ||
        'reglastenantglobal' ||
        'reglastg' ||
        'reglasglobales' ||
        'actualizarreglas' ||
        'eliminarreglas' ||
        'crearreglas' ||
        'listarreglas' ||
        'desactivarreglas' => rules,
        'tenantactualizarglobalform' ||
        'tenantglobal' ||
        'listadotenantglobales' ||
        'contenedortenant' => tenants,
        'botonesalcance' || 'alcancebotones' || 'botonesgobernanza' => buttons,
        'catalogotenant' ||
        'parametrizacioncatologtenant' ||
        'parametrizacioncatalogotenant' => catalog,
        'perfilcorporativo' ||
        'perfilcorporativoconfiguracion' ||
        'configuracionperfilcorporativo' => corporate,
        'logoscorporativos' || 'logos' || 'logocorporativo' => logos,
        'parametrizacionmembresia' ||
        'configuracionmembresia' ||
        'membresias' => memberships,
        'tenantcorporativo' ||
        'tenantcorporativos' ||
        'corporativos' => companies,
        'usuariogobernanza' ||
        'usuariosgobernanza' ||
        'usuariostenant' ||
        'usuarios' => hierarchy,
        'editarrutas' || 'editarruta' || 'listarrutas' => routes,
        _ => null,
      };
      if (result != null) return result;
    }
    if (parts.contains('reglas-tenant')) return rules;
    return null;
  }
}

enum Operation {
  createRule('Crear regla'),
  editRule('Editar regla'),
  disableRule('Desactivar regla'),
  deleteRule('Eliminar regla'),
  assign('Configurar herencia'),
  revoke('Desactivar herencia'),
  enableLogo('Activar logo'),
  disableLogo('Desactivar logo'),
  editRoute('Editar ruta'),
  makeDefault('Marcar como precio predeterminado'),
  unsetDefault('Quitar precio predeterminado'),
  updateProfile('Editar perfil'),
  updateTenant('Actualizar tenant'),
  enableSa('Activar regla'),
  disableSa('Desactivar regla'),
  deleteSa('Eliminar regla');

  const Operation(this.label);
  final String label;
}

class Choice {
  const Choice(this.id, this.label);
  final String id, label;
}

class RecordItem {
  const RecordItem(
    this.id,
    this.title,
    this.fields, {
    this.actions = const [],
    this.views = const [],
    this.methods = const [],
    this.policies = const [],
    this.subject = '',
    this.editable = const {},
  });
  final String id, title, subject;
  final Map<String, String> fields, editable;
  final List<Operation> actions;
  final List<String> views, methods, policies;
}

class Panel {
  const Panel(
    this.rows, {
    this.views = const [],
    this.methods = const [],
    this.targets = const [],
    this.options = const {},
    this.allowed = const {},
  });
  final Set<Operation> allowed;
  final List<RecordItem> rows;
  final List<Choice> views, methods, targets;
  final Map<String, List<Choice>> options;
}

class Selection {
  const Selection(this.section, this.path, {this.tenant = ''});
  final Section section;
  final String path, tenant;
}

class Edit {
  const Edit(
    this.action,
    this.row, {
    this.views = const [],
    this.methods = const [],
    this.fields = const {},
  });
  final Operation action;
  final RecordItem row;
  final List<String> views, methods;
  final Map<String, String> fields;
}

enum GovernanceFailure implements Exception {
  denied,
  unauthorized,
  unavailable,
  invalid,
  conflict,
}

abstract interface class GovernanceRepository {
  Future<List<Choice>> tenants(Selection selection);
  Future<Panel> read(Selection selection);
  Future<void> save(Selection selection, Edit edit);
  Future<List<int>> logo(Selection selection, String id);
}

class ApplyChange {
  const ApplyChange(this.repository);
  final GovernanceRepository repository;

  Future<void> call(Selection scope, Panel panel, Edit edit) {
    final row = edit.row;
    final creating = edit.action == Operation.createRule;
    if (!panel.allowed.contains(edit.action) ||
        (scope.section.scoped && scope.tenant.isEmpty) ||
        (creating
            ? scope.section != Section.rules || row.id.isNotEmpty
            : !panel.rows.contains(row) ||
                  !row.actions.contains(edit.action)) ||
        (edit.action != Operation.assign && !creating && row.id.isEmpty)) {
      throw GovernanceFailure.denied;
    }
    if (creating ||
        edit.action == Operation.editRule ||
        edit.action == Operation.assign) {
      bool valid(List<String> selected, List<Choice> allowed) {
        final ids = allowed.map((c) => c.id).toSet();
        return selected.isNotEmpty && selected.every(ids.contains);
      }

      if (!valid(edit.views, panel.views) ||
          !valid(edit.methods, panel.methods)) {
        throw GovernanceFailure.invalid;
      }
    }
    if (scope.section == Section.updateTg) {
      if (edit.action != Operation.updateTenant ||
          scope.tenant != row.id ||
          !panel.targets.any((target) => target.id == row.id)) {
        throw GovernanceFailure.denied;
      }
      if (edit.fields.isEmpty && edit.methods.isEmpty) {
        throw GovernanceFailure.invalid;
      }
      if (edit.methods.any((id) => !panel.methods.any((m) => m.id == id))) {
        throw GovernanceFailure.invalid;
      }
    }
    if (edit.action == Operation.editRoute) {
      final order = edit.fields['order'];
      if (edit.fields.isEmpty ||
          edit.fields['name']?.trim().isEmpty == true ||
          (order != null && (int.tryParse(order) ?? -1) < 0)) {
        throw GovernanceFailure.invalid;
      }
    }
    for (final entry in edit.fields.entries) {
      final choices = panel.options[entry.key];
      if (!row.editable.containsKey(entry.key) ||
          (choices != null && !choices.any((c) => c.id == entry.value))) {
        throw GovernanceFailure.invalid;
      }
    }
    return repository.save(scope, edit);
  }
}
