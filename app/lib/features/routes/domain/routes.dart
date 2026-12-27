enum RouteCommand {
  create('Crear ruta', 'POST'),
  edit('Editar', 'PUT'),
  enable('Activar', 'PUT'),
  disable('Desactivar', 'PUT'),
  remove('Eliminar', 'DELETE'),
  retire('Dar de baja', 'DELETE');

  const RouteCommand(this.label, this.method);
  final String label, method;
}

class RouteEntry {
  const RouteEntry(
    this.id,
    this.values, {
    this.aliases = const {},
    this.grants = const {},
    this.restrictions = const {},
  });
  final String id;
  final Map<String, String> values;
  final Set<String> aliases;
  final Map<String, Set<String>> grants;
  final Set<RouteCommand> restrictions;
  String field(String name) => values[name] ?? '';
  bool get active => field('isActive') == 'true';
  bool matches(String ref) => id == ref || aliases.contains(ref);
}

class RouteCatalog {
  const RouteCatalog(this.rows, this.methods);
  final List<RouteEntry> rows;
  final Set<String> methods;
  bool allows(RouteCommand cmd, [RouteEntry? row]) {
    if (!methods.contains(cmd.method)) return false;
    if (row == null) return cmd == RouteCommand.create;
    if (!rows.contains(row) ||
        row.id.isEmpty ||
        row.restrictions.contains(cmd)) {
      return false;
    }
    return switch (cmd) {
      RouteCommand.enable => !row.active,
      RouteCommand.disable || RouteCommand.retire => row.active,
      RouteCommand.edit || RouteCommand.remove => true,
      _ => false,
    };
  }

  RouteEntry? resolve(String id) =>
      id.isEmpty ? null : rows.where((r) => r.matches(id)).firstOrNull;
  bool parentAllowed(RouteEntry? child, RouteEntry parent) {
    final seen = <String>{};
    RouteEntry? node = parent;
    while (node != null) {
      if (node.id.isEmpty ||
          !seen.add(node.id) ||
          child?.matches(node.id) == true) {
        return false;
      }
      node = resolve(node.field('padreId'));
    }
    return true;
  }
}

typedef RouteOptions = Map<String, Map<String, String>>;

class RouteForm {
  const RouteForm(this.entry, this.options);
  final RouteEntry entry;
  final RouteOptions options;
}

class RouteChange {
  const RouteChange(
    this.command,
    this.row, {
    this.fields = const {},
    this.grants = const {},
  });
  final RouteCommand command;
  final RouteEntry? row;
  final Map<String, String> fields;
  final Map<String, Set<String>> grants;
  void validate(RouteCatalog catalog) {
    if (!catalog.allows(command, row)) {
      throw const FormatException('Acción no permitida.');
    }
    if (command != RouteCommand.edit && command != RouteCommand.create) return;
    String field(String key) => fields[key] ?? row?.field(key) ?? '';
    final path = field('path');
    final uri = Uri.tryParse(path);
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        uri == null ||
        uri.hasAuthority ||
        uri.hasScheme ||
        uri.hasFragment ||
        uri.hasQuery ||
        path.contains('\\') ||
        RegExp(r'\s').hasMatch(path) ||
        path.split('/').any((s) => s == '.' || s == '..')) {
      throw const FormatException(
        'Escribe una ruta interna que empiece con /.',
      );
    }
    if (field('name').isEmpty ||
        field('layout').isEmpty ||
        field('tipoNodoId').isEmpty) {
      throw const FormatException(
        'Completa el nombre, el diseño y el tipo de nodo.',
      );
    }
    if ((int.tryParse(field('order')) ?? -1) < 0) {
      throw const FormatException('Usa un orden entero no negativo.');
    }
    if (field('mostrarEnSidebar') == 'true' &&
        field('mostrarEnNavbarPublico') == 'true') {
      throw const FormatException(
        'Selecciona solo una ubicación de navegación.',
      );
    }
    if (fields.containsKey('padreId') && field('padreId').isNotEmpty) {
      final parent = catalog.resolve(field('padreId'));
      if (parent == null || !catalog.parentAllowed(row, parent)) {
        throw const FormatException(
          'El padre crearía un ciclo o ya no existe.',
        );
      }
    }
    if (fields.containsKey('path') &&
        catalog.rows.any((r) => r != row && r.field('path') == path)) {
      throw const FormatException('Esta ruta ya existe.');
    }
    if (fields.isEmpty && grants.isEmpty) {
      throw const FormatException('No hay cambios para guardar.');
    }
  }
}

abstract interface class RoutesRepository {
  Future<RouteCatalog> list(String view);
  Future<RouteForm> form(String view, RouteEntry? row);
  Future<void> apply(String view, RouteChange change);
}
