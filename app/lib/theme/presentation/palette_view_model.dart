import 'package:flutter/widgets.dart';

import '../domain/brand_palette.dart';

class PaletteViewModel extends ChangeNotifier {
  PaletteViewModel(this.repository) {
    _lifecycle = AppLifecycleListener(onResume: refresh);
  }

  final PaletteRepository repository;
  late final AppLifecycleListener _lifecycle;
  BrandPalette? palette;
  int _version = 0;

  Future<void> refresh() async {
    final version = ++_version;
    try {
      final next = await repository.load();
      if (version != _version) return;
      palette = next;
    } catch (_) {
      // Keep the last successful palette while offline.
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _version++;
    _lifecycle.dispose();
    super.dispose();
  }
}
