enum AuditAction {
  all('', 'Todas las acciones'),
  create('CREAR', 'Crear'),
  update('MODIFICAR', 'Modificar'),
  disable('DESACTIVAR', 'Desactivar'),
  enable('REACTIVAR', 'Reactivar'),
  delete('ELIMINAR', 'Eliminar');

  const AuditAction(this.code, this.label);
  final String code, label;
  static AuditAction forMethod(String method) => switch (method) {
    'POST' => create,
    'PUT' || 'PATCH' => update,
    'DELETE' => delete,
    _ => all,
  };
}

class AuditButton {
  const AuditButton(this.title, this.method, this.associated);
  final String title, method;
  final bool associated;
}

class AuditForm {
  const AuditForm(this.id, this.name, this.buttons);
  final String id, name;
  final List<AuditButton> buttons;
}

class AuditView {
  const AuditView(
    this.id,
    this.name,
    this.path,
    this.associated,
    this.forms,
    this.buttons,
  );
  final String id, name, path;
  final bool associated;
  final List<AuditForm> forms;
  final List<AuditButton> buttons;
}

class AuditRecord {
  const AuditRecord(
    this.action,
    this.entity,
    this.id,
    this.actor,
    this.date,
    this.changes,
  );
  final String action, entity, id, actor;
  final DateTime? date;
  final List<({String field, String before, String after})> changes;
}

class AuditResult {
  const AuditResult(this.records, this.page, this.pages, this.total);
  final List<AuditRecord> records;
  final int page, pages, total;
}

class AuditCatalog {
  const AuditCatalog(this.views, this.entities);
  final List<AuditView> views;
  final List<String> entities;
}

class RequestLimit {
  const RequestLimit(
    this.group,
    this.label,
    this.enabled,
    this.limit,
    this.minutes, {
    this.key = '',
  });
  final String key, group, label;
  final bool enabled;
  final int? limit, minutes;
}

class SecurityChange {
  const SecurityChange({
    this.rule,
    required this.enabled,
    required this.value,
    required this.minutes,
    this.cooldown,
  });
  final String? rule;
  final bool enabled;
  final int? value, minutes, cooldown;

  String? problem(SecurityStatus current) {
    final limit = current.limits.where((l) => l.key == rule).firstOrNull;
    final alerts = rule == null;
    if (!alerts && limit == null) return 'El límite ya no existe.';
    final min = alerts ? 1 : current.minimum;
    final max = alerts ? 1000 : current.maximum;
    if (value == null ? enabled || alerts : value! < min || value! > max) {
      return 'Ingresa un valor entre $min y $max.';
    }
    bool valid(int? n, int? prior, int max) =>
        n != null &&
        n > 0 &&
        n <= max &&
        (n == prior || current.times.contains(n));
    if ((alerts || enabled || minutes != null) &&
        !valid(minutes, alerts ? current.minutes : limit?.minutes, 1440)) {
      return 'Selecciona una ventana de tiempo válida.';
    }
    if (alerts && !valid(cooldown, current.cooldown, 10080)) {
      return 'Selecciona la pausa entre alertas.';
    }
    return null;
  }
}

class SecurityStatus {
  const SecurityStatus({
    required this.limits,
    required this.alerts,
    required this.threshold,
    required this.minutes,
    required this.cooldown,
    required this.recipients,
    required this.exceptions,
    required this.telemetry,
    required this.connected,
    required this.updated,
    this.canEdit = false,
    this.minimum = 1,
    this.maximum = 1,
    this.times = const [],
  });
  final bool canEdit;
  final int minimum, maximum;
  final List<int> times;
  final List<RequestLimit> limits;
  final bool alerts, telemetry, connected;
  final int? threshold, minutes, cooldown;
  final int recipients, exceptions;
  final DateTime? updated;
}

abstract interface class OversightRepository {
  Future<AuditCatalog> catalog(String view);
  Future<AuditResult> history(
    String view,
    AuditAction action,
    String entity,
    int page,
  );
  Future<SecurityStatus> security(String view);
  Future<SecurityStatus> updateSecurity(
    String view,
    SecurityStatus original,
    SecurityChange change,
  );
  Stream<void> changes(bool audit);
}
