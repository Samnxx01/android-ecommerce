import 'package:material_ui/material_ui.dart';

import '../../cart/presentation/cart_page.dart';
import '../../cart/presentation/checkout_page.dart';
import '../../cart/presentation/cart_view_model.dart';

import 'package:provider/provider.dart';

import '../domain/menu.dart';
import '../domain/native_route.dart';
import '../../auth/presentation/recovery_page.dart';
import 'menu_view_model.dart';
import '../../store/presentation/store_page.dart';

class PublicHome extends StatefulWidget {
  const PublicHome({
    super.key,
    this.onLogin,
    this.onModules,
    this.initialUri,
    this.openCart = false,
  });
  final bool openCart;
  final VoidCallback? onLogin;
  final VoidCallback? onModules;
  final Uri? initialUri;
  @override
  State<PublicHome> createState() => _PublicHomeState();
}

class _PublicHomeState extends State<PublicHome> {
  late Uri? selected = widget.initialUri;
  bool inCart = false;
  bool checkout = false;

  static Uri normalize(Uri uri) {
    final path = uri.path.toLowerCase().replaceFirst(RegExp(r'/$'), '');
    return uri.replace(
      path: switch (path) {
        '/tienda' || '/public/render/tienda' => '/public/render/productos',
        _ => path,
      },
    );
  }

  static bool isCart(Uri uri) => const {
    '/public/render/carrito',
    '/public/render/finalizar-compra',
    '/carrito',
  }.contains(uri.path);

  @override
  void initState() {
    super.initState();
    if (selected != null) selected = normalize(selected!);
    if (widget.openCart || (selected != null && isCart(selected!))) {
      inCart = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<CartViewModel>().refresh();
      });
    }
  }

  void showCart() {
    setState(() => inCart = true);
    context.read<CartViewModel>().refresh();
  }

  void closeCart() {
    if (widget.onModules != null &&
        (widget.openCart || (selected != null && isCart(selected!)))) {
      widget.onModules?.call();
    } else {
      setState(() {
        inCart = false;
        if (selected != null && isCart(selected!)) selected = null;
      });
    }
  }

  void select(Uri target) {
    final uri = normalize(target);
    if (uri.path == '/public/render/recuperar-contrasena') {
      RecoveryPage.open(context);
      return;
    }
    if (isCart(uri)) {
      showCart();
      return;
    }
    if (uri.path == '/public/render/login') {
      (widget.onLogin ?? widget.onModules)?.call();
      return;
    }
    setState(() {
      revision++;
      inCart = false;
      selected = uri;
    });
  }

  Future<void> explore(List<MenuItemRoute> items) async {
    final result = await showModalBottomSheet<Uri>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                'Explorar',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            for (final item in items)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                selected:
                    item.uri?.path == (selected?.path ?? '/public/render/home'),
                selectedTileColor: Theme.of(ctx).colorScheme.primaryContainer,
                selectedColor: Theme.of(ctx).colorScheme.onPrimaryContainer,
                title: Text(item.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, item.uri),
              ),
          ],
        ),
      ),
    );
    if (mounted && result != null) select(result);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MenuViewModel>();
    final cart = context.watch<CartViewModel>();
    final items = <MenuItemRoute>[
      for (final item in vm.items ?? const <MenuItemRoute>[])
        if (item.uri case final uri?)
          if (NativeRoute.resolve(item).page == ServicePage.recovery)
            MenuItemRoute(
              item.name,
              uri.replace(path: "/public/render/recuperar-contrasena"),
              const [],
            )
          else if (StorePage.supports(normalize(uri)) || isCart(normalize(uri)))
            MenuItemRoute(item.name, normalize(uri), const []),
    ];
    final home = Uri.https('mabsbygabs.com', '/public/render/home');
    final uri = selected ?? home;
    if (checkout && cart.cart != null) {
      return CheckoutPage(
        cart: cart.cart!,
        back: (refresh) {
          setState(() => checkout = false);
          if (refresh) {
            cart.leaveForCheckout();
            cart.refresh();
          }
        },
      );
    }
    if (inCart) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) closeCart();
        },
        child: Scaffold(
          body: SafeArea(
            child: CartPage(
              back: closeCart,
              checkout: () => setState(() => checkout = true),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: StorePage.supports(uri)
            ? StorePage(
                key: ValueKey((uri, revision)),
                path: uri.path,
                links: items
                    .where((e) => e.uri != null && e.uri != uri)
                    .map((e) => (e.name, e.uri!))
                    .toList(),
                select: select,
              )
            : Center(
                child: TextButton.icon(
                  onPressed: () => select(home),
                  icon: const Icon(Icons.home_outlined),
                  label: const Text('Vista no disponible. Volver al inicio'),
                ),
              ),
      ),
      bottomNavigationBar: Material(
        color: Theme.of(context).colorScheme.surface,
        elevation: 6,
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              action(
                Icons.home_outlined,
                'Inicio',
                () => select(home),
                active: uri.path == home.path,
              ),
              action(
                Icons.grid_view_rounded,
                'Explorar',
                items.isEmpty ? vm.refresh : () => explore(items),
              ),
              action(
                Icons.shopping_cart_outlined,
                'Carrito',
                showCart,
                count: cart.cart?.count ?? 0,
              ),
              if (widget.onModules != null)
                action(
                  Icons.dashboard_outlined,
                  'Mis módulos',
                  widget.onModules,
                )
              else
                action(Icons.person_outline, 'Iniciar sesión', widget.onLogin),
            ],
          ),
        ),
      ),
    );
  }

  int revision = 0;
  Widget action(
    IconData icon,
    String label,
    VoidCallback? tap, {
    bool active = false,
    int? count,
  }) => Expanded(
    child: InkWell(
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
              decoration: BoxDecoration(
                color: active
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                borderRadius: BorderRadius.circular(18),
              ),
              child: count == null
                  ? Icon(icon, size: 22)
                  : Tooltip(
                      message: 'Mi carrito',
                      child: Badge.count(
                        count: count,
                        isLabelVisible: count > 0,
                        child: Icon(icon, size: 22),
                      ),
                    ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    ),
  );
}
