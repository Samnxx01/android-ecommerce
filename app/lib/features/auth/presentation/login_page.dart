import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'dart:typed_data';

import '../domain/login_logo.dart';
import 'auth_view_model.dart';
import 'turnstile_dialog.dart';
import 'recovery_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final Future<Uri?> _background = context.read<LoginLogo>().background();
  late final Future<Uint8List?> _logo = context.read<LoginLogo>().load();
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (context.read<AuthViewModel>().busy || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthViewModel>();
    await auth.login(
      _email.text,
      _password.text,
      (key) async => mounted ? TurnstileDialog.verify(context, key) : null,
    );
    if (mounted && auth.user != null) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    final busy = vm.busy;
    final error = vm.error;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final portrait = size.height > size.width;
    final artworkHeight = (size.height * .28).clamp(120.0, 280.0).toDouble();
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: colors.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          FutureBuilder<Uri?>(
            future: _background,
            builder: (_, snapshot) {
              final uri = snapshot.data;
              if (uri == null) return const SizedBox.shrink();
              final image = Image.network(
                uri.toString(),
                fit: portrait ? BoxFit.contain : BoxFit.cover,
                cacheWidth:
                    (size.width * MediaQuery.devicePixelRatioOf(context))
                        .clamp(360, 1800)
                        .round(),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              );
              if (!portrait) return image;
              return Align(
                alignment: Alignment.topCenter,
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: artworkHeight,
                    width: double.infinity,
                    child: image,
                  ),
                ),
              );
            },
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.surface.withValues(alpha: portrait ? .12 : .32),
                  colors.surface.withValues(alpha: portrait ? .24 : .48),
                  colors.surface.withValues(alpha: portrait ? 1 : .36),
                ],
                stops: portrait ? const [0, .20, .34] : null,
              ),
            ),
          ),
          SafeArea(
            minimum: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Material(
                      color: colors.surface,
                      shape: const CircleBorder(),
                      child: const BackButton(),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        portrait ? artworkHeight - 64 : 12,
                        20,
                        36,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 448),
                        child: Material(
                          elevation: 3,
                          shadowColor: colors.shadow.withValues(alpha: .24),
                          borderRadius: BorderRadius.circular(24),
                          color: colors.surfaceContainerHighest,
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Theme(
                              data: theme.copyWith(
                                inputDecorationTheme: theme.inputDecorationTheme
                                    .copyWith(fillColor: colors.surface),
                              ),
                              child: Form(
                                key: _form,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    FutureBuilder<Uint8List?>(
                                      future: _logo,
                                      builder: (_, snapshot) {
                                        final bytes = snapshot.data;
                                        if (bytes == null || bytes.isEmpty) {
                                          return const SizedBox.shrink();
                                        }
                                        return Image.memory(
                                          bytes,
                                          height: portrait ? 80 : 104,
                                          fit: BoxFit.contain,
                                          semanticLabel: 'Logo corporativo',
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox.shrink(),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 20),
                                    Text(
                                      'Bienvenido/a de vuelta',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Accede a tu cuenta',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 24),
                                    TextFormField(
                                      controller: _email,
                                      enabled: !busy,
                                      decoration: const InputDecoration(
                                        labelText: 'Correo electrónico',
                                        border: OutlineInputBorder(),
                                      ),
                                      keyboardType: TextInputType.emailAddress,
                                      autofillHints: const [
                                        AutofillHints.username,
                                      ],
                                      textInputAction: TextInputAction.next,
                                      autocorrect: false,
                                      validator: (value) =>
                                          value != null &&
                                              RegExp(
                                                r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                              ).hasMatch(value.trim())
                                          ? null
                                          : 'Ingresa un correo válido.',
                                    ),
                                    const SizedBox(height: 16),
                                    TextFormField(
                                      controller: _password,
                                      enabled: !busy,
                                      obscureText: _hidePassword,
                                      autofillHints: const [
                                        AutofillHints.password,
                                      ],
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      decoration: InputDecoration(
                                        labelText: 'Contraseña',
                                        border: const OutlineInputBorder(),
                                        suffixIcon: IconButton(
                                          tooltip: _hidePassword
                                              ? 'Mostrar contraseña'
                                              : 'Ocultar contraseña',
                                          onPressed: () => setState(
                                            () =>
                                                _hidePassword = !_hidePassword,
                                          ),
                                          icon: Icon(
                                            _hidePassword
                                                ? Icons.visibility
                                                : Icons.visibility_off,
                                          ),
                                        ),
                                      ),
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => _login(),
                                      validator: (value) =>
                                          value == null || value.isEmpty
                                          ? 'Ingresa tu contraseña.'
                                          : null,
                                    ),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => RecoveryPage.open(context),
                                        child: const Text(
                                          '¿Olvidaste tu contraseña?',
                                        ),
                                      ),
                                    ),
                                    if (error != null) ...[
                                      const SizedBox(height: 16),
                                      Semantics(
                                        liveRegion: true,
                                        child: Text(
                                          error,
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 24),
                                    FilledButton(
                                      onPressed: busy ? null : _login,
                                      child: busy
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Text('Ingresar'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
