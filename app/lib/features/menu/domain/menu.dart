class MenuItemRoute {
  const MenuItemRoute(
    this.name,
    this.uri,
    this.children, {
    this.component = '',
  });
  final String component;

  static Iterable<MenuItemRoute> destinations(List<MenuItemRoute> items) sync* {
    for (final item in items) {
      if (item.uri != null) yield item;
      yield* destinations(item.children);
    }
  }

  final String name;
  final Uri? uri;
  final List<MenuItemRoute> children;
}

abstract interface class MenuRepository {
  Future<List<MenuItemRoute>> load();
  Stream<void> get changes;
}

class WatchMenu {
  const WatchMenu(this.repository);
  final MenuRepository repository;
  Stream<void> get changes => repository.changes;
  Future<List<MenuItemRoute>> call() => repository.load();
}

class SessionExpired implements Exception {}

class MenuFailure implements Exception {
  const MenuFailure(this.message);
  final String message;
}
