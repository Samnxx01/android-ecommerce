import 'package:flutter/foundation.dart';

import '../../cart/domain/guest_billing.dart';
import '../domain/inventory.dart';
import '../domain/manual_sale.dart';

class ManualSaleViewModel extends ChangeNotifier {
  ManualSaleViewModel(this.sale, this.validate, this.authorized);
  final RegisterSale sale;
  final Future<bool> Function() validate;
  final bool Function() authorized;
  final List<SaleLine> items = [];
  SaleCatalog? catalog;
  SalePayment? payment;
  GuestBilling? customer;
  SaleReceipt? receipt;
  String? error;
  bool busy = false, uncertain = false, _closed = false;

  Future<void> run(Future<void> Function() task) async {
    if (busy || _closed || receipt != null || uncertain) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      if (!authorized()) throw InventoryFailure.denied;
      await task();
    } catch (e) {
      if (_closed) return;
      error = switch (e) {
        FormatException() => e.message,
        InventoryFailure.expired => 'La sesión debe validarse.',
        InventoryFailure.denied => 'No tienes permiso para registrar ventas.',
        InventoryFailure.invalid =>
          'Revisa los productos, el pago y la facturación.',
        InventoryFailure.conflict =>
          'Actualiza las existencias antes de continuar.',
        _ =>
          uncertain
              ? 'Resultado sin confirmar. Revisa los pedidos antes de repetir la venta.'
              : 'No se pudo consultar la información de venta.',
      };
      if (e == InventoryFailure.expired) await validate();
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> load() => run(() async {
    catalog = await sale.repository.catalog(sale.scope);
  });
  Future<void> checkout(
    String cash,
    Future<bool> Function(SaleQuote) confirm,
  ) => run(() async {
    final method = payment;
    final billing = customer;
    if (method == null || billing == null) {
      throw const FormatException(
        'Selecciona el medio de pago y completa la facturación.',
      );
    }
    final snapshot = List<SaleLine>.unmodifiable(items);
    final quote = await sale.quote(snapshot);
    if (_closed || !authorized()) return;
    final received = method.cash ? int.tryParse(cash.trim()) : null;
    if (method.cash && (received == null || received < quote.total)) {
      throw FormatException(
        'Total ${quote.total}. Ingresa suficiente efectivo en pesos enteros.',
      );
    }
    if (!await confirm(quote) || _closed || !authorized()) return;
    try {
      receipt = await sale.submit(snapshot, method, billing, quote, received);
    } catch (e) {
      uncertain =
          e == InventoryFailure.unavailable ||
          e is! InventoryFailure && e is! FormatException;
      rethrow;
    }
  });
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
