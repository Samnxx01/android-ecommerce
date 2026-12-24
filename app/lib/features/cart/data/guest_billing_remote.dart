import 'package:dio/dio.dart';

import '../../../core/network/bearer_session.dart';
import '../domain/cart.dart';
import '../domain/guest_billing.dart';

String _text(Object? value) => value?.toString().trim() ?? '';

extension BillingPayload on GuestBilling {
  Map<String, Object> toJson() => {
    'esTerceroAlterno': alternate,
    if (customerId.isNotEmpty) 'terceroId': customerId,
    'tipoPersona': company ? 'JURIDICA' : 'NATURAL',
    'tipoDocumento': documentType,
    'numeroDocumento': number,
    if (company) ...{
      'razonSocial': name,
      'dv': checkDigit,
    } else
      'nombreCompleto': name,
    'email': email,
    'telefono': phone,
    'direccion': address,
    'departamento': department.name,
    'departamentoId': department.id,
    'ciudad': city.name,
    'ciudadId': city.id,
    'pais': 'CO',
  };
}

GuestBilling billingFromJson(Map data) {
  final company = data['tipoPersona'] == 'JURIDICA';
  return GuestBilling(
    documentType: _text(data['tipoDocumento']),
    number: _text(data['numeroDocumento']),
    company: company,
    name: _text(data[company ? 'razonSocial' : 'nombreCompleto']),
    checkDigit: _text(data['dv']),
    customerId: _text(data['terceroId'] ?? data['iud']),
    email: _text(data['email']),
    phone: _text(data['telefono']),
    address: _text(data['direccion']),
    department: (
      id: _text(data['departamentoId']),
      name: _text(data['departamento']),
    ),
    city: (id: _text(data['ciudadId']), name: _text(data['ciudad'])),
  );
}

class GuestBillingRemote implements GuestBillingRepository {
  GuestBillingRemote(this.client, this.session);
  final Dio client;
  final BearerSession? session;

  Future<Map> _request(
    String path, {
    Map<String, String>? body,
    Map<String, String>? query,
    bool authenticated = false,
  }) async {
    final options = authenticated
        ? session!.options
        : Options(followRedirects: false);
    options.method = body == null ? 'GET' : 'POST';
    final response = await client.request<dynamic>(
      path,
      options: options,
      data: body,
      queryParameters: query,
    );
    final data = response.data;
    if (data is! Map || data['ok'] == false || data['success'] == false) {
      throw CartFailure.unavailable;
    }
    return data;
  }

  @override
  Future<BillingCatalog> catalog() async {
    final result = await _request('/api/carrito/catalogos/facturacion');
    final data = result['data'] ?? result;
    if (data is! Map ||
        data['tiposDocumento'] is! List ||
        data['departamentos'] is! List) {
      throw CartFailure.unavailable;
    }
    final documents = <String, BillingDocument>{};
    for (final row in (data['tiposDocumento'] as List).whereType<Map>()) {
      final code = _text(row['codigo']);
      if (code.isEmpty) continue;
      final rule = row['validacion'] is Map
          ? row['validacion'] as Map
          : const {};
      final min = int.tryParse(_text(rule['minLength'])) ?? 1;
      final max = int.tryParse(_text(rule['maxLength'])) ?? 30;
      if (min < 1 || max < min) continue;
      documents[code] = BillingDocument(
        code,
        _text(row['nombre'] ?? code),
        min: min,
        max: max,
        numeric: rule['soloNumeros'] == true,
        description: _text(rule['descripcion']),
      );
    }
    final departments = <BillingDepartment>[];
    for (final row in (data['departamentos'] as List).whereType<Map>()) {
      final id = _text(row['departamentoId']);
      final name = _text(row['nombre']);
      if (id.isEmpty || name.isEmpty || row['ciudades'] is! List) continue;
      final cities = <Location>{
        for (final c in (row['ciudades'] as List).whereType<Map>())
          if (_text(c['ciudadId']).isNotEmpty && _text(c['nombre']).isNotEmpty)
            (id: _text(c['ciudadId']), name: _text(c['nombre'])),
      };
      if (cities.isNotEmpty) {
        departments.add((
          location: (id: id, name: name),
          cities: cities.toList(),
        ));
      }
    }
    if (documents.isEmpty || departments.isEmpty) throw CartFailure.unavailable;
    return (documents: documents.values.toList(), departments: departments);
  }

  @override
  Future<BillingIdentity?> account() async {
    if (session == null) return null;
    final response = await _request(
      '/api/terceros/mi-contexto-facturacion',
      authenticated: true,
    );
    final context = response['data'];
    if (context is! Map) throw CartFailure.unavailable;
    final data = context['datosFacturacion'];
    if (data is! Map) return null;
    return (data: billingFromJson(data), locked: true);
  }

  @override
  Future<BillingChallenge> lookup(String number) async {
    final response = await _request(
      '/api/terceros/buscar',
      query: {'numeroDocumento': number},
    );
    if (response['requiereVerificacion'] is! bool &&
        response['encontrado'] != false) {
      throw CartFailure.unavailable;
    }
    return (
      required: response['requiereVerificacion'] == true,
      maskedEmail: _text(response['correoEnmascarado']),
    );
  }

  @override
  Future<String> sendCode(String number) async {
    final response = await _request(
      '/api/terceros/verificacion/solicitar',
      body: {'numeroDocumento': number},
    );
    return _text(response['correoEnmascarado']);
  }

  @override
  Future<BillingIdentity> verify(String number, String code) async {
    final response = await _request(
      '/api/terceros/verificacion/validar',
      body: {'numeroDocumento': number, 'codigo': code},
    );
    if (response['encontrado'] != true || response['data'] is! Map) {
      throw CartFailure.rejected;
    }
    return (
      data: billingFromJson(response['data'] as Map),
      locked: response['edicionIdentidadBloqueada'] == true,
    );
  }
}
