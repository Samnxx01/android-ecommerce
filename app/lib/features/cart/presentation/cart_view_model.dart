import 'package:flutter/foundation.dart';

import '../domain/cart.dart';

class CartViewModel extends ChangeNotifier {
  CartViewModel(this.repository, this.sessionId, this.validateSession);
  final CartRepository repository;
  final String sessionId;
  final VoidCallback validateSession;
  Cart? cart;
  bool busy = false;
  String? error;
  bool _disposed = false;

  SaleAttribution? get attribution=>repository is SaleAttribution?repository as SaleAttribution:null;
  Future<bool> applyLink(String input)=>_run(()async{
    final target=attribution;
    if(target==null)throw CartFailure.rejected;
    if(input.isEmpty){target.clearLink();}else{await target.applyLink(input);}
    return repository.fetch();
  });

  Future<bool> refresh() => _run(repository.fetch);

  // Checkout can close or replace the cart. Resolve it again via
  // x-session-id instead of mutating an old cart ID.
  void leaveForCheckout() {
    if (busy || error != null) return;
    attribution?.clearLink();
    cart = null;
    notifyListeners();
  }

  Future<bool> add(String productId, int quantity, Shade? shade) {
    if (error != null || productId.isEmpty || quantity < 1) {
      return Future.value(false);
    }
    return _run(() => repository.add(cart?.id, productId, quantity, shade));
  }

  Future<bool> change(CartLine line, int quantity) {
    final current = cart;
    if (current == null ||
        !current.lines.contains(line) ||
        quantity < 1 ||
        (quantity > line.quantity &&
            (!line.canIncrease ||
                (line.limit != null && quantity > line.limit!)))) {
      return Future.value(false);
    }
    return _run(() => repository.change(current.id, line.id, quantity));
  }

  Future<bool> remove(CartLine line) {
    final current = cart;
    if (current == null || !current.lines.contains(line)) {
      return Future.value(false);
    }
    return _run(() => repository.remove(current.id, line.id));
  }

  Future<bool> _run(Future<Cart> Function() request) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final result = await request();
      if (_disposed) return false;
      cart = result;
      return true;
    } catch (e) {
      if (_disposed) return false;
      if (e == CartFailure.expired) {
        cart = null;
        error = 'No se pudo autorizar el carrito (401). Actualiza para comprobar su estado.';
        validateSession();
      } else if (e == CartFailure.forbidden) {
        // Never replay a denied write. Resolve the cart again by session.
        cart = null;
        error = 'El servidor denegó el acceso al carrito (403). Actualiza el carrito para verificar tu sesión.';
      } else {
        error = e == CartFailure.rejected
            ? 'El servidor rechazó la operación. Verifica la cantidad y la disponibilidad.'
            : 'No se pudo confirmar el carrito. Actualiza antes de volver a intentarlo.';
      }
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
