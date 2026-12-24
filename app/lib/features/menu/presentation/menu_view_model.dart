import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/menu.dart';

class MenuViewModel extends ChangeNotifier {
  MenuViewModel(this.watch, this.expired) {
    subscription = watch.changes.listen((_) {
      timer?.cancel();
      timer = Timer(const Duration(milliseconds: 250), refresh);
    }, onError: (Object _) {});
    refresh();
  }
  final WatchMenu watch;
  final VoidCallback expired;
  late final StreamSubscription<void> subscription;
  Timer? timer;
  int version = 0;
  bool _loading = false;
  bool _pending = false;
  List<MenuItemRoute>? _items;
  List<MenuItemRoute>? get items => _items;
  String? error;
  bool get failed => error != null;
  Future<void> refresh() async {
    if (_loading) {
      _pending = true;
      return;
    }
    _loading = true;
    final request = ++version;
    error = null;
    // Replace the tree atomically to keep scroll, filters and open nodes.
    if (_items == null) notifyListeners();
    try {
      final result = await watch();
      if (request != version) return;
      _items = result;
    } on SessionExpired {
      if (request != version) return;
      _items = null;
      error = 'No se pudo validar el acceso al menú. Vuelve a intentarlo.';
      expired();
      if (request != version) return;
    } catch (e) {
      if (request != version) return;
      _items = null;
      error = e is MenuFailure ? e.message : 'No se pudo cargar el menú.';
    } finally {
      _loading = false;
    }
    notifyListeners();
    if (_pending && request == version) {
      _pending = false;
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
    version++;
    timer?.cancel();
    subscription.cancel();
    super.dispose();
  }
}
