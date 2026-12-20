import 'package:dio/dio.dart';
import 'package:app/features/store/data/home_repository_impl.dart';
import 'package:app/features/store/data/store_repository_impl.dart';
import 'package:app/features/store/domain/home.dart';
import 'package:app/features/store/domain/store.dart';
import 'package:app/features/store/presentation/store_page.dart';
import 'package:app/features/store/presentation/home_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';

class FakeHome implements HomeRepository {
  @override
  Future<HomeContent> load({void Function(HomeContent)? onPreview}) async =>
      const HomeContent(
        categories: [
          HomeCategory('a', 'Maquillaje', null),
          HomeCategory('b', 'Servicios', null),
        ],
        heading: 'Bienvenida a la tienda',
        products: [
          Product(
            'Labial',
            'Mate',
            '100',
            null,
            categoryId: 'a',
            featured: true,
          ),
          Product('Corte', 'Estudio', '150', null, categoryId: 'b'),
        ],
      );
}

void main() {
  test('Home reads slides, section, promotions and product categories from the API', () async {
    final client = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
    addTearDown(() => client.close(force: true));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final body = switch (request.path) {
            '/api/configuration/contenido/destacado/lista' => {
              'publicidades': [
                {
                  'presentacion': 'SECCION',
                  'tittle': '<b>Tu tienda</b>',
                  'body': 'Descubre&nbsp;MABS',
                },
                {
                  'presentacion': 'CARRUSEL',
                  'diapositivas': [
                    {
                      'orden': 1,
                      'img': {'iud': 'segundo'},
                      'buttonLink': 'https://example.org',
                    },
                    {
                      'orden': 0,
                      'img': {'iud': 'primero'},
                      'buttonText': 'Comprar',
                      'buttonLink': '/public/render/productos',
                    },
                  ],
                },
                {
                  'presentacion': 'WIDGET-PLASMADO',
                  'imagenes': [
                    {'iud': 'promo'},
                  ],
                },
              ],
            },
            '/api/productos/categorias' => {
              'data': [
                {
                  'nivel': 1,
                  'nombre': 'Belleza',
                  'iud': 'cat',
                  'media': {'url': '/foto'},
                },
              ],
            },
            '/api/productos/catalogo' => {
              'data': [
                {
                  'nombre': 'Rubor',
                  'categoria': {'iud': 'cat'},
                  'productoVentaRelacion': {'destacado': true},
                },
              ],
            },
            _ => throw StateError(request.path),
          };
          handler.resolve(Response(requestOptions: request, data: body));
        },
      ),
    );
    HomeContent? preview;
    final home = await HomeRepositoryImpl(
      client,
      StoreRepositoryImpl(client),
    ).load(onPreview: (value) => preview = value);
    expect(preview?.categories.single.name, 'Belleza');
    expect(preview?.products, isEmpty);
    expect(home.heading, 'Tu tienda');
    expect(home.message, 'Descubre MABS');
    expect(
      home.banners.first.image.toString(),
      'https://api.example.com/api/configuration/contenido/destacado/media/primero',
    );
    expect(home.banners.first.target?.path, '/public/render/productos');
    expect(home.banners.last.target, isNull);
    expect(home.promotions.single.image.pathSegments.last, 'promo');
    expect(home.categories.single.image?.path, '/foto');
    expect(home.products.single.featured, isTrue);
    expect(home.products.single.categoryId, home.categories.single.id);
  });
  test(
    'categories filter the catalog without changing the featured selection',
    () async {
      final vm = HomeViewModel(FakeHome());
      addTearDown(vm.dispose);
      await vm.refresh();
      expect(vm.visible.single.name, 'Labial');
      vm.filter('b');
      expect(vm.visible.single.name, 'Corte');
      vm.filter(null);
      expect(vm.visible.single.name, 'Labial');
    },
  );

  testWidgets(
    'Inicio renders the storefront without requesting the company profile',
    (tester) async {
      final products = Uri.https('mabsbygabs.com', '/public/render/productos');
      Uri? selected;
      await tester.pumpWidget(
        Provider<HomeRepository>.value(
          value: FakeHome(),
          child: MaterialApp(
            home: Scaffold(
              body: StorePage(
                path: '/public/render/home',
                links: [('Productos', products)],
                select: (uri) => selected = uri,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Soluciones a tus necesidades'), findsOneWidget);
      expect(find.text('Productos destacados'), findsOneWidget);
      expect(find.text('Labial'), findsOneWidget);
      expect(find.text('Quiénes somos'), findsNothing);
      await tester.tap(find.text('Servicios').first);
      await tester.pumpAndSettle();
      expect(find.text('Corte'), findsOneWidget);
      expect(find.text('Labial'), findsNothing);
      final link = find.text('Ver todos los productos');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      expect(selected, products);
    },
  );
}
