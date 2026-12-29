import 'dart:math';

import 'package:dio/dio.dart';

import '../../../core/network/bearer_session.dart';
import '../domain/cart.dart';

class CartRemote implements CartRepository, SaleAttribution {
  @override
  String? guestId;
  @override
  void clearLink()=>guestId=null;

  @override
  Future<void> applyLink(String input) async {
    final uri=Uri.tryParse(input.trim());
    final code=uri?.queryParameters['at']??'';
    if(uri==null ||uri.scheme!='https'||uri.origin!='https://mabsbygabs.com'||uri.userInfo.isNotEmpty||
      !const {'/public/render/home','/productos'}.contains(uri.path)||
      !RegExp(r'^[a-zA-Z0-9_-]{1,256}$').hasMatch(code))throw CartFailure.rejected;
    final res=await client.get<dynamic>('/api/referido/attribution/resolve/$code',options:Options(followRedirects:false));
    final body=res.data;
    final data=body is Map && body['ok']!=false && body['success']!=false?body['data']:null;
    if(data is! Map || data['pipeline']=='referidos'|| data['redirectTo']=='referidos'||
       (data['pipeline']!='venta' && data['pipelineB']!=true)||
       (data['linkCode']!=null && data['linkCode']!=code))throw CartFailure.rejected;
    final id=data['guestSessionId'];
    if(id is! String ||id==sessionId|| !RegExp(r'^[a-zA-Z0-9_.:-]{1,256}$').hasMatch(id))throw CartFailure.rejected;
    guestId=id;
  }

  CartRemote(this.client, this.session) : sessionId = _newId();
  final Dio client;
  final BearerSession? session;
  final String sessionId;

  static String _newId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = bytes[6] & 15 | 64;
    bytes[8] = bytes[8] & 63 | 128;
    return [
      for (var i = 0; i < 16; i++)
        '${const {4, 6, 8, 10}.contains(i) ? '-' : ''}${bytes[i].toRadixString(16).padLeft(2, '0')}',
    ].join();
  }

  static String _id(String id) {
    if (id.trim().isEmpty || id == '.' || id == '..') {
      throw CartFailure.rejected;
    }
    return Uri.encodeComponent(id);
  }

  @override
  Future<Cart> fetch() => _request('GET', '');
  @override
  Future<Cart> add(
    String? cartId,
    String productId,
    int quantity,
    Shade? shade,
  ) => _request(
    'POST',
    cartId == null || cartId.isEmpty ? '/items' : '/${_id(cartId)}/items',
    {
      'productoId': productId,
      'cantidad': quantity,
      if (shade != null)
        'color': {
          'name': shade.name,
          'pantone': shade.value,
          'hex': shade.value,
        },
    },
  );
  @override
  Future<Cart> change(String cartId, String itemId, int quantity) => _request(
    'PUT',
    '/${_id(cartId)}/items/${_id(itemId)}',
    {'cantidad': quantity},
  );
  @override
  Future<Cart> remove(String cartId, String itemId) =>
      _request('DELETE', '/${_id(cartId)}/items/${_id(itemId)}');

  Future<Cart> _request(
    String method,
    String path, [
    Map<String, dynamic>? data,
  ]) async {
    try {
      final options = session?.options ?? Options(followRedirects: false);
      options.method = method;
      options.headers = {...?options.headers, 'x-session-id': sessionId, 'x-guest-session-id': ?guestId};
      final response = await client.request<dynamic>(
        '/api/carrito$path',
        options: options,
        data: data,
      );
      final body = response.data;
      if (body is! Map || body['ok'] == false || body['success'] == false) {
        throw CartFailure.rejected;
      }
      return CartDto.parse(body['data']);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 && session != null) throw CartFailure.expired;
      if (status == 403) throw CartFailure.forbidden;
      if (status != null && status >= 400 && status < 500) {
        throw CartFailure.rejected;
      }
      throw CartFailure.unavailable;
    }
  }
}

abstract final class CartDto {
  static String id(Map row) {
    final value = row['_id'] ?? row['iud'] ?? row['id'];
    if (value is! String || value.trim().isEmpty) throw CartFailure.unavailable;
    return value;
  }

  static num? number(dynamic value) {
    final n = num.tryParse('$value');
    return n != null && n.isFinite ? n : null;
  }

  static Cart parse(dynamic raw) {
    if (raw is! Map || raw['items'] is! List) throw CartFailure.unavailable;
    final lines = <CartLine>[];
    for (final item in raw['items'] as List) {
      if (item is! Map) throw CartFailure.unavailable;
      final quantity = int.tryParse('${item['cantidad']}');
      if (quantity == null || quantity < 1) throw CartFailure.unavailable;
      final stock = number(item['stockDisponible'])?.toInt();
      final limit = number(item['cantidadMaxima'])?.toInt();
      lines.add(
        CartLine(
          id(item),
          item['nombre']?.toString() ?? 'Producto',
          quantity,
          number(item['totalConImpuestos'] ?? item['subtotalNeto']),
          shade: (item['colorNombre'] ?? item['colorPantone'] ?? '').toString(),
          available: item['stockSuficiente'] != false,
          limit: stock == null
              ? limit
              : limit == null
              ? stock
              : min(stock, limit),
        ),
      );
    }
    // A guest has no persisted cart until the first item is added.
    final rawId = raw['_id'] ?? raw['iud'] ?? raw['id'];
    return Cart(
      lines.isEmpty && (rawId == null || rawId == '') ? '' : id(raw),
      lines,
      raw['moneda'] is String ? raw['moneda'] : '',
      number(raw['total'] ?? raw['totalConImpuestos']),
    );
  }
}
