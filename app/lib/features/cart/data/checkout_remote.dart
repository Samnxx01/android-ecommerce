import 'package:dio/dio.dart';

import '../../../core/network/bearer_session.dart';
import '../domain/cart.dart';
import '../domain/checkout.dart';
import '../domain/guest_billing.dart';
import 'guest_billing_remote.dart';

class CheckoutRemote implements CheckoutRepository {
  CheckoutRemote(this.client, this.sessionId, this.session, this.getSiteKey,{this.attribution});
  final SaleAttribution? attribution;
  final Dio client;
  final String sessionId;
  final BearerSession? session;
  final Future<String?> Function() getSiteKey;

  @override
  Future<String?> siteKey() => getSiteKey();

  Future<Map> request(
    String id,
    String path, {
    Map? data,
    Map<String, dynamic>? query,
  }) async {
    if (id.isEmpty || id == '.' || id == '..') throw CartFailure.rejected;
    final options = session?.options ?? Options(followRedirects: false);
    options.headers = {...?options.headers, 'x-session-id': sessionId,'x-guest-session-id': ?attribution?.guestId};
    options.method = data == null ? 'GET' : 'POST';
    try {
      final response = await client.request<dynamic>(
        '/api/carrito/${Uri.encodeComponent(id)}/$path',
        options: options,
        data: data,
        queryParameters: query,
      );
      final body = response.data;
      if (body is! Map || body['ok'] == false || body['success'] == false) {
        throw CartFailure.rejected;
      }
      return body;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 && session != null) {
        throw CartFailure.expired;
      }
      throw CartFailure.unavailable;
    }
  }

  @override
  Future<Payment> start(Cart cart, GuestBilling billing, String? token) async {
    if (!cart.canCheckout || cart.total == null || cart.total! <= 0) {
      throw CartFailure.rejected;
    }
    final checked = await request(
      cart.id,
      'checkout',
      data: {'datosFacturacion': billing.toJson()},
    );
    final updated = checked['carrito'];
    if (updated is! Map ||
        num.tryParse('${updated['total'] ?? updated['totalConImpuestos']}') !=
            cart.total) {
      throw const CheckoutFailure(
        'El total cambió o no se pudo verificar. Vuelve a revisar el carrito.',
      );
    }
    final body = await request(
      cart.id,
      'pago/wompi',
      data: {
        'paymentMethod': 'pse',
        'customer_email': billing.email,
        'turnstileToken': ?token,
      },
    );
    final url = Uri.tryParse('${body['wompiCheckoutUrl']}');
    if (url == null || !isWompiCheckout(url)) {
      throw const CheckoutFailure(
        'El servidor no devolvió un enlace válido de Wompi. Verifica tu pedido.',
      );
    }
    return (
      url: url,
      reference:
          body['reference']?.toString() ??
          url.queryParameters['reference'] ??
          '',
    );
  }

  @override
  late final GuestBillingRepository billing = GuestBillingRemote(
    client,
    session,
  );

  @override
  Future<String> status(String cartId, String reference) async {
    final body = await request(
      cartId,
      'pago/estado',
      query: {if (reference.isNotEmpty) 'reference': reference},
    );
    if (reference.isNotEmpty && body['reference'] != reference) {
      throw CartFailure.unavailable;
    }
    return switch (body['status']) {
      'APPROVED' => 'Pago aprobado',
      'DECLINED' => 'Pago rechazado',
      'VOIDED' => 'Pago anulado',
      'ERROR' => 'Error al procesar el pago',
      _ => 'Pago pendiente de confirmación',
    };
  }
}
