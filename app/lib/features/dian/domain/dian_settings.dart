enum DianFailure implements Exception {
  expired,
  denied,
  invalid,
  conflict,
  unavailable,
}

const documentTypes = {
  'FACTURA_VENTA': 'Factura de venta',
  'NOTA_CREDITO': 'Nota crédito',
  'NOTA_DEBITO': 'Nota débito',
  'DOCUMENTO_SOPORTE': 'Documento soporte',
  'NOTA_AJUSTE_DOCUMENTO_SOPORTE': 'Ajuste de documento soporte',
  'POS': 'POS',
};

const receptionChecks = {
  'validarFirma': 'Validar firma',
  'validarNitReceptor': 'Validar NIT receptor',
  'validarCufeCude': 'Validar CUFE o CUDE',
  'exigirFacturaReferenciadaEnNotas': 'Exigir referencia de factura en notas',
  'bloquearNotasSiFacturaAceptada': 'Bloquear notas de facturas aceptadas',
};

typedef DianFields = Map<String, String>;

void _checkDate(String value) {
  final date = DateTime.tryParse(value);
  if (date == null || date.toIso8601String().split('T').first != value) {
    throw const FormatException('Usa fechas válidas en formato AAAA-MM-DD.');
  }
}

class DianResolution {
  DianResolution({DianFields? values, this.active = true, this.hasKey = false})
    : fields = {
        'tipoDocumento': 'FACTURA_VENTA',
        'modoNumeracion': 'CONSECUTIVO',
        'alertaPorcentajeRango': '90',
        'alertaDiasVencimiento': '30',
        ...?values,
      };
  final DianFields fields;
  final bool hasKey;
  bool active;
  String get type => fields['tipoDocumento']!;
  String get label =>
      '${fields["prefijo"] ?? ""} ${fields["numeroResolucion"] ?? ""}'.trim();
  void validate() {
    if (!documentTypes.containsKey(type) ||
        (fields['numeroResolucion'] ?? '').trim().isEmpty) {
      throw const FormatException(
        'Completa el tipo y número de cada resolución.',
      );
    }
    final start = int.tryParse(fields['rangoDesde'] ?? '') ?? -1;
    final end = int.tryParse(fields['rangoHasta'] ?? '') ?? -1;
    final percent = num.tryParse(fields['alertaPorcentajeRango'] ?? '') ?? -1;
    final days = int.tryParse(fields['alertaDiasVencimiento'] ?? '') ?? -1;
    if (start < 0 ||
        end < start ||
        days < 0 ||
        !percent.isFinite ||
        percent < 0 ||
        percent > 100) {
      throw const FormatException(
        'Revisa los rangos y umbrales de las resoluciones.',
      );
    }
    if ((fields['fechaResolucion'] ?? '').isNotEmpty) {
      _checkDate(fields['fechaResolucion']!);
    }
    _checkDate(fields['vigenciaDesde'] ?? '');
    _checkDate(fields['vigenciaHasta'] ?? '');
    if (fields['vigenciaDesde']!.compareTo(fields['vigenciaHasta']!) > 0) {
      throw const FormatException(
        'El vencimiento debe ser igual o posterior al inicio.',
      );
    }
  }
}

class DianSettings {
  DianSettings({
    this.version,
    this.hasPin = false,
    this.hasCertificate = false,
  });
  final int? version;
  final bool hasPin, hasCertificate;
  final DianFields general = {
    'ambiente': 'HABILITACION',
    'vigenteDesde': DateTime.now().toIso8601String().split('T').first,
  };
  final DianFields issuer = {'tipoPersona': 'JURIDICA'};
  final DianFields software = {},
      certificate = {},
      reception = {'toleranciaValores': '0'};
  final checks = {
    for (final k in receptionChecks.keys)
      k: k != 'bloquearNotasSiFacturaAceptada',
  };
  final resolutions = <DianResolution>[];

  DianSettings copy() {
    final draft = DianSettings(
      version: version,
      hasPin: hasPin,
      hasCertificate: hasCertificate,
    );
    draft.general.addAll(general);
    draft.issuer.addAll(issuer);
    draft.software.addAll(software);
    draft.certificate.addAll(certificate);
    draft.reception.addAll(reception);
    draft.checks.addAll(checks);
    for (final r in resolutions) {
      draft.resolutions.add(
        DianResolution(values: r.fields, active: r.active, hasKey: r.hasKey),
      );
    }
    return draft;
  }

  void validate() {
    if (!RegExp(r'^\d+$').hasMatch(issuer['nit'] ?? '') ||
        !RegExp(r'^\d$').hasMatch(issuer['dv'] ?? '') ||
        (issuer['razonSocial'] ?? '').trim().isEmpty) {
      throw const FormatException(
        'Revisa NIT, dígito de verificación y razón social.',
      );
    }
    _checkDate(general['vigenteDesde'] ?? '');
    final tolerance = num.tryParse(reception['toleranciaValores'] ?? '') ?? -1;
    final days = reception['diasMaximosAntiguedadDocumento'] ?? '';
    if (!tolerance.isFinite ||
        tolerance < 0 ||
        (days.isNotEmpty && (int.tryParse(days) ?? -1) < 0)) {
      throw const FormatException(
        'Revisa la tolerancia y antigüedad de recepción.',
      );
    }
    if (general['ambiente'] == 'PRODUCCION' &&
        (!hasPin || (software['softwareId'] ?? '').isEmpty)) {
      throw const FormatException(
        'Configura el PIN y el identificador de software antes de activar producción.',
      );
    }
    for (final row in resolutions) {
      row.validate();
    }
  }
}

typedef DianVersion = ({
  int version,
  String date,
  String environment,
  String nit,
});
typedef DianCheck = ({bool valid, List<String> messages});

abstract interface class DianSettingsRepository {
  Future<DianSettings> load(String view);
  Future<bool> canWrite(String view);
  Future<List<DianVersion>> versions(String view);
  Future<List<String>> alerts(String view);
  Future<DianCheck> check(String view, String type, int number);
  Future<DianSettings> save(String view, DianSettings draft);
}

class SaveDianSettings {
  const SaveDianSettings(this.repository);
  final DianSettingsRepository repository;
  Future<DianSettings> call(String view, DianSettings draft) async {
    draft.validate();
    if (!await repository.canWrite(view)) throw DianFailure.denied;
    final current = await repository.load(view);
    if (current.version != draft.version) throw DianFailure.conflict;
    return repository.save(view, draft);
  }
}
