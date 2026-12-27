import '../../../core/network/socket_events.dart';
import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/oversight.dart';

typedef _Json = Map<String, dynamic>;

class OversightRemote implements OversightRepository {
  const OversightRemote(this.api, this.events);
  final GovernanceRemote api;
  final SocketEvents events;
  static const _audit = '/api/inventario/auditorias/crud';

  @override
  Stream<void> changes(bool audit) =>
      audit ? events.auditChanges() : events.securityChanges();

  Future<_Json> _get(
    String view,
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response = await api.requestPath(view, path, query: query);
    if (response is! Map || response['data'] is! _Json) {
      throw GovernanceFailure.invalid;
    }
    return response['data'] as _Json;
  }

  static List<_Json> _rows(dynamic value) {
    if (value is! List || value.any((e) => e is! _Json)) {
      throw GovernanceFailure.invalid;
    }
    return value.cast<_Json>();
  }

  static List<AuditButton> _buttons(dynamic value) => [
    for (final b in _rows(value ?? []))
      AuditButton(
        b['titulo'] ?? b['method'] ?? '',
        b['method'] ?? '',
        b['asociado'] == true,
      ),
  ];

  @override
  Future<AuditCatalog> catalog(String view) async {
    final data = await _get(view, '$_audit/catalogo-formularios');
    return AuditCatalog(
      [
        for (final v in _rows(data['vistas']))
          AuditView(
            v['rutaId'],
            v['nombre'],
            v['path'] ?? '',
            v['asociadoGobernanza'] == true,
            [
              for (final f in _rows(v['formularios'] ?? []))
                AuditForm(f['configId'], f['nombre'], _buttons(f['botones'])),
            ],
            _buttons(v['botonesRuta']),
          ),
      ],
      {
        for (final row in _rows(data['entidadesAuditoria'] ?? []))
          if (row['_id'] is String && row['_id'] != '') row['_id'] as String,
      }.toList(),
    );
  }

  @override
  Future<AuditResult> history(
    String view,
    AuditAction action,
    String entity,
    int page,
  ) async {
    final data = await _get(
      view,
      _audit,
      query: {
        'pagina': page,
        'limite': 10,
        if (action != AuditAction.all) 'accion': action.code,
        if (entity.isNotEmpty) 'entidad': entity,
      },
    );
    return AuditResult(
      _rows(data['registros']).map(_record).toList(),
      data['pagina'],
      (data['totalPaginas'] as int).clamp(1, 2147483647),
      data['total'],
    );
  }

  // Only display business fields. A snapshot can also contain credentials
  // or nested objects that must never be serialized into a widget.
  static const _fields = {
    'nombre',
    'titulo',
    'descripcion',
    'estado',
    'activo',
    'orden',
    'tipo',
    'codigo',
    'precio',
    'cantidad',
    'stock',
    'sku',
    'valorUnitario',
    'disponible',
    'visible',
    'name',
    'title',
    'order',
    'enabled',
    'active',
    'tipoNodo',
    'mostrarEnSidebar',
  };

  static AuditRecord _record(_Json r) {
    final actor = r['usuarioId'] is Map ? r['usuarioId'] as Map : const {};
    final before = r['anterior'] is Map ? r['anterior'] as Map : const {};
    final after = r['nuevo'] is Map ? r['nuevo'] as Map : const {};
    String display(dynamic value) =>
        value is String || value is num || value is bool
        ? value.toString()
        : '—';
    return AuditRecord(
      r['accion'],
      r['entidad'],
      r['entidadId']?.toString() ?? '',
      r['usuarioCorreo'] ??
          actor['correo'] ??
          actor['email'] ??
          actor['nombre'] ??
          actor['nombreUsuario'] ??
          'Usuario autenticado',
      DateTime.tryParse(r['createdAt'] ?? '')?.toLocal(),
      [
        for (final field in _fields)
          if (display(before[field]) != display(after[field]))
            (
              field: field,
              before: display(before[field]),
              after: display(after[field]),
            ),
      ],
    );
  }

  static const _settings = '/api/seguridad/config-limitadores-alertas';

  @override
  Future<SecurityStatus> security(String view) async {
    final d = await _get(view, _settings);
    final edit = _editable(d) && (await api.methodsFor(view)).contains('PUT');
    return _status(d, edit);
  }

  // The PUT replaces all limiters. Never synthesize configuration from a partial response.
  bool _editable(_Json d) {
    final bounds = d['limites'], alerts = d['alertas'], nr = d['newRelic'];
    final keys = <String>{};
    return bounds is Map &&
        bounds['minimo'] is int &&
        bounds['maximo'] is int &&
        alerts is Map &&
        alerts['umbral'] is int &&
        alerts['ventanaMinutos'] is int &&
        alerts['cooldownMinutos'] is int &&
        alerts['correos'] is List &&
        nr is Map &&
        nr['enviarEventosSeguridad'] is bool &&
        nr['enviarEventosLimite'] is bool &&
        nr['enviarEventosAlerta'] is bool &&
        d['ipsExcluidas'] is List &&
        d['catalogoTiempos'] is List &&
        d.containsKey('actualizadoEl') &&
        (d['actualizadoEl'] == null ||
            DateTime.tryParse(d['actualizadoEl'].toString()) != null) &&
        _rows(d['limitadores']).isNotEmpty &&
        _rows(d['limitadores']).every(
          (r) =>
              r['clave'] is String &&
              (r['clave'] as String).isNotEmpty &&
              keys.add(r['clave']) &&
              r.containsKey('valor') &&
              r.containsKey('ventanaMinutos'),
        );
  }

  @override
  Future<SecurityStatus> updateSecurity(
    String view,
    SecurityStatus original,
    SecurityChange change,
  ) async {
    if (!original.canEdit || !(await api.methodsFor(view)).contains('PUT')) {
      throw GovernanceFailure.denied;
    }
    final d = await _get(view, _settings);
    if (!_editable(d)) throw GovernanceFailure.invalid;
    final current = _status(d, true);
    if (current.updated != original.updated) throw GovernanceFailure.conflict;
    if (change.problem(current) != null) throw GovernanceFailure.invalid;
    final alerts = Map<String, dynamic>.from(d['alertas']);
    if (change.rule == null) {
      alerts.addAll({
        'activo': change.enabled,
        'umbral': change.value,
        'ventanaMinutos': change.minutes,
        'cooldownMinutos': change.cooldown,
      });
    }
    final result = await api.requestPath(
      view,
      _settings,
      method: 'PUT',
      body: {
        'limitadores': {
          for (final l in current.limits)
            l.key: l.key == change.rule ? change.value : l.limit,
        },
        'ventanasMinutos': {
          for (final l in current.limits)
            l.key: l.key == change.rule ? change.minutes : l.minutes,
        },
        'limitadoresActivos': {
          for (final l in current.limits)
            l.key: l.key == change.rule ? change.enabled : l.enabled,
        },
        'alertas': alerts,
        'ipsExcluidas': d['ipsExcluidas'],
        'newRelic': d['newRelic'],
      },
    );
    if (result is! Map || result['data'] is! _Json) {
      throw GovernanceFailure.invalid;
    }
    final saved = result['data'] as _Json;
    return _status(saved, _editable(saved));
  }

  SecurityStatus _status(_Json d, bool edit) {
    final alerts = d['alertas'], status = d['estadoNewRelic'];
    if (alerts is! Map ||
        status is! Map ||
        alerts['activo'] is! bool ||
        status['habilitado'] is! bool ||
        status['conectado'] is! bool) {
      throw GovernanceFailure.invalid;
    }
    return SecurityStatus(
      canEdit: edit,
      minimum: edit ? d['limites']['minimo'] : 1,
      maximum: edit ? d['limites']['maximo'] : 1,
      times: edit
          ? {
              for (final row in _rows(d['catalogoTiempos']))
                if (row['minutos'] is int) row['minutos'] as int,
            }.toList()
          : const [],
      limits: [
        for (final rule in _rows(d['limitadores']))
          RequestLimit(
            rule['grupo'],
            rule['etiqueta'],
            rule['activo'],
            rule['valor'],
            rule['ventanaMinutos'],
            key: rule['clave'] ?? '',
          ),
      ],
      alerts: alerts['activo'],
      threshold: alerts['umbral'],
      minutes: alerts['ventanaMinutos'],
      cooldown: alerts['cooldownMinutos'],
      recipients: (alerts['correos'] as List).length,
      exceptions: (d['ipsExcluidas'] as List? ?? []).length,
      telemetry: status['habilitado'],
      connected: status['conectado'],
      updated: DateTime.tryParse(d['actualizadoEl'] ?? '')?.toLocal(),
    );
  }
}
