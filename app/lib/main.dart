import 'package:dio/dio.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/network/bearer_session.dart';
import 'core/network/socket_events.dart';
import 'env.dart' as env;
import 'features/auth/data/auth_remote.dart';
import 'features/auth/data/auth_repository_impl.dart';
import 'features/auth/presentation/auth_view_model.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/menu/data/menu_repository_impl.dart';
import 'features/menu/domain/menu.dart';
import 'features/menu/presentation/menu_view_model.dart';
import 'features/menu/presentation/session_menu.dart';
import 'theme/app_theme.dart';
import 'features/menu/data/public_menu_repository.dart';
import 'features/menu/presentation/public_home.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider(
        create: (_) => BearerSession(),
        dispose: (_, session) => session.clear(),
      ),
      Provider(
        create: (_) {
          if (Uri.parse(env.apiBaseUrl).scheme != 'https') {
            throw ArgumentError('La API requiere HTTPS.');
          }
          return Dio(
            BaseOptions(
              baseUrl: env.apiBaseUrl,
              followRedirects: false,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 30),
              headers: {'Accept': 'application/json'},
            ),
          );
        },
        dispose: (_, client) => client.close(force: true),
      ),
      ChangeNotifierProvider(
        create: (c) => AuthViewModel(
          AuthRepositoryImpl(
            AuthRemote(c.read<Dio>(), c.read<BearerSession>()),
          ),
        ),
      ),
    ],
    child: MaterialApp(
      title: 'MABS',
      theme: AppTheme.lightTheme,
      home: const _SessionGate(),
    ),
  );
}

class _SessionGate extends StatelessWidget {
  const _SessionGate();
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final user = auth.user;
    if (user == null) {
      return ChangeNotifierProvider(
        key: const ValueKey('public'),
        create: (c) => MenuViewModel(
          WatchMenu(PublicMenuRepository(c.read<Dio>())), () {},
        ),
        child: PublicHome(onLogin: auth.busy ? null : () {
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const LoginPage(),
          ));
        }),
      );
    }
    return ChangeNotifierProvider(
      key: ObjectKey(user),
      create: (c) {
        final session = c.read<BearerSession>();
        final events = SocketEvents(Uri.parse(env.apiBaseUrl).origin, session);
        return MenuViewModel(
          WatchMenu(
            MenuRepositoryImpl(
              MenuRemote(c.read<Dio>(), session),
              events.menuChanges(),
            ),
          ),
          auth.logout,
        );
      },
      child: SessionMenu(
        email: user.email,
        logout: auth.logout,
        launch: (uri) async {
          await InAppBrowser.openWithSystemBrowser(url: WebUri(uri.toString()));
        },
      ),
    );
  }
}
