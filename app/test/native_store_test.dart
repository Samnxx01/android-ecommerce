import 'package:app/features/menu/data/menu_repository_impl.dart';
import 'package:app/features/store/domain/store.dart';
import 'package:app/features/store/presentation/store_page.dart';
import 'package:app/features/store/presentation/store_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class FakeStore implements StoreRepository {
  @override
  Future<Company> businessModel() async =>
      const Company('Cómo funciona', {'Resumen': 'Información del modelo'}, {});
  @override
  Future<Company> company() async =>
      const Company('Tienda', {'Misión': 'Calidad'}, {});
  @override
  Future<List<Product>> products() async => const [
    Product(
      'Brocha',
      'Suave',
      '20',
      null,
      amount: 20,
      categoryId: 'tools',
      categoryName: 'ACCESORIOS',
    ),
    Product(
      'Labial',
      'Rosa',
      '130',
      null,
      amount: 130,
      categoryId: 'makeup',
      categoryName: 'MAQUILLAJE',
    ),
  ];
}

void main() {
  test('filter by category, description and numeric price', () async {
    final vm = StoreViewModel(FakeStore(), true);
    addTearDown(vm.dispose);
    await vm.refresh();
    vm.sortBy(CatalogOrder.priceDescending);
    expect(vm.products!.first.name, 'Labial');
    vm.sortBy(CatalogOrder.priceAscending);
    expect(vm.products!.first.name, 'Brocha');
    vm.chooseCategory('makeup');
    vm.search('ROSÁ lab');
    expect(vm.products!.single.name, 'Labial');
    vm.chooseCategory('tools');
    expect(vm.products, isEmpty);
    vm.resetFilters();
    expect(vm.products!.length, 2);
  });
  testWidgets('catalog uses two columns on a phone and four on desktop', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      Provider<StoreRepository>.value(
        value: FakeStore(),
        child: MaterialApp(
          home: Scaffold(
            body: StorePage(
              path: '/public/render/productos',
              links: const [],
              select: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cards = find.byType(AspectRatio);
    expect(cards, findsNWidgets(2));
    expect(tester.getTopLeft(cards.first).dy, tester.getTopLeft(cards.last).dy);
    expect(tester.getSize(cards.first).width, closeTo(172, 1));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(const Size(1480, 940));
    await tester.pumpAndSettle();
    expect(tester.getSize(cards.first).width, closeTo(325, 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('renders published business content in Flutter', (tester) async {
    const path = '/public/render/modelo-negocio';
    expect(StorePage.supports(Uri.https('mabsbygabs.com', path)), isTrue);
    await tester.pumpWidget(
      Provider<StoreRepository>.value(
        value: FakeStore(),
        child: MaterialApp(
          home: Scaffold(
            body: StorePage(path: path, links: const [], select: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cómo funciona'), findsOneWidget);
    expect(find.text('Información del modelo'), findsOneWidget);
  });
  test('cycle in parent nodes preserves visible descendants', () {
    const base = {'estadoRuta': true, 'layout': 'AdminLayout'};
    final menu = MenuDto.authorized([], [
      {...base, 'iud': 'a', 'padreId': 'b'},
      {...base, 'iud': 'b', 'padreId': 'a'},
      {
        ...base,
        'iud': 'c',
        'padreId': 'b',
        'name': 'Ventas',
        'path': '/ventas',
      },
    ]);
    expect(menu.single.name, 'Ventas');
  });

  test('native company view loads public fields', () async {
    final vm = StoreViewModel(FakeStore(), false);
    addTearDown(vm.dispose);
    await vm.refresh();
    expect(vm.company?.title, 'Tienda');
  });

  testWidgets('catalog filters products and opens native detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<StoreRepository>.value(
        value: FakeStore(),
        child: MaterialApp(
          home: Scaffold(
            body: StorePage(
              path: '/public/render/productos',
              links: const [],
              select: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Brocha'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'lab');
    await tester.pumpAndSettle();
    expect(find.text('Brocha'), findsNothing);
    await tester.ensureVisible(find.text('Labial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Labial'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Rosa'),
      ),
      findsOneWidget,
    );
  });
}
