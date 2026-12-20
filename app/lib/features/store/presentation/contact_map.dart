import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

class ContactMap extends StatelessWidget {
  const ContactMap({super.key, required this.address});

  final String address;

  Uri get searchUri => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': address,
  });

  Future<void> openMaps(BuildContext context) async {
    try {
      await InAppBrowser.openWithSystemBrowser(
        url: WebUri(searchUri.toString()),
      );
    } catch (_) {
      if (!context.mounted) return;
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: OutlinedButton.icon(
      onPressed: () => openMaps(context),
      icon: const Icon(Icons.map_outlined),
      label: const Text('Abrir en Google Maps'),
    ),
  );
}
