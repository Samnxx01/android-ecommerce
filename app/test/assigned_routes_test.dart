import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Captura de las rutas asignadas en el emulador, sin datos de la cuenta.
  const assigned = {
    '/admin/gobernanza/parametros/tenant-global/actualizar-tenant-tg':
        'Actualizar tenant TG',
    '/admin/gobernanza/parametros/herencia-sa': 'Herencia SA',
    '/admin/gobernanza/parametros/herencia-tg': 'Herencia TG',
    '/admin/gobernanza/multi-tenant/botones-alcance': 'Botones alcance',
    '/admin/gobernanza/reglas-tenant/reglas-sa/actualizar-reglas':
        'Actualizar reglas',
    '/admin/gobernanza/reglas-tenant/reglas-sa/eliminar-reglas':
        'Eliminar reglas',
    '/admin/gobernanza/reglas-tenant/reglas-tenant-global':
        'Reglas Tenant Global',
    '/admin/gobernanza/reglas-tenant/reglas-tenant-global/crear-reglas-tg':
        'Crear reglas TG',
    '/admin/gobernanza/reglas-tenant/reglas-tenant-global/listar-reglas-tg':
        'Listar reglas TG',
    '/admin/gobernanza/reglas-tenant/reglas-tenant-global/actualizar-tg':
        'Actualizar TG',
    '/admin/gobernanza/reglas-tenant/reglas-tenant-global/desactivar-tg':
        'Desactivar TG',
    '/admin/gobernanza/corporativo-publico/perfil-corporativa/logos-corporativos':
        'Logos corporativos',
    '/admin/gobernanza/corporativo-publico/perfil-corporativa/perfil-corporativo-configuracion':
        'Perfil Corporativo (Configuracion)',
    '/public/render/home': 'Home',
    '/public/render/modelo-negocio': 'Modelo Negocio',
    '/public/render/recuperar-contrasena': 'Recuperar Contraseña',
    '/admin/parametros/parametros-modelo-negocio': 'Parametros Modelo Negocio',
    '/admin/inventory/ventas-productos/terceros': 'Terceros',
    '/admin/inventory/ventas-productos/carrito-de-compras':
        'Carrito de compras',
    '/admin/inventory/dian/consultar-factura-electronica':
        'Consultar factura electronica',
    '/admin/multi-nivel/parametros-referidos/parametrizacion-membresia':
        'Parametrizacion membresia',
    '/admin/multi-nivel/parametros-referidos/facturacion': 'Facturacion',
    '/admin/bd/parametrizacion/contenedor-tenant': 'Contenedor tenant',
    '/admin/dinamic/rutas/auditoria-vistas': 'Auditoria-vistas',
    '/admin/dinamic/rutas/seguridad-web': 'seguridad-web',
    '/admin/dinamic/rutas/administracion-accesos/editar-rutas': 'editar rutas',
  };

  test('Agrupar los 26 enlaces conserva cada destino y su pantalla', () {
    final tree = NativeRoute.groupLoose([
      for (final entry in assigned.entries)
        MenuItemRoute(
          entry.value,
          Uri.https('mabsbygabs.com', entry.key),
          const [],
        ),
    ]);
    final links = MenuItemRoute.destinations(tree).toList();
    expect(links.map((e) => e.uri!.path), unorderedEquals(assigned.keys));
    for (final link in links) {
      final target = NativeRoute.resolve(link);
      expect(
        target.page ??
            target.section ??
            target.inventory ??
            target.store ??
            target.admin,
        isNotNull,
        reason: link.uri!.path,
      );
    }
    expect(
      tree.map((n) => n.name),
      containsAll([
        'Inventario',
        'Multi Nivel',
        'BD conexión',
        'Rutas Dinámicas',
        'Vistas privadas',
      ]),
    );
    final multi = tree.singleWhere((n) => n.name == 'Multi Nivel');
    expect(multi.children.single.name, 'Parámetros referidos');
    expect(
      multi.children.single.children.map((n) => n.name),
      containsAll(['Parametrizacion membresia', 'Facturacion']),
    );
    final inventory = tree.singleWhere((item) => item.name == 'Inventario');
    expect(
      MenuItemRoute.destinations(inventory.children).map((i) => i.uri!.path),
      unorderedEquals(
        assigned.keys.where((p) => p.startsWith('/admin/inventory/')),
      ),
    );
  });
}
