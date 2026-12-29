import '../../inventory/domain/inventory.dart';
import 'menu.dart';
import '../../governance/domain/governance.dart';
import '../../admin/domain/admin.dart';

enum ServicePage {
  salesNetwork, salesLinks, referrals, referralTree, referralLinks,
  membershipPortal, membershipBilling, membershipResults,
  purchaseNotes,
  dianSettings,
  accountingRules,
  paymentMethods,
  vouchers,
  viewAudit,
  webSecurity,
  thirdParties,
  business,
  invoice,
  dian,
  issue,
  recovery,
  cart,
}

class NativeRoute {
  const NativeRoute({
    this.admin,
    this.section,
    this.page,
    this.store,
    this.inventory,
    this.inventoryHub = false,
    this.startSale = false,
  });
  final AdminModule? admin;
  final Section? section;
  final ServicePage? page;
  final Uri? store;
  final InventoryArea? inventory;
  final bool inventoryHub, startSale;

  static String key(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll(RegExp('[^a-z0-9]'), '');

  static NativeRoute resolve(MenuItemRoute item) {
    final uri = item.uri;
    if (uri == null ||
        !uri.hasAuthority ||
        uri.scheme != 'https' ||
        uri.origin != 'https://mabsbygabs.com') {
      return const NativeRoute();
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).map(key).toList();
    if (segments.length >= 3 && segments.first == 'admin' &&
        segments[1] == 'multinivel') {
      final sales = segments.contains('parametrosventas');
      for (final alias in [
        segments.last, key(item.component.split('/').last.split('.').first), key(item.name)
      ]) {
        final target = switch(alias) {
          'dashboardventa' || 'dashboardventas' || 'dashboardpipelinebcomision' => ServicePage.salesNetwork,
          'generadorenlaceventas' || 'generadorenlaceventa' || 'generadorenlaceattribution' || 'atribucionventas' => ServicePage.salesLinks,
          'generadorenlacereferidos' || 'generadorenlacereferido' => ServicePage.referralLinks,
          'generadorenlace' || 'generadordeenlace' || 'generadorenlaces' => sales ? ServicePage.salesLinks : ServicePage.referralLinks,
          'gestionreferidos' || 'dashboardreferidos' || 'dashboarddereferidos' || 'comisiones' || 'comisionesreferidos' => ServicePage.referrals,
          'configuracionarbol' || 'configuraciondearbol' || 'arbolreferidosvouchers' || 'arbolreferidos' || 'arboldereferidos' || 'mired' => ServicePage.referralTree,
          'portalpago' || 'portaldepago' || 'portalpagos' || 'portaldepagos' || 'pagomembresia' => ServicePage.membershipPortal,
          'facturacion' || 'facturacionmembresia' => ServicePage.membershipBilling,
          'resultadospagos' || 'resultadosdepagos' || 'resultadopagos' || 'resultadodepago' || 'resultadopago' || 'resultadospago' => ServicePage.membershipResults,
          _ => null,
        };
        if(target != null) return NativeRoute(page:target);
      }
    }
    if (path.startsWith('/admin/inventory/dian/') ||
        path.startsWith('/admin/inventario/dian/') ||
        path.startsWith('/admin/dian/')) {
      final leaf = key(path.split('/').last);
      final component = key(item.component.split('/').last.split('.').first);
      if (component == 'notascompra' ||
          const {
            'notasdebidoycredito',
            'notasdebitoycredito',
            'notascreditoydebito',
            'notascompra',
            'notasdecompra',
          }.contains(leaf)) {
        return const NativeRoute(page: ServicePage.purchaseNotes);
      }
    }
    if (path == '/admin/dian/configuracion' ||
        path ==
            '/admin/inventory/dian/consultar-factura-electronica/configurar-archivo-dian') {
      return const NativeRoute(page: ServicePage.dianSettings);
    }
    if (uri.pathSegments.firstOrNull == 'admin') {
      final slug = key(uri.pathSegments.where((s) => s.isNotEmpty).last);
      final parts = uri.pathSegments.map(key).toList();
      if (parts.length >= 4 &&
          const {'inventory', 'inventario', 'inventarios'}.contains(parts[1]) &&
          const {'contable', 'contabilidad'}.contains(parts[2])) {
        for (final candidate in [
          slug,
          key(item.component.split('/').last.split('.').first),
          key(item.name),
        ]) {
          final page = switch (candidate) {
            'reglascontables' ||
            'reglascontablesparametrizacion' => ServicePage.accountingRules,
            'comprobantescontables' ||
            'comprobantecontable' ||
            'configcomprobante' ||
            'configcomprobantecontainer' => ServicePage.vouchers,
            'metodopago' ||
            'metodospago' ||
            'metododepago' ||
            'metodosdepago' ||
            'metodospagoparametrizacion' => ServicePage.paymentMethods,
            _ => null,
          };
          if (page != null) return NativeRoute(page: page);
        }
      }
      if (slug == 'auditoriavistas') {
        return const NativeRoute(page: ServicePage.viewAudit);
      }
      if (slug == 'seguridadweb') {
        return const NativeRoute(page: ServicePage.webSecurity);
      }
    }
    final component = item.component;
    final names = [
      component.split('/').last.split('.').first,
      uri.pathSegments.lastOrNull ?? '',
      item.name,
    ].map(key);
    for (final value in names) {
      if (const {
        'gestionrutas',
        'gestionderutas',
        'crearruta',
        'crearrutas',
        'eliminarrutas',
        'activarrutas',
        'desactivarrutas',
        'permisosrutas',
      }.contains(value)) {
        return const NativeRoute(section: Section.routes);
      }
      if (const {
        'emisiondian',
        'emitirfactura',
        'emitirfacturaelectronica',
        'emisionfacturaselectronicas',
      }.contains(value)) {
        return const NativeRoute(page: ServicePage.issue);
      }
      if (const {
        'facturaciondian',
        'facturacionelectronica',
        'facturacionelectronicadian',
        'transmisiondian',
        'trazabilidaddian',
        'diantrazabilidad',
        'facturaselectronicas',
        'facturaselectronicasdian',
        'facturaelectronica',
        'dian',
        'facturacion',
        'electronicinvoices',
      }.contains(value)) {
        return const NativeRoute(page: ServicePage.dian);
      }
    }
    final section = Section.resolve(component, uri.path, item.name);
    if (section == Section.routes) return NativeRoute(section: section);
    final admin = AdminModule.resolve(component);
    final inventoryRoute = _inventory(item, uri, admin);
    if (inventoryRoute != null) return inventoryRoute;
    if (admin != null) return NativeRoute(admin: admin);
    if (section != null) return NativeRoute(section: section);
    final keys = [
      component.split('/').last.split('.').first,
      item.name,
      uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '',
    ].map(key);
    for (final value in keys) {
      final page = switch (value) {
        'terceros' ||
        'tercerosadmin' ||
        'gestionterceros' ||
        'administracionterceros' => ServicePage.thirdParties,
        'parametrosmodelonegocio' ||
        'parametrizacionmodelonegocio' ||
        'parametrosmodelodenegocio' => ServicePage.business,
        'dianconsulta' ||
        'consultarfacturaelectronica' ||
        'consultafacturaelectronica' => ServicePage.invoice,
        'recuperarcontrasena' ||
        'recuperarpassword' ||
        'recuperacioncontrasena' => ServicePage.recovery,
        'carrito' ||
        'carritodecompras' ||
        'carritocompras' ||
        'finalizarcompra' => ServicePage.cart,
        _ => null,
      };
      if (page != null) return NativeRoute(page: page);
      if (value == 'dashboardadmin') {
        return const NativeRoute(admin: AdminModule.dashboard);
      }
    }
    for (final value in keys) {
      final slug = switch (value) {
        'home' || 'inicio' => 'home',
        'quienessomos' => 'quienes-somos',
        'modelonegocio' || 'modelodenegocio' => 'modelo-negocio',
        'productos' || 'tienda' => 'productos',
        'contactanos' || 'contacto' => 'contactanos',
        _ => null,
      };
      if (slug != null) {
        return NativeRoute(store: uri.replace(path: '/public/render/$slug'));
      }
    }
    return const NativeRoute();
  }

  static NativeRoute? _inventory(
    MenuItemRoute item,
    Uri uri,
    AdminModule? admin,
  ) {
    final segments = uri.pathSegments
        .where((s) => s.isNotEmpty)
        .map(key)
        .toList();
    final inv = segments.any(
      const {
        'inventory',
        'inventarios',
        'inventario',
        'inventariofisico',
      }.contains,
    );
    if (admin != null &&
        (admin != AdminModule.products ||
            !inv && !key(item.component).contains('gestionproductos'))) {
      return null;
    }
    if (segments.contains('public')) return null;
    final leaf = segments.lastOrNull;
    final component = key(item.component.split('/').last.split('.').first);
    for (final slug in [
      if (inv) key(uri.queryParameters['tab'] ?? ''),
      leaf,
      component,
      key(item.name),
    ]) {
      final area = switch (slug) {
        'stock' ||
        'existencias' ||
        'stockactual' ||
        'inventariostock' ||
        'inventarioexistencias' => InventoryArea.stock,
        'kardex' ||
        'kardexinventario' ||
        'movimientos' ||
        'inventariomovimientos' ||
        'kardexymovimientos' ||
        'entradas' ||
        'salidas' ||
        'entradasysalidas' => InventoryArea.ledger,
        'bodegas' ||
        'inventariobodegas' ||
        'gestionbodegas' => InventoryArea.warehouses,
        'ajustes' ||
        'ajustedeinventario' ||
        'ajustesinventario' ||
        'inventarioajustes' => InventoryArea.adjustments,
        'ordencompras' ||
        'ordendecompras' ||
        'ordenesdecompra' ||
        'ordenescompra' ||
        'inventarioordencompras' ||
        'compras' => InventoryArea.purchases,
        'proveedores' || 'inventarioproveedores' => InventoryArea.suppliers,
        'proovedores' when inv => InventoryArea.suppliers,
        'conciliacion' ||
        'conciliaciondian' ||
        'inventarioconciliacion' ||
        'conciliacioninventario' => InventoryArea.reconciliation,
        'gestionproductos' ||
        'gestionproductosadmin' ||
        'inventarioproductos' ||
        'sku' ||
        'codigosdebarras' => InventoryArea.products,
        'productos' ||
        'productopublicos' ||
        'productospublicos' ||
        'productosprivado' when inv => InventoryArea.products,
        'pedidoscar' ||
        'pedidosaprobados' ||
        'pedidosaprobadoscarrito' ||
        'ventamanual' ||
        'ventas' => InventoryArea.sales,
        'permisosdeformularios' ||
        'permisosformularios' ||
        'inventariopermisosformularios' ||
        'formulariosautorizacion' ||
        'inventarioformulariosautorizacion' ||
        'permisosformulario' ||
        'inventariopermisosdeformularios' => InventoryArea.permissions,
        _ => null,
      };
      if (area != null) {
        return NativeRoute(inventory: area, startSale: slug == 'ventamanual');
      }
    }
    if ({
          'inventariofisico',
          'administracioninventario',
          'administracioninventarios',
        }.contains(key(item.name)) ||
        inv &&
            {
              'administracion',
              'inventariofisico',
              'inventario',
              'inventarios',
              'inventory',
            }.contains(leaf) ||
        {'inventariofisico', 'inventario', 'inventarios'}.contains(component)) {
      return const NativeRoute(
        inventory: InventoryArea.stock,
        inventoryHub: true,
      );
    }
    return null;
  }

  String? get group {
    if (inventory != null) return 'Inventario';
    if (store != null || page == ServicePage.cart) return 'Vistas públicas';
    if (page == ServicePage.dian ||
        page == ServicePage.issue ||
        page == ServicePage.invoice ||
        page == ServicePage.thirdParties) {
      return 'Facturación';
    }
    if (page == ServicePage.business ||
        section == Section.corporate ||
        section == Section.logos) {
      return 'Configuración corporativa';
    }
    if (section != null) return 'Gobernanza';
    if (admin != null) return 'Administración';
    return null;
  }

  // A route's menu location can differ from its native screen (e.g. cart).
  static List<String> _adminParts(MenuItemRoute item) {
    final uri = item.uri;
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.origin != 'https://mabsbygabs.com' ||
        uri.pathSegments.firstOrNull != 'admin') {
      return const [];
    }
    return uri.pathSegments
        .skip(1)
        .where((p) => p.isNotEmpty)
        .map(key)
        .toList();
  }

  static const _branches = {
    'Inventario',
    'Multi Nivel',
    'Vistas privadas',
    'BD conexión',
    'Rutas Dinámicas',
  };

  static String? _branch(MenuItemRoute item) {
    final path = _adminParts(item);
    return switch (path.firstOrNull) {
      'inventory' || 'inventario' || 'inventarios' => 'Inventario',
      'multinivel' => 'Multi Nivel',
      'parametros' => 'Vistas privadas',
      'bd' => 'BD conexión',
      'dinamic' when path.length > 1 && path[1] == 'rutas' => 'Rutas Dinámicas',
      _ => resolve(item).group,
    };
  }

  static List<MenuItemRoute> groupLoose(List<MenuItemRoute> items) =>
      _group(items, _branch);

  static String? _subgroup(String root, MenuItemRoute item) {
    final path = _adminParts(item);
    if (path.length < 2 || _branch(item) != root) return null;
    if (root == 'Vistas privadas') return 'Parámetros';
    if (path.length < 3) return null;
    return switch ((root, path[1])) {
      ('Inventario', 'ventasproductos') => 'Ventas productos',
      ('Inventario', 'dian') => 'DIAN',
      ('Inventario', 'contable' || 'contabilidad') => 'Contable',
      ('Inventario', 'inventariofisico' || 'administracion') =>
        'Inventario físico',
      ('Inventario', 'devolucioncompra') => 'Devolución compra',
      ('Multi Nivel', 'parametrosreferidos') => 'Parámetros referidos',
      ('Multi Nivel', 'parametrosventas') => 'Parámetros ventas',
      ('BD conexión', 'parametrizacion') => 'Parametrización',
      _ => null,
    };
  }

  // Only organize existing links. A heading never grants a destination.
  static List<MenuItemRoute> _group(
    List<MenuItemRoute> items,
    String? Function(MenuItemRoute) category, {
    bool nested = false,
  }) {
    final folders = <String, MenuItemRoute>{};
    for (final item in items.where((i) => i.children.isNotEmpty)) {
      final name = key(item.name);
      folders[const {'inventarios', 'inventory'}.contains(name)
              ? 'inventario'
              : name] =
          item;
    }
    final groups = <String, List<MenuItemRoute>>{};
    final labels = <MenuItemRoute, String>{};
    // The server may already supply the parent with ungrouped destinations.
    if (!nested) {
      for (final name in _branches) {
        final folder = folders[key(name)];
        if (folder != null) {
          labels[folder] = name;
          groups[name] = [];
        }
      }
    }
    for (final item in items) {
      if (item.children.isNotEmpty) continue;
      final label = category(item);
      if (label == null || key(label) == key(item.name)) continue;
      final folder = folders[key(label)];
      if (folder != null) {
        if (!nested && !_branches.contains(label)) continue;
        labels[folder] = label;
      }
      labels[item] = label;
      (groups[label] ??= []).add(item);
    }
    final result = <MenuItemRoute>[];
    for (final item in items) {
      final label = labels[item];
      final children = groups[label];
      if (label == null ||
          children == null ||
          (!nested && !_branches.contains(label) && children.length < 2)) {
        result.add(item);
        continue;
      }
      final folder = folders[key(label)];
      if (!identical(folder ?? children.first, item)) continue;
      final links = [...?folder?.children, ...children];
      result.add(
        MenuItemRoute(
          folder?.name ?? label,
          folder?.uri,
          !nested && _branches.contains(label)
              ? _group(links, (item) => _subgroup(label, item), nested: true)
              : links,
          component: folder?.component ?? '',
        ),
      );
    }
    return result;
  }
}
