import 'package:flutter/foundation.dart';

import '../domain/store.dart';

enum CatalogOrder {
  relevance('Relevancia'),
  priceAscending('Menor precio'),
  priceDescending('Mayor precio'),
  nameAscending('A-Z (Nombre)'),
  nameDescending('Z-A (Nombre)');

  const CatalogOrder(this.label);
  final String label;
}

class StoreViewModel extends ChangeNotifier {
  StoreViewModel(this.repository, this.catalog, {this.business = false});
  final bool business;
  final StoreRepository repository;
  final bool catalog;
  List<Product>? _products;
  Company? company;
  bool failed = false;
  String _query = '';
  int _version = 0;

  CatalogOrder order = CatalogOrder.relevance;
  String category = '';
  int resetVersion = 0;
  static const pageSize = 12;
  int page = 0;

  void changePage(int index) {
    if (index < 0 || index * pageSize >= (products?.length ?? 0)) return;
    page = index;
    notifyListeners();
  }

  static String _normalize(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll(RegExp('[úü]'), 'u');

  Map<String, String> get categories => {
    for (final p in _products ?? const <Product>[])
      if (p.categoryId.isNotEmpty && p.categoryName.trim().isNotEmpty)
        p.categoryId: p.categoryName
            .trim()
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .map((word) => word[0].toUpperCase() + word.substring(1))
            .join(' '),
  };

  List<Product>? get products {
    final all = _products;
    if (all == null) return null;
    final words = _query.split(RegExp(r'\s+'));
    final matches = all.where((p) {
      if (category.isNotEmpty && p.categoryId != category) return false;
      if (_query.isEmpty) return true;
      final text = _normalize([p.name, p.description].join(' '));
      return words.every(text.contains);
    }).toList();
    if (order == CatalogOrder.relevance) return matches;
    matches.sort((a, b) {
      final delta = switch (order) {
        CatalogOrder.priceAscending => (a.amount ?? 0).compareTo(b.amount ?? 0),
        CatalogOrder.priceDescending => (b.amount ?? 0).compareTo(
          a.amount ?? 0,
        ),
        CatalogOrder.nameAscending => _normalize(
          a.name,
        ).compareTo(_normalize(b.name)),
        CatalogOrder.nameDescending => _normalize(
          b.name,
        ).compareTo(_normalize(a.name)),
        CatalogOrder.relevance => 0,
      };
      return delta != 0 ? delta : a.name.compareTo(b.name);
    });
    return matches;
  }

  void chooseCategory(String value) {
    page = 0;
    category = value;
    notifyListeners();
  }

  void sortBy(CatalogOrder value) {
    page = 0;
    order = value;
    notifyListeners();
  }

  void resetFilters() {
    category = '';
    _query = '';
    order = CatalogOrder.relevance;
    page = 0;
    resetVersion++;
    notifyListeners();
  }

  void search(String query) {
    page = 0;
    _query = _normalize(query.trim());
    notifyListeners();
  }

  Future<void> refresh() async {
    final version = ++_version;
    failed = false;
    notifyListeners();
    try {
      if (catalog) {
        final items = await repository.products();
        if (version != _version) return;
        _products = items;
        page = 0;
        if (!categories.containsKey(category)) category = '';
      } else {
        final profile = business
            ? await repository.businessModel()
            : await repository.company();
        if (version != _version) return;
        company = profile;
      }
    } catch (_) {
      if (version != _version) return;
      failed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _version++;
    super.dispose();
  }
}
