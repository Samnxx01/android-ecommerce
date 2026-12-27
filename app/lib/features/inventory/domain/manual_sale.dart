import '../../cart/domain/guest_billing.dart';
import 'inventory.dart';

typedef SaleProduct = ({
  String id,
  String sku,
  num available,
  String label,
  Map<String, String> colors,
});
typedef SalePayment = ({String code, String label, bool cash});
typedef SaleCatalog = ({
  List<SaleProduct> products,
  List<SalePayment> payments,
});
typedef SaleLine = ({SaleProduct product, int units, String? color});
typedef SaleQuote = ({num subtotal, num taxes, num total});
typedef SaleReceipt = ({String reference, String link, String change});

abstract interface class ManualSalesRepository {
  Future<SaleCatalog> catalog(InventoryScope scope);
  Future<SaleQuote> preview(InventoryScope scope, List<SaleLine> items);
  Future<SaleReceipt> register(
    InventoryScope scope,
    List<SaleLine> items,
    SalePayment payment,
    GuestBilling billing,
    int? received,
  );
}

class RegisterSale {
  const RegisterSale(this.repository, this.scope);
  final ManualSalesRepository repository;
  final InventoryScope scope;

  Future<SaleQuote> quote(List<SaleLine> items) {
    if (scope.area != InventoryArea.sales) throw InventoryFailure.denied;
    if (items.isEmpty) {
      throw const FormatException('Agrega productos a la venta.');
    }
    final quantities = <String, int>{};
    for (final item in items) {
      final sku = item.product.sku;
      quantities[sku] = (quantities[sku] ?? 0) + item.units;
      if (quantities[sku]! > item.product.available) {
        throw FormatException('Stock insuficiente de $sku.');
      }
      if (item.units < 1 || item.product.id.isEmpty) {
        throw const FormatException('Revisa las cantidades.');
      }
      if (item.product.colors.isNotEmpty &&
          !item.product.colors.containsKey(item.color)) {
        throw const FormatException('Selecciona el color.');
      }
    }
    return repository.preview(scope, items);
  }

  Future<SaleReceipt> submit(
    List<SaleLine> items,
    SalePayment payment,
    GuestBilling billing,
    SaleQuote quote,
    int? received,
  ) {
    if (scope.area != InventoryArea.sales ||
        items.isEmpty ||
        payment.code.isEmpty ||
        !quote.total.isFinite ||
        quote.total <= 0) {
      throw InventoryFailure.invalid;
    }
    if (payment.cash && (received == null || received < quote.total)) {
      throw const FormatException('El efectivo recibido debe cubrir el total.');
    }
    return repository.register(
      scope,
      items,
      payment,
      billing,
      payment.cash ? received : null,
    );
  }
}
