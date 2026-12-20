import 'cart.dart';
import 'guest_billing.dart';

bool isWompiCheckout(Uri url) =>
    url.scheme == 'https' &&
    url.host == 'checkout.wompi.co' &&
    url.port == 443 &&
    url.userInfo.isEmpty;

typedef Payment = ({Uri url, String reference});

abstract interface class CheckoutRepository {
  GuestBillingRepository get billing;
  Future<String?> siteKey();
  Future<Payment> start(Cart cart, GuestBilling billing, String? token);
  Future<String> status(String cartId, String reference);
}

class CheckoutFailure implements Exception {
  const CheckoutFailure(this.message);
  final String message;
}
