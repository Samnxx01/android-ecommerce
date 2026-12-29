import 'dart:async';

import 'package:dio/dio.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/network/app_metrics.dart';
import 'core/network/backend.dart';
import 'core/network/bearer_session.dart';
import 'core/network/socket_events.dart';
import 'env.dart' as env;
import 'features/auth/data/remote_login_logo.dart';
import 'features/auth/domain/login_logo.dart';
import 'features/auth/domain/auth.dart' show SessionStatus;
import 'features/auth/data/auth_remote.dart';
import 'features/auth/data/auth_repository_impl.dart';
import 'features/auth/presentation/auth_view_model.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/menu/data/menu_repository_impl.dart';
import 'features/inventory/data/inventory_remote.dart';
import 'features/inventory/data/manual_sale_remote.dart';
import 'features/inventory/domain/inventory.dart';
import 'features/inventory/domain/manual_sale.dart';
import 'features/inventory/presentation/inventory_page.dart';
import 'features/menu/domain/menu.dart';
import 'features/menu/domain/native_route.dart';
import 'features/auth/domain/recovery.dart';
import 'features/auth/data/recovery_remote.dart';
import 'features/auth/presentation/recovery_page.dart';
import 'features/admin/domain/office.dart';
import 'features/purchase_notes/data/purchase_notes_remote.dart';
import 'features/purchase_notes/domain/purchase_notes.dart';
import 'features/purchase_notes/presentation/purchase_notes_page.dart';
import 'features/dian/domain/dian_settings.dart';
import 'features/dian/data/dian_settings_remote.dart';
import 'features/dian/presentation/dian_settings_page.dart';
import 'features/admin/domain/invoicing.dart';
import 'features/admin/data/invoicing_remote.dart';
import 'features/accounting/data/accounting_remote.dart';
import 'features/accounting/domain/accounting.dart';
import 'features/accounting/presentation/accounting_page.dart';
import 'features/oversight/data/oversight_remote.dart';
import 'features/oversight/domain/oversight.dart';
import 'features/oversight/presentation/oversight_page.dart';
import 'features/routes/data/routes_remote.dart';
import 'features/routes/domain/routes.dart';
import 'features/routes/presentation/routes_page.dart';
import 'features/admin/presentation/invoicing_page.dart';
import 'features/admin/data/office_remote.dart';
import 'features/admin/presentation/office_page.dart';
import 'features/cart/data/guest_billing_remote.dart';
import 'features/cart/domain/guest_billing.dart';
import 'features/menu/presentation/menu_view_model.dart';
import 'features/menu/presentation/session_menu.dart';
import 'theme/app_theme.dart';
import 'theme/data/remote_palette.dart';
import 'theme/domain/brand_palette.dart';
import 'theme/presentation/palette_view_model.dart';
import 'core/network/web_session.dart';
import 'features/cart/data/cart_remote.dart';
import 'features/cart/presentation/cart_view_model.dart';
import 'features/admin/domain/admin.dart';
import 'features/governance/domain/governance.dart';
import 'features/governance/data/governance_repository.dart';
import 'features/governance/presentation/governance_page.dart';
import 'features/admin/data/admin_repository_impl.dart';
import 'features/admin/presentation/admin_page.dart';
import 'features/menu/presentation/access_page.dart';
import 'features/store/domain/store.dart';
import 'features/store/domain/home.dart';
import 'features/store/data/home_repository_impl.dart';
import 'features/store/data/store_repository_impl.dart';
import 'features/menu/data/public_menu_repository.dart';
import 'features/menu/presentation/public_home.dart';
import 'features/cart/data/checkout_remote.dart';
import 'features/cart/domain/checkout.dart';

void main() {
  final startup = Stopwatch()..start();
  final metrics = AppMetrics();
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      await metrics.start(AppMetrics.mobileConfig);
      metrics.firstFrame(startup);
      runApp(MyApp(metrics: metrics));
    },
    metrics.reportError,
    zoneSpecification: ZoneSpecification(print: metrics.onPrint),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.metrics, this.apiBaseUrl = env.apiBaseUrl});
  final AppMetrics? metrics;
  final String apiBaseUrl;

  @override
  Widget build(BuildContext context) {
    final origin = backendOrigin(apiBaseUrl);
    if (origin == null) {
      return const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No se configuró el servidor de la tienda.'
                  '\nRevisa API_BASE_URL_FLUTTER en .env y vuelve a compilar.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return _configuredApp(origin);
  }

  Widget _configuredApp(String origin) => MultiProvider(
    providers: [
      Provider<AppMetrics?>.value(value: metrics),
      Provider(
        create: (_) => BearerSession(),
        dispose: (_, session) => session.clear(),
      ),
      Provider(
        create: (_) {
          final client = Dio(
            BaseOptions(
              baseUrl: origin,
              followRedirects: false,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Accept': 'application/json'},
            ),
          );
          metrics?.attach(client);
          return client;
        },
        dispose: (_, client) => client.close(force: true),
      ),
      Provider<PaletteRepository>(create: (c) => RemotePalette(c.read<Dio>())),
      ChangeNotifierProvider(
        create: (c) => PaletteViewModel(c.read<PaletteRepository>())..refresh(),
      ),
      Provider(create: (c) => WebSession(c.read<Dio>().options.baseUrl)),
      Provider<GuestBillingRepository>(
        create: (c) => GuestBillingRemote(c.read<Dio>(), null),
      ),
      Provider<RecoveryRepository>(
        create: (c) => RecoveryRemote(
          c.read<Dio>(),
          AuthRemote(c.read<Dio>(), c.read<BearerSession>()).turnstileSiteKey,
        ),
      ),
      Provider<OfficeRepository>(
        create: (c) => OfficeRemote(
          GovernanceRemote(c.read<Dio>(), c.read<BearerSession>()),
        ),
      ),
      Provider<GovernanceRemote>(
        create: (c) => GovernanceRemote(c.read<Dio>(), c.read<BearerSession>()),
      ),
      Provider<SocketEvents>(
        create: (c) => SocketEvents(
          c.read<Dio>().options.baseUrl,
          c.read<BearerSession>(),
        ),
      ),
      Provider<AccountingRepository>(
        create: (c) => AccountingRemote(
          c.read<GovernanceRemote>(),
          events: c.read<SocketEvents>().inventoryChanges(),
        ),
      ),
      Provider<OversightRepository>(
        create: (c) =>
            OversightRemote(c.read<GovernanceRemote>(), c.read<SocketEvents>()),
      ),
      Provider<RoutesRepository>(
        create: (c) => RoutesRemote(c.read<GovernanceRemote>()),
      ),
      Provider<PurchaseNotesRepository>(
        create: (c) => PurchaseNotesRemote(
          c.read<GovernanceRemote>(),
          events: c.read<SocketEvents>().inventoryChanges(),
        ),
      ),
      Provider<DianSettingsRepository>(
        create: (c) => DianSettingsRemote(c.read<GovernanceRemote>()),
      ),
      Provider<InvoicingRemote>(
        create: (c) => InvoicingRemote(c.read<GovernanceRemote>()),
      ),
      Provider<InvoicingRepository>(create: (c) => c.read<InvoicingRemote>()),
      Provider<InvoiceHistory>(create: (c) => c.read<InvoicingRemote>()),
      Provider<InventoryRemote>(
        create: (c) => InventoryRemote(
          GovernanceRemote(c.read<Dio>(), c.read<BearerSession>()),
        ),
      ),
      Provider<InventoryRepository>(create: (c) => c.read<InventoryRemote>()),
      Provider<ManualSalesRepository>(
        create: (c) => ManualSaleRemote(c.read<InventoryRemote>()),
      ),
      Provider<GovernanceRepository>(
        create: (c) => GovernanceRepositoryImpl(
          GovernanceRemote(c.read<Dio>(), c.read<BearerSession>()),
        ),
      ),
      Provider<AdminRepository>(
        create: (c) =>
            AdminRepositoryImpl(c.read<Dio>(), c.read<BearerSession>()),
      ),
      Provider<StoreRepository>(
        create: (c) => StoreRepositoryImpl(c.read<Dio>()),
      ),
      Provider<HomeRepository>(
        create: (c) =>
            HomeRepositoryImpl(c.read<Dio>(), c.read<StoreRepository>()),
      ),
      Provider<LoginLogo>(
        create: (c) => RemoteLoginLogo(
          c.read<Dio>(),
          cacheDuration: const Duration(minutes: 5),
        ),
      ),
      ChangeNotifierProvider(
        create: (c) => AuthViewModel(
          AuthRepositoryImpl(
            AuthRemote(
              c.read<Dio>(),
              c.read<BearerSession>(),
              web: c.read<WebSession>(),
            ),
          ),
        ),
      ),
    ],
    child: Consumer<PaletteViewModel>(
      builder: (_, model, home) => MaterialApp(
        title: 'MABS by Gabs',
        navigatorObservers: [?metrics?.navigationObserver],
        theme: AppTheme.fromPalette(model.palette),
        home: home,
      ),
      child: const _SessionGate(),
    ),
  );
}

class _SessionGate extends StatelessWidget {
  const _SessionGate();
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final user = auth.user;
    return ChangeNotifierProvider(
      key: ObjectKey(user),
      create: (c) {
        final remote = CartRemote(
          c.read<Dio>(),
          user == null ? null : c.read<BearerSession>(),
        );
        return CartViewModel(
          remote,
          remote.sessionId,
          () => auth.checkSession(),
        );
      },
      child: Provider<CheckoutRepository>(
        create: (c) => CheckoutRemote(
          c.read<Dio>(),
          c.read<CartViewModel>().sessionId,
          user == null ? null : c.read<BearerSession>(),
          AuthRemote(c.read<Dio>(), c.read<BearerSession>()).turnstileSiteKey,
        ),
        child: content(context, auth),
      ),
    );
  }

  Widget content(BuildContext context, AuthViewModel auth) {
    final user = auth.user;
    if (user == null) {
      return ChangeNotifierProvider(
        key: const ValueKey('public'),
        create: (c) => MenuViewModel(
          WatchMenu(PublicMenuRepository(c.read<Dio>())),
          () {},
        ),
        child: PublicHome(
          onLogin: auth.busy
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/login'),
                      builder: (_) => const LoginPage(),
                    ),
                  );
                },
        ),
      );
    }
    return ChangeNotifierProvider(
      key: ObjectKey(user),
      create: (c) {
        final session = c.read<BearerSession>();
        final events = c.read<SocketEvents>();
        final menu = MenuViewModel(
          WatchMenu(
            MenuRepositoryImpl(
              MenuRemote(c.read<Dio>(), session),
              events.menuChanges(),
            ),
          ),
          () => auth.checkSession(),
        );
        c.read<AppMetrics?>()?.observeScreen(
          'adminMenu',
          menu,
          () => menu.items != null || menu.failed,
        );
        return menu;
      },
      child: SessionWorkspace(email: user.email, logout: auth.logout),
    );
  }
}

class SessionWorkspace extends StatefulWidget {
  const SessionWorkspace({
    super.key,
    required this.email,
    required this.logout,
  });
  final String email;
  final VoidCallback logout;
  @override
  State<SessionWorkspace> createState() => _SessionWorkspaceState();
}

class _SessionWorkspaceState extends State<SessionWorkspace> {
  bool browsing = false;
  Future<bool> validate(BuildContext context) async {
    final auth = context.read<AuthViewModel>();
    final status = await auth.checkSession();
    return status == SessionStatus.active;
  }

  bool profile = false;
  bool users = false;
  Uri? initialUri;
  void showStore([Uri? uri]) {
    setState(() {
      initialUri = uri;
      profile = false;
      users = false;
      browsing = true;
    });
  }

  void modules() => setState(() => browsing = false);
  @override
  Widget build(BuildContext context) {
    if (!browsing) {
      return SessionMenu(
        email: widget.email,
        onProfile: () => setState(() {
          browsing = true;
          profile = true;
          initialUri = null;
        }),
        logout: widget.logout,
        onExplore: () => showStore(),
        launch: (uri) async {
          showStore(uri);
        },
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (users && !profile) {
          setState(() => users = false);
        } else {
          modules();
        }
      },
      child: currentPage(context),
    );
  }

  Widget currentPage(BuildContext context) {
    if (profile) {
      return AdminPage(
        title: 'Mi perfil',
        module: AdminModule.profile,
        back: modules,
        expire: () => validate(context),
      );
    }
    final uri = initialUri;
    Uri? storeUri;
    bool cart = false;
    if (uri != null) {
      final menu = context.watch<MenuViewModel>();
      final items = menu.items;
      if (items == null && !menu.failed) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final active = MenuItemRoute.destinations(items ?? const [])
          .where((item) => item.uri == uri)
          .firstOrNull;
      if (active == null) {
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: modules),
            title: const Text('Mis módulos'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                menu.error ?? 'Esta ruta ya no está disponible para tu cuenta.',
              ),
            ),
          ),
        );
      }
      final destination = NativeRoute.resolve(active);
      if (destination.page == ServicePage.purchaseNotes) {
        return PurchaseNotesPage(
          key: ValueKey(uri),
          view: uri.path,
          back: modules,
          validate: () => validate(context),
        );
      }
      if (destination.page == ServicePage.dianSettings) {
        return DianSettingsPage(
          key: ValueKey(uri),
          view: uri.path,
          back: modules,
          validate: () => validate(context),
        );
      }
      final accounting = switch (destination.page) {
        ServicePage.accountingRules => AccountingArea.rules,
        ServicePage.vouchers => AccountingArea.vouchers,
        ServicePage.paymentMethods => AccountingArea.payments,
        _ => null,
      };
      if (accounting != null) {
        return AccountingPage(
          key: ValueKey(uri),
          area: accounting,
          view: uri.path,
          validate: () => validate(context),
          back: modules,
        );
      }
      if (destination.page == ServicePage.viewAudit ||
          destination.page == ServicePage.webSecurity) {
        return OversightPage(
          key: ValueKey(uri),
          view: uri.path,
          audit: destination.page == ServicePage.viewAudit,
          validate: () => validate(context),
          back: modules,
        );
      }
      if (destination.section == Section.routes ||
          destination.admin == AdminModule.routes) {
        return RoutesPage(
          key: ValueKey(uri),
          view: uri.path,
          validate: () => validate(context),
          reloadMenu: menu.refresh,
          back: modules,
        );
      }
      if (destination.page == ServicePage.dian ||
          destination.page == ServicePage.issue) {
        return DianWorkspace(
          key: ValueKey(uri),
          view: uri.path,
          back: modules,
          issue: destination.page == ServicePage.issue,
          validate: () => validate(context),
        );
      }
      cart = destination.page == ServicePage.cart;
      storeUri = destination.store;
      if (destination.page == ServicePage.recovery) {
        return RecoveryPage(key: ValueKey(uri), back: modules);
      }
      final inventory = destination.inventory;
      if (inventory != null) {
        return InventoryWorkspace(
          key: ValueKey(uri),
          scope: InventoryScope(inventory, uri.path),
          hub: destination.inventoryHub,
          startSale: destination.startSale,
          back: modules,
          validate: () => validate(context),
        );
      }
      final office = switch (destination.page) {
        ServicePage.thirdParties => OfficeModule.thirdParties,
        ServicePage.business => OfficeModule.business,
        ServicePage.invoice => OfficeModule.invoice,
        _ => null,
      };
      if (office != null) {
        return OfficePage(
          key: ValueKey((uri, office)),
          module: office,
          path: uri.path,
          title: active.name,
          back: modules,
          validate: () => validate(context),
        );
      }
      final module = destination.admin;
      if (module != null) {
        if (module == AdminModule.dashboard && users) {
          return AdminPage(
            title: 'Usuarios',
            module: module,
            back: () => setState(() => users = false),
            expire: () => validate(context),
          );
        }
        if (module == AdminModule.dashboard) {
          return AccessPage(
            key: ValueKey(uri),
            title: active.name,
            items: items!,
            back: modules,
            dashboard: module == AdminModule.dashboard,
            onUsers: module == AdminModule.dashboard
                ? () => setState(() => users = true)
                : null,
            open: showStore,
          );
        }
        return AdminPage(
          key: ValueKey(uri),
          title: active.name,
          module: module,
          back: modules,
          expire: () => validate(context),
        );
      }
      if (!cart && storeUri == null) {
        final section = destination.section;
        if (section != null) {
          return GovernancePage(
            key: ValueKey((uri, section)),
            title: active.name,
            section: section,
            path: uri.path,
            back: modules,
            validate: () => validate(context),
          );
        }
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: modules),
            title: Text(active.name),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.extension_outlined, size: 36),
                  const SizedBox(height: 12),
                  const Text(
                    'Esta pantalla aún no tiene una versión móvil.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: modules,
                    child: const Text('Mis módulos'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }
    return ChangeNotifierProvider(
      key: ValueKey(uri),
      create: (c) =>
          MenuViewModel(WatchMenu(PublicMenuRepository(c.read<Dio>())), () {}),
      child: PublicHome(
        initialUri: storeUri ?? uri,
        onModules: modules,
        openCart: cart,
      ),
    );
  }
}
