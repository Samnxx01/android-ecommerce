enum AdminModule {
  profile,
  products,
  routes,
  dashboard;

  static AdminModule? resolve(String component) {
    final key = component
        .split('/')
        .last
        .replaceFirst(RegExp(r'\.(jsx?|tsx?)$'), '');
    return switch (key) {
      'Perfil' || 'ConfiguracionPerfil' => profile,
      'ProductosAdmin' ||
      'ProductosPrivate' ||
      'ProductosPrivados' ||
      'ProductosPrivado' ||
      'GestionProductosAdmin' ||
      'GestionProductos' => products,
      'GestionRutas' => routes,
      'Dashboard' || 'DashboardAdmin' => dashboard,
      _ => null,
    };
  }
}

class AdminEntry {
  const AdminEntry(this.title, this.values);
  final String title;
  final Map<String, String> values;
  bool matches(String query) =>
      title.toLowerCase().contains(query) ||
      values.values.any((value) => value.toLowerCase().contains(query));
}

abstract interface class AdminRepository {
  Future<AdminEntry> profile();
  Future<List<AdminEntry>> products();
  Future<List<AdminEntry>> users();
}

enum AdminFailure implements Exception { expired, denied, unavailable }
