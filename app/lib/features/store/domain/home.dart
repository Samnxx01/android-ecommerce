import 'store.dart';

class HomeBanner {
  const HomeBanner(this.image, this.label, this.target);
  final Uri image;
  final String label;
  final Uri? target;
}

class HomeCategory {
  const HomeCategory(this.id, this.name, this.image);
  final String id, name;
  final Uri? image;
}

class HomeContent {
  const HomeContent({
    required this.categories,
    required this.products,
    this.banners = const [],
    this.promotions = const [],
    this.heading = '',
    this.message = '',
  });
  final List<HomeBanner> banners, promotions;
  final List<HomeCategory> categories;
  final List<Product> products;
  final String heading, message;
}

abstract interface class HomeRepository {
  Future<HomeContent> load({void Function(HomeContent)? onPreview});
}
