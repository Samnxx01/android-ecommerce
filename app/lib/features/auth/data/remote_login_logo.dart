import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute;

import '../../../core/network/backend.dart';
import '../domain/login_logo.dart';

class RemoteLoginLogo implements LoginLogo {
  RemoteLoginLogo(this.client, {this.cacheDuration = Duration.zero});
  final Duration cacheDuration;
  Future<Uint8List?>? _pending;
  Uint8List? _cached;
  final _age = Stopwatch();
  final Dio client;

  Future<Map?>? _branding;
  final _brandingAge = Stopwatch();

  Future<Map?> _widgets() async {
    final body = (await client.get<dynamic>(
      '/api/config/parametrizacion/widget/branding/publico',
    )).data;
    if (body is! Map || body['ok'] == false) return null;
    final data = body['data'] ?? body;
    if (data is! Map) return null;
    final branding = data['branding'] ?? data;
    if (branding is! Map) return null;
    final widgets = branding['widgets'];
    if (widgets is! Map) return null;
    return widgets;
  }

  @override
  Future<Uri?> background({bool loading = false}) async {
    if (_branding == null || _brandingAge.elapsed >= cacheDuration) {
      _brandingAge
        ..reset()
        ..start();
      _branding = _widgets();
    }
    Map? widgets;
    try {
      widgets = await _branding;
    } on DioException {
      _branding = null;
      return null;
    }
    final background =
        widgets?[loading ? 'loadingBackground' : 'loginBackground'];
    if (background is! Map || background['enabled'] == false) return null;
    final raw = background['imageUrl'];
    return raw is String ? backendMedia(client.options.baseUrl, raw) : null;
  }

  @override
  Future<Uint8List?> load() {
    if (_cached != null && _age.elapsed < cacheDuration) {
      return Future.value(_cached);
    }
    return _pending ??= _fetch()
        .then((bytes) {
          _cached = bytes;
          _age
            ..reset()
            ..start();
          return bytes;
        })
        .whenComplete(() => _pending = null);
  }

  Future<Uint8List?> _fetch() async {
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
    final encoded = logo['base64'];
    if (encoded is String && encoded.isNotEmpty) {
      return compute(base64Decode, encoded);
    }
    final data = logo['dataUrl'];
    if (data is String && data.startsWith('data:image/')) {
      return UriData.parse(data).contentAsBytes();
    }
    for (final key in ['url', 'imageUrl', 'logoUrl']) {
      final value = logo[key];
      if (value is! String || value.trim().isEmpty) continue;
      final url = backendMedia(client.options.baseUrl, value);
      if (url == null) continue;
      final response = await client.getUri<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data!);
    }
    return null;
  }
}
