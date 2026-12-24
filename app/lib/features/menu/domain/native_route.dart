import 'menu.dart';
import '../../governance/domain/governance.dart';
import '../../admin/domain/admin.dart';

enum ServicePage { thirdParties, business, invoice, recovery, cart }

class NativeRoute {
  const NativeRoute({this.admin, this.section, this.page, this.store});
  final AdminModule? admin;
  final Section? section;
  final ServicePage? page;
  final Uri? store;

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
    final component = item.component;
    final section = Section.resolve(component, uri.path, item.name);
    if (section == Section.routes) return NativeRoute(section: section);
    final admin = AdminModule.resolve(component);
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

  String? get group {
    if (store != null || page == ServicePage.cart) return 'Vistas públicas';
    if (page == ServicePage.invoice || page == ServicePage.thirdParties) {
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

  // Preserve server folders. Group only loose siblings without adding URLs.
  static List<MenuItemRoute> groupLoose(List<MenuItemRoute> items) {
    final groups = <String, List<MenuItemRoute>>{};
    final labels = <MenuItemRoute, String>{};
    for (final item in items) {
      if (item.children.isNotEmpty) continue;
      final label = resolve(item).group;
      if (label == null ||
          items.any((i) => i.children.isNotEmpty && i.name == label)) {
        continue;
      }
      labels[item] = label;
      (groups[label] ??= []).add(item);
    }
    final result = <MenuItemRoute>[];
    for (final item in items) {
      final label = labels[item];
      final children = groups[label];
      if (label == null || children == null || children.length < 2) {
        result.add(item);
      } else if (identical(children.first, item)) {
        result.add(MenuItemRoute(label, null, children));
      }
    }
    return result;
  }
}
