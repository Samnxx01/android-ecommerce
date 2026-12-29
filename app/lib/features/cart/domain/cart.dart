class CartLine {
  const CartLine(
    this.id,
    this.name,
    this.quantity,
    this.amount, {
    this.shade = '',
    this.available = true,
    this.limit,
  });
  final String id, name, shade;
  final int quantity;
  final num? amount;
  final bool available;
  final int? limit;
  bool get canIncrease => available && (limit == null || quantity < limit!);
}

class Cart {
  const Cart(this.id, this.lines, this.currency, this.total);
  final String id, currency;
  final List<CartLine> lines;
  final num? total;
  int get count => lines.fold(0, (n, line) => n + line.quantity);
  bool get canCheckout =>
      lines.isNotEmpty &&
      lines.every(
        (line) =>
            line.available &&
            (line.limit == null || line.quantity <= line.limit!),
      );
}

class Shade {
  const Shade(this.name, this.value);
  final String name, value;
}

enum CartFailure implements Exception {
  expired,
  forbidden,
  rejected,
  unavailable,
}

abstract interface class SaleAttribution {
  String? get guestId;
  Future<void> applyLink(String input);
  void clearLink();
}

abstract interface class CartRepository {
  Future<Cart> fetch();
  Future<Cart> add(
    String? cartId,
    String productId,
    int quantity,
    Shade? shade,
  );
  Future<Cart> change(String cartId, String itemId, int quantity);
  Future<Cart> remove(String cartId, String itemId);
}
