import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../domain/login_logo.dart';

class RemoteLoginLogo implements LoginLogo {
  RemoteLoginLogo(this.client);
  final Dio client;

  @override
  Future<Uint8List?> load() async {
    final result = await client.get<dynamic>(
      '/api/config/parametrizacion/listar/logos/coporativo',
    );
    final body = result.data;
    if (body is! Map || body['ok'] == false) return null;
    final logo = body['logo'];
    if (logo is! Map ||
        logo['estadoActivo'] == false ||
        logo['estadoPublico'] == false) {
      return null;
    }
    final data = logo['dataUrl'];
    if (data is String && data.startsWith('data:image/')) {
      return UriData.parse(data).contentAsBytes();
    }
    final encoded = logo['base64'];
    if (encoded is String && encoded.isNotEmpty) return base64Decode(encoded);
    for (final key in ['url', 'imageUrl', 'logoUrl']) {
      final value = logo[key];
      if (value is! String || value.trim().isEmpty) continue;
      final url = Uri.parse(client.options.baseUrl).resolve(value.trim());
      if (url.scheme != 'https' || url.userInfo.isNotEmpty) continue;
      final response = await client.getUri<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data!);
    }
    return null;
  }
}
