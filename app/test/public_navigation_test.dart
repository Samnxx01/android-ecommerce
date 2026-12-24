import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/cart/domain/guest_billing.dart';
import 'package:app/features/cart/presentation/datos_facturacion_invitado_modal.dart';
import 'package:app/features/cart/domain/checkout.dart';
import 'package:app/features/cart/presentation/checkout_page.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/presentation/menu_view_model.dart';
import 'package:app/features/menu/presentation/public_home.dart';
import 'package:app/features/cart/presentation/cart_view_model.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _Menu implements MenuRepository {
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<List<MenuItemRoute>> load() async => [
    for (final path in ['productos', 'sin-vista', 'carrito'])
      MenuItemRoute(
        path,
        Uri.https('mabsbygabs.com', '/public/render/$path'),
        const [],
      ),
  ];
}

class _Cart extends Fake implements CartRepository {
  @override
  Future<Cart> fetch() async =>
      const Cart('id', [CartLine('item', 'Labial', 1, 12000)], 'COP', 12000);
}

class _Checkout extends Fake implements CheckoutRepository {
  @override
  final billing = _Billing();
}

class _Billing extends Fake implements GuestBillingRepository {
  @override
  Future<BillingIdentity?> account() async => null;
  @override
  Future<BillingCatalog> catalog() async => (
    documents: [const BillingDocument('CC', 'Cédula')],
    departments: [
      (location: (id: 'd', name: 'Huila'), cities: [(id: 'n', name: 'Neiva')]),
    ],
  );
}

void main() {
  test('only HTTPS checkout from Wompi can open the payment view', () {
    expect(
      isWompiCheckout(Uri.parse('https://checkout.wompi.co/p/?ref=1')),
      isTrue,
    );
    for (final url in [
      'https://mabsbygabs.com/public/render/finalizar-compra',
      'http://checkout.wompi.co',
      'https://checkout.wompi.co.example.org/',
      'https://user@checkout.wompi.co/',
      'https://checkout.wompi.co:444/',
    ]) {
      expect(isWompiCheckout(Uri.parse(url)), isFalse);
    }
  });

  testWidgets(
    'unknown destinations stay native and checkout starts in Flutter',
    (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => MenuViewModel(WatchMenu(_Menu()), () {}),
            ),
            ChangeNotifierProvider(
              create: (_) => CartViewModel(_Cart(), 'sid', () {}),
            ),
            Provider<CheckoutRepository>.value(value: _Checkout()),
          ],
          child: MaterialApp(
            home: PublicHome(
              initialUri: Uri.https(
                'mabsbygabs.com',
                '/public/render/sin-vista',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InAppWebView), findsNothing);
      await tester.tap(find.text('Explorar'));
      await tester.pumpAndSettle();
      expect(find.text('sin-vista'), findsNothing);
      expect(find.text('productos'), findsOneWidget);
      await tester.tap(find.text('carrito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finalizar compra'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsOneWidget);
      expect(find.byType(InAppWebView), findsNothing);
      expect(find.byType(DatosFacturacionInvitadoModal), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(DatosFacturacionInvitadoModal), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Labial'), findsOneWidget);
    },
  );
}
