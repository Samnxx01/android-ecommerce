import 'package:app/features/store/data/store_repository_impl.dart';
import 'package:app/features/store/domain/store.dart';
import 'package:app/features/store/presentation/contact_map.dart';
import 'package:app/features/store/presentation/store_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

StoreRepository profile(Map<String, dynamic> data) {
  final client = Dio(BaseOptions(baseUrl: 'https://example.org'));
  addTearDown(() => client.close(force: true));
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) {
        handler.resolve(
          Response(requestOptions: request, data: {'perfil': data}),
        );
      },
    ),
  );
  return StoreRepositoryImpl(client);
}

void main() {
  test('map uses the published street, city and department and escapes the address', () async {
    final company = await profile({
      'direccion_empresa': 'Calle 22 #5A-56',
      'direccion_empresa_relacion': {
        'ciudad': {'nombre_ciudad': 'Neiva'},
        'departamento_estado': {'nombre_Dapartamento': 'Huila'},
      },
    }).company();
    const expected = 'Calle 22 #5A-56, Neiva, Huila';
    expect(company.address, expected);
    final map = ContactMap(address: company.address);
    expect(map.mapUri.queryParameters['q'], expected);
    expect(map.mapUri.fragment, isEmpty);
    expect(map.mapUri.queryParameters['output'], 'embed');
    expect(map.searchUri.queryParameters['query'], expected);
    expect(map.searchUri.host, 'www.google.com');
  });

  testWidgets('contact shows Maps only for a published location', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      for (final address in ['Calle 1 & 2', '']) {
        await tester.pumpWidget(
          Provider<StoreRepository>.value(
            key: ValueKey(address),
            value: profile({
              'direccion_empresa': address,
              'razon_social': 'Tienda',
            }),
            child: MaterialApp(
              home: Scaffold(
                body: StorePage(
                  path: '/public/render/contactanos',
                  links: const [],
                  select: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tienda'), findsOneWidget);
        expect(
          find.byType(ContactMap),
          address.isEmpty ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('Abrir en Google Maps'),
          address.isEmpty ? findsNothing : findsOneWidget,
        );
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
