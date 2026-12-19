import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

class ContactMap extends StatefulWidget {
  const ContactMap({super.key, required this.address});

  final String address;

  Uri get mapUri =>
      Uri.https('www.google.com', '/maps', {'q': address, 'output': 'embed'});

  Uri get searchUri => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': address,
  });

  @override
  State<ContactMap> createState() => _ContactMapState();
}

class _ContactMapState extends State<ContactMap> {
  bool failed = false;
  bool loading = true;

  void handleError(WebResourceRequest request) {
    if (!mounted || failed) return;
    if (request.isForMainFrame == true ||
        (request.url.host == 'www.google.com' && request.url.path == '/maps')) {
      setState(() => failed = true);
    }
  }

  Future<void> openMaps() async {
    try {
      await InAppBrowser.openWithSystemBrowser(
        url: WebUri(widget.searchUri.toString()),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo abrir Google Maps. Puedes copiar la dirección.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final embedded =
        kIsWeb ||
        const {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
          TargetPlatform.windows,
        }.contains(defaultTargetPlatform);
    final src = const HtmlEscape().convert(widget.mapUri.toString());
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (embedded)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 260,
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: failed
                      ? Center(
                          child: TextButton.icon(
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reintentar cargar el mapa'),
                            onPressed: () => setState(() {
                              loading = true;
                              failed = false;
                            }),
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            InAppWebView(
                              initialData: InAppWebViewInitialData(
                                data:
                                    '''
<!doctype html>
<html lang="es"><head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>html,body,iframe{margin:0;border:0;width:100%;height:100%;display:block}</style>
</head><body>
<iframe title="Ubicación en Google Maps" src="$src" allowfullscreen></iframe>
</body></html>''',
                              ),
                              onReceivedError: (_, request, _) =>
                                  handleError(request),
                              onReceivedHttpError: (_, request, _) =>
                                  handleError(request),
                              onLoadStop: (_, _) {
                                if (mounted && loading) {
                                  setState(() => loading = false);
                                }
                              },
                            ),
                            if (loading)
                              const Align(
                                alignment: Alignment.topCenter,
                                child: LinearProgressIndicator(),
                              ),
                          ],
                        ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: openMaps,
            icon: const Icon(Icons.map_outlined),
            label: const Text('Abrir en Google Maps'),
          ),
        ],
      ),
    );
  }
}
