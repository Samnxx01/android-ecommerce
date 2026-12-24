import '../../cart/data/guest_billing_remote.dart';
import '../../governance/data/governance_repository.dart';
import '../../governance/data/governance_dto.dart';
import '../../governance/domain/governance.dart';
import '../domain/office.dart';

abstract final class OfficeDto {
  static String text(dynamic value) => GovernanceDto.text(value);
  static OfficeRecord parse(Map row, OfficeModule module) {
    final id = GovernanceDto.id(row);
    if (module == OfficeModule.thirdParties) {
      final person = billingFromJson(row);
      return OfficeRecord(
        id,
        person.name,
        active: row['estado'] == true,
        person: person,
      );
    }
    final content = row['contenido'];
    if (content is! Map) throw GovernanceFailure.invalid;
    final values = <String, String>{};
    for (final key in OfficeRecord.fields.keys) {
      dynamic current = content;
      for (final part in key.split('.')) {
        current = current is Map ? current[part] : null;
      }
      values[key] = text(current);
    }
    void readList(String section, String key, List<String> fields) {
      final part = content[section];
      final items = part is Map ? part[key] : null;
      if (items is List) {
        for (final (index, value) in items.indexed) {
          if (value is! Map) throw GovernanceFailure.invalid;
          for (final field in fields) {
            values['$section.$key.$index.$field'] = text(value[field]);
          }
        }
      }
    }

    readList('resumen', 'parrafos', ['texto']);
    readList('flujo', 'pasos', ['titulo', 'descripcion']);
    return OfficeRecord(
      id,
      text(row['nombre']),
      active: row['activo'] == true,
      content: values,
    );
  }

  static Map<String, dynamic> business(OfficeRecord record) {
    final fields = record.content;
    Map<String, dynamic> section(String prefix) => {
      for (final key in OfficeRecord.fields.keys)
        if (key.startsWith('$prefix.') &&
            key.split('.').length == prefix.split('.').length + 1)
          key.split('.').last: fields[key]?.trim() ?? '',
    };
    List<Map<String, String>> items(String prefix, List<String> keys) => [
      for (int i = 0; fields.containsKey('$prefix.$i.${keys.first}'); i++)
        {for (final key in keys) key: fields['$prefix.$i.$key']?.trim() ?? ''},
    ];
    return {
      'nombre': record.name.trim(),
      'contenido': {
        'hero': section('hero'),
        'resumen': {
          ...section('resumen'),
          'parrafos': items('resumen.parrafos', ['texto']),
        },
        'flujo': {
          ...section('flujo'),
          'pasos': items('flujo.pasos', ['titulo', 'descripcion']),
        },
        'cta': {
          ...section('cta'),
          'botonPrimario': section('cta.botonPrimario'),
          'botonSecundario': section('cta.botonSecundario'),
        },
      },
    };
  }
}

class OfficeRemote implements OfficeRepository {
  const OfficeRemote(this.remote);
  final GovernanceRemote remote;
  static const parties = '/api/terceros/admin',
      business = '/api/modelo-negocio';
  @override
  Future<OfficeResult> load(
    OfficeModule module,
    String path,
    String search,
    int page,
  ) async {
    if (module == OfficeModule.invoice) throw GovernanceFailure.invalid;
    final people = module == OfficeModule.thirdParties;
    final result = await remote.requestPath(
      path,
      people ? parties : business,
      query: people
          ? {'page': page, 'limit': 20, if (search.isNotEmpty) 'q': search}
          : null,
    );
    if (result is! Map) throw GovernanceFailure.invalid;
    final items = result[people ? 'data' : 'items'];
    if (items is! List) throw GovernanceFailure.invalid;
    final records = items
        .whereType<Map>()
        .map((row) => OfficeDto.parse(row, module))
        .toList();
    final methods = <String>{};
    try {
      final response = await remote.requestPath(
        path,
        '/api/seguridad/rutas/mis-acciones',
        query: {'paths': path},
      );
      final allowed = GovernanceDto.data(response)['metodos'];
      if (allowed is List) {
        methods.addAll(allowed.whereType<String>().map((m) => m.toUpperCase()));
      }
    } on GovernanceFailure catch (e) {
      if (e == GovernanceFailure.unauthorized) rethrow;
    }
    return (
      records: records,
      total: int.tryParse('${result['total']}') ?? records.length,
      methods: methods,
    );
  }

  @override
  Future<void> save(
    OfficeModule module,
    String path,
    OfficeAction action,
    OfficeRecord record,
  ) async {
    final people = module == OfficeModule.thirdParties;
    if (module == OfficeModule.invoice ||
        (action == OfficeAction.create
            ? record.id.isNotEmpty
            : {'', '.', '..'}.contains(record.id))) {
      throw GovernanceFailure.invalid;
    }
    var endpoint = people ? parties : business;
    if (action != OfficeAction.create) {
      endpoint += '/${Uri.encodeComponent(record.id)}';
    }
    Map<String, dynamic>? body;
    switch (action) {
      case OfficeAction.create:
      case OfficeAction.update:
        if (people) {
          if (record.person == null) throw GovernanceFailure.invalid;
          body = record.person!.toJson()
            ..remove('esTerceroAlterno')
            ..remove('terceroId');
        } else {
          body = OfficeDto.business(record);
        }
      case OfficeAction.activate:
      case OfficeAction.deactivate:
        if (people) {
          endpoint += '/estado';
          body = {'estado': action == OfficeAction.activate};
        } else if (action == OfficeAction.activate) {
          endpoint += '/activar';
        } else {
          throw GovernanceFailure.invalid;
        }
      case OfficeAction.delete:
        if (people || record.active) throw GovernanceFailure.invalid;
    }
    await remote.requestPath(path, endpoint, method: action.method, body: body);
  }

  @override
  Future<InvoiceResult> consult(
    String path,
    InvoiceQuery query,
    String input,
  ) async {
    final value = query.validate(input);
    final endpoint = switch (query) {
      InvoiceQuery.cufe => '/api/dian/consultar/$value',
      InvoiceQuery.zip => '/api/dian/test/estado/$value',
      InvoiceQuery.xml => '/api/dian/consultar/xml',
      InvoiceQuery.history => '/api/dian/trazabilidad/cufe/$value',
    };
    final xml = query == InvoiceQuery.xml;
    final result = await remote.requestPath(
      path,
      endpoint,
      method: xml ? 'POST' : 'GET',
      body: xml ? {'xml': value} : null,
    );
    return invoiceDetails(result);
  }
}

/// Only business fields are rendered. XML and provider payloads stay out of the UI.
InvoiceResult invoiceDetails(dynamic response) {
  const labels = <String, String>{
    'esValida': 'Válida',
    'codigoEstado': 'Código',
    'mensajeError': 'Error',
    'estadoAnterior': 'Estado anterior',
    'estadoNuevo': 'Estado nuevo',
    'origen': 'Origen',
    'invoiceNumber': 'Factura',
    'numeroFactura': 'Factura',
    'cufe': 'CUFE',
    'zipKey': 'ZipKey',
    'estado': 'Estado',
    'status': 'Estado',
    'statusCode': 'Código',
    'codigo': 'Código',
    'statusDescription': 'Descripción',
    'statusMessage': 'Mensaje de estado',
    'message': 'Mensaje',
    'msg': 'Mensaje',
    'mensaje': 'Mensaje',
    'descripcion': 'Descripción',
    'isValid': 'Válido',
    'valido': 'Válido',
    'evento': 'Evento',
    'tipoEvento': 'Evento',
    'eventType': 'Evento',
    'tipo': 'Tipo',
    'type': 'Tipo',
    'createdAt': 'Fecha',
    'fecha': 'Fecha',
    'timestamp': 'Fecha',
    'ambiente': 'Ambiente',
    'entorno': 'Entorno',
    'errores': 'Errores',
    'errors': 'Errores',
    'errorMessage': 'Error',
  };
  final rows = <Map<String, String>>[];
  void collect(dynamic raw) {
    if (raw is List) {
      for (final item in raw) {
        collect(item);
      }
    } else if (raw is Map) {
      final fields = <String, String>{};
      for (final entry in labels.entries) {
        final value = raw[entry.key];
        final text = value is bool
            ? (value ? 'Sí' : 'No')
            : value is List
            ? value.whereType<String>().join('\n')
            : GovernanceDto.text(value);
        if (text.isNotEmpty) fields[entry.value] = text;
      }
      if (fields.isNotEmpty) rows.add(fields);
      for (final key in [
        'data',
        'eventos',
        'items',
        'events',
        'resultado',
        'result',
        'dian',
        'respuesta',
        'response',
        'trazabilidad',
      ]) {
        if (raw.containsKey(key)) collect(raw[key]);
      }
    }
  }

  collect(response);
  return rows;
}
