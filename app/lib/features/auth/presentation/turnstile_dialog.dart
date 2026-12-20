import 'package:app/env.dart' as env;
import 'package:cloudflare_turnstile/cloudflare_turnstile.dart';
import 'package:material_ui/material_ui.dart';

/// Each dialog owns a fresh challenge; its token is sent immediately and once.
class TurnstileDialog extends StatefulWidget {
  const TurnstileDialog({
    required this.siteKey,
    this.action = 'login',
    super.key,
  });

  final String siteKey;
  final String action;

  static Future<String?> verify(
    BuildContext context,
    String siteKey, {
    String action = 'login',
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TurnstileDialog(siteKey: siteKey, action: action),
    );
  }

  @override
  State<TurnstileDialog> createState() => _TurnstileDialogState();
}

class _TurnstileDialogState extends State<TurnstileDialog> {
  int _attempt = 0;
  bool _completed = false;
  String? _error;

  void _failed(String message) {
    if (!mounted || _completed) return;
    setState(() => _error = message);
  }

  void _received(String token) {
    if (!mounted || _completed || token.isEmpty || _error != null) return;
    _completed = true;
    Navigator.of(context).pop(token);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verificación de seguridad'),
    content: SizedBox(
      width: 300,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.action == 'login'
                  ? 'Completa la verificación de Cloudflare para ingresar.'
                  : 'Completa la verificación de Cloudflare para pagar.',
            ),
            const SizedBox(height: 16),
            if (_error == null)
              CloudflareTurnstile(
                key: ValueKey(_attempt),
                siteKey: widget.siteKey,
                action: widget.action,
                baseUrl: env.turnstileBaseUrl,
                options: TurnstileOptions(
                  theme: TurnstileTheme.light,
                  size: TurnstileSize.compact,
                  language: 'es',
                ),
                onTokenReceived: _received,
                onTokenExpired: () =>
                    _failed('La verificación expiró. Intenta nuevamente.'),
                onTimeout: () => _failed(
                  'La verificación tardó demasiado. Intenta nuevamente.',
                ),
                onError: (_) => _failed(
                  'No se pudo completar la verificación. Revisa tu conexión.',
                ),
              )
            else
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () {
          _completed = true;
          Navigator.of(context).pop();
        },
        child: const Text('Cancelar'),
      ),
      if (_error != null)
        FilledButton(
          onPressed: () => setState(() {
            _attempt++;
            _error = null;
          }),
          child: const Text('Reintentar'),
        ),
    ],
  );
}
