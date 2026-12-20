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
import 'features/auth/data/auth_remote.dart';
import 'features/auth/data/auth_repository_impl.dart';
import 'features/auth/presentation/auth_view_model.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/menu/data/menu_repository_impl.dart';
import 'features/menu/domain/menu.dart';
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
import 'features/admin/data/admin_repository_impl.dart';
import 'features/admin/presentation/admin_page.dart';
import 'features/menu/presentation/access_page.dart';
import 'features/store/domain/store.dart';
import 'features/store/domain/home.dart';
import 'features/store/data/home_repository_impl.dart';
import 'features/store/data/store_repository_impl.dart';
import 'features/menu/data/public_menu_repository.dart';
import 'features/menu/presentation/public_home.dart';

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
                  '\nRevisa API_BASE_URL en .env y vuelve a compilar.',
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
          if (metrics != null) client.interceptors.add(metrics!);
          return client;
        },
        dispose: (_, client) => client.close(force: true),
      ),
      Provider<PaletteRepository>(create: (c) => RemotePalette(c.read<Dio>())),
      ChangeNotifierProvider(
        create: (c) => PaletteViewModel(c.read<PaletteRepository>())..refresh(),
      ),
      Provider(create: (c) => WebSession(c.read<Dio>().options.baseUrl)),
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
        return CartViewModel(remote, remote.sessionId, auth.logout);
      },
      child: content(context, auth),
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
        final events = SocketEvents(c.read<Dio>().options.baseUrl, session);
        final menu = MenuViewModel(
          WatchMenu(
            MenuRepositoryImpl(
              MenuRemote(c.read<Dio>(), session),
              events.menuChanges(),
            ),
          ),
          auth.logout,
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
  bool web = false;
  bool profile = false;
  bool users = false;
  Uri? initialUri;
  void showStore([Uri? uri]) {
    setState(() {
      initialUri = uri;
      web = false;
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
        if (users && !web && !profile) {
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
        expire: widget.logout,
      );
    }
    final uri = initialUri;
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
      cart = active.component == 'Carrito';
      final module = AdminModule.resolve(active.component);
      void openWeb() => setState(() => web = true);
      if (!web && module != null) {
        if (module == AdminModule.dashboard && users) {
          return AdminPage(
            title: 'Usuarios',
            module: module,
            back: () => setState(() => users = false),
            expire: widget.logout,
            web: openWeb,
          );
        }
        if (module == AdminModule.routes || module == AdminModule.dashboard) {
          return AccessPage(
            key: ValueKey(uri),
            title: active.name,
            items: items!,
            back: modules,
            web: openWeb,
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
          expire: widget.logout,
          web: openWeb,
        );
      }
    }
    return ChangeNotifierProvider(
      key: ValueKey(uri),
      create: (c) =>
          MenuViewModel(WatchMenu(PublicMenuRepository(c.read<Dio>())), () {}),
      child: PublicHome(initialUri: uri, onModules: modules, openCart: cart),
    );
  }
}
