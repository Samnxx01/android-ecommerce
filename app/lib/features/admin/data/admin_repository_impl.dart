import 'package:dio/dio.dart';

import '../../../core/network/bearer_session.dart';
import '../domain/admin.dart';

class AdminRepositoryImpl implements AdminRepository {
  const AdminRepositoryImpl(this.client, this.session);
  final Dio client;
  final BearerSession session;

  Future<dynamic> _get(String path, String field) async {
    try {
      final result = await client.get<dynamic>(path, options: session.options);
      final body = result.data;
      if (field == 'usuarios' && body is List) return body;
      if (body is! Map || body['ok'] == false || body['success'] == false) {
        throw AdminFailure.unavailable;
      }
      return field == 'usuarios' ? body['data'] ?? body[field] : body[field];
    } on DioException catch (error) {
      throw switch (error.response?.statusCode) {
        401 => AdminFailure.expired,
        403 => AdminFailure.denied,
        _ => AdminFailure.unavailable,
      };
    }
  }

  @override
  Future<AdminEntry> profile() async {
    final user = await _get('/api/registro/sesion/actual', 'usuario');
    if (user is! Map) throw AdminFailure.unavailable;
    return AdminDto.profile(user);
  }

  @override
  Future<List<AdminEntry>> users() async {
    final list = await _get('/api/registro/listarRegistro', 'usuarios');
    if (list is! List) throw AdminFailure.unavailable;
    return list.whereType<Map>().map(AdminDto.user).toList();
  }

  @override
  Future<List<AdminEntry>> products() async {
    final list = await _get('/api/productos/listar', 'data');
    if (list is! List) throw AdminFailure.unavailable;
    return list.whereType<Map>().map(AdminDto.product).toList();
  }
}

abstract final class AdminDto {
  static String _text(dynamic value) =>
      value is String || value is num ? value.toString().trim() : '';

  static AdminEntry _entry(String title, Map<String, dynamic> fields) {
    return AdminEntry(title, {
      for (final entry in fields.entries)
        if (_text(entry.value).isNotEmpty) entry.key: _text(entry.value),
    });
  }

  static AdminEntry profile(Map row) {
    final name = [
      _text(row['nombres'] ?? row['nombre']),
      _text(row['apellidos'] ?? row['apellido']),
    ].where((s) => s.isNotEmpty).join(' ');
    return _entry(name.isEmpty ? 'Mi cuenta' : name, {
      'Correo': row['correo'],
      'Teléfono': row['telefono'] ?? row['celular'],
      'Usuario': row['usuario'],
      'Perfil': row['perfil'],
    });
  }

  static AdminEntry user(Map row) {
    final name = [
      _text(row['nombres'] ?? row['nombre']),
      _text(row['apellidos'] ?? row['apellido']),
    ].where((s) => s.isNotEmpty).join(' ');
    final state = row['estado'];
    return _entry(name.isEmpty ? 'Usuario' : name, {
      'Correo': row['correo'] ?? row['email'],
      'Estado': state is bool ? (state ? 'Activo' : 'Inactivo') : state,
      'Perfil': row['perfil'],
    });
  }

  static AdminEntry product(Map row) {
    final name = _text(row['nombre']);
    final category = row['categoria'];
    return _entry(name.isEmpty ? 'Producto sin nombre' : name, {
      'SKU': row['sku'],
      'Estado': row['estadoCatalogo'],
      'Categoría': category is Map ? category['nombre'] : category,
      'Precio': row['precioFinal'] ?? row['precio'],
      'Moneda': row['moneda'],
      'Código de barras': row['codigoBarras'],
      'Existencias mínimas': row['stockMinimo'],
      'Descripción': row['descripcionCorta'],
    });
  }
}
