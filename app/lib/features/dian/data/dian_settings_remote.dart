import 'dart:math';

import '../../governance/data/governance_repository.dart';
import '../../governance/domain/governance.dart';
import '../domain/dian_settings.dart';

const _path = '/api/dian/configuracion';
const _issuer = [
  'nit',
  'dv',
  'razonSocial',
  'tipoPersona',
  'regimen',
  'direccion',
  'municipioCodigo',
  'ciudad',
  'codigoPostal',
  'correoRecepcion',
];
const _software = [
  'nombre',
  'softwareId',
  'testSetId',
  'urlServicio',
  'proveedorTecnologico',
];
const _certificate = ['referencia', 'vence', 'huella'];
const _resolution = [
  'tipoDocumento',
  'numeroResolucion',
  'fechaResolucion',
  'prefijo',
  'rangoDesde',
  'rangoHasta',
  'vigenciaDesde',
  'vigenciaHasta',
  'secuenciaCodigo',
  'modoNumeracion',
  'alertaPorcentajeRango',
  'alertaDiasVencimiento',
];
const _reception = ['toleranciaValores', 'diasMaximosAntiguedadDocumento'];

String _text(dynamic v) => v is num || v is String ? v.toString().trim() : '';
String _date(dynamic v) => _text(v).split('T').first;
Map _object(dynamic v) => v is Map ? v : throw DianFailure.invalid;
List _rows(dynamic v) => v is List ? v : throw DianFailure.invalid;
DianFields _pick(Map source, List<String> keys) => {
  for (final k in keys)
    if (source[k] != null) k: _text(source[k]),
};
String? _optional(String? value) =>
    value == null || value.isEmpty ? null : value;

// The public DTO never retains a PIN, certificate file, password or technical key.
DianSettings decodeSettings(dynamic value) {
  if (value == null) return DianSettings();
  final row = _object(value);
  final version = int.tryParse(_text(row['version']));
  if (version == null ||
      version <= 0 ||
      !const {'HABILITACION', 'PRODUCCION'}.contains(row['ambiente'])) {
    throw DianFailure.invalid;
  }
  final issuer = _object(row['emisor']);
  final software = _object(row['software'] ?? {});
  final cert = _object(row['certificado'] ?? {});
  final reception = _object(row['recepcion'] ?? {});
  final c = DianSettings(
    version: version,
    hasPin: software['pinConfigurado'] == true,
    hasCertificate: cert['configurado'] == true,
  );
  c.general.addAll({
    'ambiente': row['ambiente'] as String,
    'vigenteDesde': _date(row['vigenteDesde']),
    'versionAnexoTecnico': _text(
      _object(row['catalogos'] ?? {})['versionAnexoTecnico'],
    ),
  });
  c.issuer.addAll(_pick(issuer, _issuer));
  c.issuer['responsabilidadesFiscales'] = _rows(
    issuer['responsabilidadesFiscales'] ?? [],
  ).map(_text).join(', ');
  c.software.addAll(_pick(software, _software));
  c.certificate.addAll(_pick(cert, _certificate));
  c.reception.addAll(_pick(reception, _reception));
  for (final k in receptionChecks.keys) {
    if (reception[k] is bool) c.checks[k] = reception[k] as bool;
  }
  for (final raw in _rows(row['resoluciones'] ?? [])) {
    final r = _object(raw);
    final values = _pick(r, _resolution);
    if (!documentTypes.containsKey(values['tipoDocumento'])) {
      throw DianFailure.invalid;
    }
    for (final k in ['fechaResolucion', 'vigenciaDesde', 'vigenciaHasta']) {
      values[k] = _date(r[k]);
    }
    c.resolutions.add(
      DianResolution(
        values: values,
        active: r['activa'] != false,
        hasKey: r['claveTecnicaConfigurada'] == true,
      ),
    );
  }
  return c;
}

Map<String, dynamic> _encodeResolution(DianResolution r) {
  final f = r.fields;
  return {
    ..._pick(f, _resolution),
    'activa': r.active,
    for (final k in [
      'rangoDesde',
      'rangoHasta',
      'alertaPorcentajeRango',
      'alertaDiasVencimiento',
    ])
      k: num.parse(f[k]!),
    'fechaResolucion': _optional(f['fechaResolucion']),
    'secuenciaCodigo': _optional(f['secuenciaCodigo']),
  };
}

// Omitted secrets inherit the previous value on the server. An empty string deletes it.
Map<String, dynamic> encodeSettings(DianSettings c) => {
  'ambiente': c.general['ambiente'],
  'vigenteDesde': c.general['vigenteDesde'],
  'emisor': {
    ..._pick(c.issuer, _issuer),
    'responsabilidadesFiscales': (c.issuer['responsabilidadesFiscales'] ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(),
  },
  'software': {
    ..._pick(c.software, _software),
    'proveedorTecnologico': _optional(c.software['proveedorTecnologico']),
  },
  'certificado': _pick(c.certificate, _certificate),
  'resoluciones': c.resolutions.map(_encodeResolution).toList(),
  'recepcion': {
    ...c.checks,
    'toleranciaValores': num.parse(c.reception['toleranciaValores']!),
    'diasMaximosAntiguedadDocumento': int.tryParse(
      c.reception['diasMaximosAntiguedadDocumento'] ?? '',
    ),
  },
  'catalogos': {'versionAnexoTecnico': c.general['versionAnexoTecnico'] ?? ''},
};

class DianSettingsRemote implements DianSettingsRepository {
  const DianSettingsRemote(this.api);
  final GovernanceRemote api;
  Future<T> _request<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on GovernanceFailure catch (e) {
      throw switch (e) {
        GovernanceFailure.unauthorized => DianFailure.expired,
        GovernanceFailure.denied => DianFailure.denied,
        GovernanceFailure.invalid => DianFailure.invalid,
        GovernanceFailure.conflict => DianFailure.conflict,
        _ => DianFailure.unavailable,
      };
    }
  }

  Future<dynamic> _data(
    String view,
    String suffix, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    String? key,
  }) async {
    final response = _object(
      await api.requestPath(
        view,
        '$_path$suffix',
        method: body == null ? 'GET' : 'POST',
        query: query,
        body: body,
        idempotencyKey: key,
      ),
    );
    if (!response.containsKey('data')) throw DianFailure.invalid;
    return response['data'];
  }

  @override
  Future<bool> canWrite(String view) =>
      _request(() async => (await api.methodsFor(view)).contains('POST'));

  @override
  Future<DianSettings> load(String view) =>
      _request(() async => decodeSettings(await _data(view, '')));

  @override
  Future<DianSettings> save(String view, DianSettings draft) =>
      _request(() async {
        draft.validate();
        final random = Random.secure();
        final key = List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        final saved = await _data(
          view,
          '',
          body: encodeSettings(draft),
          key: key,
        );
        if (saved == null) throw DianFailure.unavailable;
        final result = decodeSettings(saved);
        if (result.version! <= (draft.version ?? 0)) throw DianFailure.conflict;
        return result;
      });

  @override
  Future<List<DianVersion>> versions(String view) => _request(() async {
    final rows = _rows(await _data(view, '/versiones', query: {'limit': 50}));
    return [
      for (final r in rows.whereType<Map>())
        (
          version: int.tryParse(_text(r['version'])) ?? 0,
          date: _date(r['vigenteDesde']),
          environment: _text(r['ambiente']),
          nit: _text(r['emisorNit']),
        ),
    ];
  });

  List<String> _messages(dynamic v) =>
      _rows(v ?? [])
          .map((m) => _text(m is Map ? m['mensaje'] : m))
          .where((s) => s.isNotEmpty)
          .toList();
  @override
  Future<List<String>> alerts(String view) => _request(() async {
    final rows = _rows(await _data(view, '/alertas'));
    return [
      for (final r in rows.whereType<Map>())
        for (final m in _messages(r['alertas']))
          '${_text(r["prefijo"])}${_text(r["numeroResolucion"])} · $m',
    ];
  });

  @override
  Future<DianCheck> check(String view, String type, int number) =>
      _request(() async {
        if (!documentTypes.containsKey(type) || number < 0) {
          throw DianFailure.invalid;
        }
        final r = _object(
          await _data(
            view,
            '/resoluciones/$type/validar-numero',
            body: {'numero': number},
          ),
        );
        if (r['valido'] is! bool) throw DianFailure.invalid;
        return (
          valid: r['valido'] == true,
          messages: [..._messages(r['errores']), ..._messages(r['alertas'])],
        );
      });
}
