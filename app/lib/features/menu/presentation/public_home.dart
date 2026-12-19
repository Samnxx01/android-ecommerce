import 'dart:collection';

import 'package:material_ui/material_ui.dart';

import '../../../core/network/web_session.dart';
import '../../auth/presentation/auth_view_model.dart';
import '../../cart/presentation/cart_page.dart';
import '../../cart/presentation/cart_view_model.dart';

import 'package:provider/provider.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../domain/menu.dart';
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
  Uri? location;
  bool inCart = false;
  Future<String>? prepared;
  @override
  void initState() {
    super.initState();
    if (widget.openCart) {
      inCart = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<CartViewModel>().refresh();
      });
    }
  }

  Future<void> checkWebSession(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    if (!mounted ||
        widget.onModules == null ||
        url?.scheme != 'https' ||
        url?.host != 'mabsbygabs.com') {
      return;
    }
    final session = context.read<CartViewModel>().sessionId;
    try {
      final signedOut = await controller.evaluateJavascript(
        source: "location.origin === 'https://mabsbygabs.com' && localStorage.getItem('mabs_sesion') !== '1' ? sessionStorage.getItem('mabs_flutter_session') : null",
      );
      if (mounted &&
          signedOut == session &&
          context.read<CartViewModel>().sessionId == session) {
        await context.read<AuthViewModel>().logout();
      }
    } catch (_) {
      // Navigation may have disposed the old document during evaluation.
    }
  }

  void showCart() {
    setState(() => inCart = true);
    context.read<CartViewModel>().refresh();
  }

  void closeCart() {
    if (widget.openCart && selected == widget.initialUri) {
      widget.onModules?.call();
    } else {
      setState(() => inCart = false);
    }
  }

  void select(Uri uri) {
    setState(() {
      revision++;
      inCart = false;
      selected = uri;
      location = uri;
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
                    item.uri?.path ==
                    ((location ?? selected)?.path ?? '/public/render/home'),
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
    final items = vm.items ?? const <MenuItemRoute>[];
    final home = Uri.https('mabsbygabs.com', '/public/render/home');
    final uri = selected ?? home;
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
              checkout: () {
                cart.leaveForCheckout();
                select(
                  Uri.https(
                    'mabsbygabs.com',
                    '/public/render/finalizar-compra',
                  ),
                );
              },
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
            : FutureBuilder<String>(
                future: prepared ??= context.read<WebSession>().prepare(
                  cart.sessionId,
                  widget.onModules != null,
                ),
                builder: (context, result) {
                  if (result.hasError) {
                    return Center(
                      child: TextButton.icon(
                        onPressed: () => setState(() => prepared = null),
                        icon: const Icon(Icons.refresh),
                        label: const Text(
                          'No se pudo preparar la sesión web. Reintentar',
                        ),
                      ),
                    );
                  }
                  if (!result.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return InAppWebView(
                    key: ValueKey((uri, revision)),
                    initialUserScripts: UnmodifiableListView<UserScript>([
                      UserScript(
                        source: result.data!,
                        injectionTime:
                            UserScriptInjectionTime.AT_DOCUMENT_START,
                        forMainFrameOnly: true,
                      ),
                    ]),
                    initialUrlRequest: URLRequest(url: WebUri(uri.toString())),
                    initialSettings: InAppWebViewSettings(
                      useShouldOverrideUrlLoading: true,
                    ),
                    onLoadStop: checkWebSession,
                    onUpdateVisitedHistory: (controller, url, _) {
                      checkWebSession(controller, url);
                      if (!mounted ||
                          url == null ||
                          url.host != 'mabsbygabs.com') {
                        return;
                      }
                      setState(() {
                        location = Uri.tryParse(url.toString());
                      });
                    },
                    shouldOverrideUrlLoading: (controller, action) async {
                      final url = action.request.url;
                      if (action.isForMainFrame &&
                          url?.host == 'mabsbygabs.com' &&
                          url?.path == '/public/render/login' &&
                          widget.onLogin != null) {
                        if (mounted) widget.onLogin?.call();
                        return NavigationActionPolicy.CANCEL;
                      }
                      return NavigationActionPolicy.ALLOW;
                    },
                  );
                },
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
                active: (location ?? uri).path == home.path,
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
