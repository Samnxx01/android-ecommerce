import 'package:flutter/foundation.dart';

import '../domain/home.dart';
import '../domain/store.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this.repository);
  final HomeRepository repository;
  HomeContent? content;
  String? selected;
  bool failed = false;
  bool loadingProducts = false;
  int _version = 0;

  List<Product> get visible {
    final products = content?.products ?? const <Product>[];
    if (selected != null) {
      return products.where((p) => p.categoryId == selected).toList();
    }
    final featured = products.where((p) => p.featured).toList();
    return featured.isEmpty ? products : featured;
  }

  void filter(String? id) {
    selected = id;
    notifyListeners();
  }

  Future<void> refresh() async {
    final version = ++_version;
    failed = false;
    notifyListeners();
    try {
      final next = await repository.load(
        onPreview: (preview) {
          if (version != _version || content != null) return;
          content = preview;
          loadingProducts = true;
          notifyListeners();
        },
      );
      if (version != _version) return;
      content = next;
      if (!next.categories.any((c) => c.id == selected)) selected = null;
    } catch (_) {
      if (version != _version) return;
      failed = true;
    }
    loadingProducts = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _version++;
    super.dispose();
  }
}
