class Product {
  const Product(
    this.name,
    this.description,
    this.price,
    this.image, {
    this.id = '',
    this.categoryId = '',
    this.categoryName = '',
    this.amount,
    this.category = '',
    this.featured = false,
    this.shades = const [],
  });
  final String id, categoryId, categoryName, category;
  final num? amount;
  final bool featured;
  final List<({String name, String value})> shades;
  final String name, description, price;
  final Uri? image;
}

class Company {
  const Company(this.title, this.sections, this.contacts, {this.address = ''});
  final String title, address;
  final Map<String, String> sections, contacts;
}

abstract interface class StoreRepository {
  Future<List<Product>> products();
  Future<Company> company();
  Future<Company> businessModel();
}
