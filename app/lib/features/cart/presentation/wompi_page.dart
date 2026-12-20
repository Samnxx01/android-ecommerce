import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/checkout.dart';

class WompiPage extends StatefulWidget {
  const WompiPage({super.key, required this.url});
  final Uri url;

  @override
  State<WompiPage> createState() => _WompiPageState();
}

class _WompiPageState extends State<WompiPage> {
  bool failed = false;
  bool closing = false;

  void finish() {
    if (!mounted || closing) return;
    closing = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pago con Wompi'),
      leading: CloseButton(onPressed: finish),
    ),
    body: SafeArea(
      child: failed || !isWompiCheckout(widget.url)
          ? Center(
              child: TextButton(
                onPressed: finish,
                child: const Text('No se pudo abrir Wompi. Consultar estado'),
              ),
            )
          : InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.url.toString())),
              initialSettings: InAppWebViewSettings(
                useShouldOverrideUrlLoading: true,
                allowFileAccess: false,
                allowContentAccess: false,
              ),
              shouldOverrideUrlLoading: (_, action) async {
                final url = action.request.url;
                if (url == null || url.scheme != 'https') {
                  return NavigationActionPolicy.CANCEL;
                }
                if (!action.isForMainFrame || isWompiCheckout(url)) {
                  return NavigationActionPolicy.ALLOW;
                }
                if (url.host != 'mabsbygabs.com' &&
                    url.port == 443 &&
                    url.userInfo.isEmpty) {
                  // The bank's own authorization screen belongs in the system browser.
                  try {
                    await InAppBrowser.openWithSystemBrowser(url: url);
                  } catch (_) {
                    if (mounted) setState(() => failed = true);
                    return NavigationActionPolicy.CANCEL;
                  }
                }
                finish();
                return NavigationActionPolicy.CANCEL;
              },
              onReceivedError: (_, request, _) {
                if (mounted && request.isForMainFrame == true) {
                  setState(() => failed = true);
                }
              },
            ),
    ),
  );
}
