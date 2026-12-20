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
  List<MenuItemRoute>? _items;
  List<MenuItemRoute>? get items => _items;
  String? error;
  bool get failed => error != null;
  Future<void> refresh() async {
    final request = ++version;
    _items = null;
    error = null;
    notifyListeners();
    try {
      final result = await watch();
      if (request != version) return;
      _items = result;
    } on SessionExpired {
      if (request != version) return;
      error = 'No se pudo validar el acceso al menú. Vuelve a intentarlo.';
      expired();
      if (request != version) return;
    } catch (e) {
      if (request != version) return;
      error = e is MenuFailure ? e.message : 'No se pudo cargar el menú.';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    version++;
    timer?.cancel();
    subscription.cancel();
    super.dispose();
  }
}
