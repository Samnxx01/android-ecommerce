import 'package:app/core/network/bearer_session.dart';
import 'package:app/core/network/web_session.dart';
import 'package:app/features/cart/data/cart_remote.dart';
import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/cart/presentation/cart_page.dart';
import 'package:app/features/cart/presentation/cart_view_model.dart';
import 'package:app/features/cart/presentation/add_to_cart.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late Dio client;
  late CartRemote remote;
  late CartViewModel vm;
  late List<RequestOptions> requests;
  late bool expired;
  late int status;
  setUp(() {
    requests = [];
    expired = false;
    status = 200;
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          requests.add(r);
          if (status != 200) {
            h.reject(
              DioException(
                requestOptions: r,
                response: Response(requestOptions: r, statusCode: status),
              ),
            );
            return;
          }
          final qty = r.method == 'PUT' ? r.data['cantidad'] : 1;
          final removed = r.method == 'DELETE';
          h.resolve(
            Response(
              requestOptions: r,
              statusCode: 200,
              data: {
                'ok': true,
                'data': {
                  'iud': 'cart',
                  'moneda': 'COP',
                  'total': removed ? 0 : 12700,
                  'items': [
                    if (!removed)
                      {
                        'iud': 'line',
                        'cantidad': qty,
                        'cantidadMaxima': 2,
                        'nombre': 'Labial',
                        'totalConImpuestos': 12700,
                        'stockDisponible': 3,
                        'colorNombre': 'Rosado',
                      },
                  ],
                },
              },
            ),
          );
        },
      ),
    );
    remote = CartRemote(client, BearerSession()..start('test-bearer'));
    vm = CartViewModel(remote, remote.sessionId, () => expired = true);
  });
  tearDown(() {
    vm.dispose();
    client.close(force: true);
  });
  test(
    'a new visitor can open an empty cart and create it on first add',
    () async {
      final empty = CartDto.parse({'items': [], 'total': 0, 'moneda': 'COP'});
      expect(empty.lines, isEmpty);
      expect(empty.canCheckout, isFalse);
      await remote.add(empty.id, 'product', 1, null);
      expect(requests.single.path, '/api/carrito/items');
      expect(
        () => CartDto.parse({
          'items': [
            {'iud': 'line', 'cantidad': 1},
          ],
        }),
        throwsA(CartFailure.unavailable),
      );
    },
  );

  test('session identifier is scoped and guest calls have no bearer', () async {
    final guest = CartRemote(client, null);
    await guest.fetch();
    await vm.refresh();
    expect(guest.sessionId, isNot(remote.sessionId));
    expect(requests.first.headers['Authorization'], isNull);
    expect(requests.last.headers['Authorization'], 'Bearer test-bearer');
    expect(requests.last.headers['x-session-id'], remote.sessionId);
    expect(requests.last.followRedirects, isFalse);
  });
  test('uses server totals and item ids, avoids duplicate taps and enforces limits', () async {
    final first = vm.add('product', 1, const Shade('Rosado', '#ABCDEF'));
    expect(await vm.add('product', 1, null), isFalse);
    expect(await first, isTrue);
    expect(requests.single.path, '/api/carrito/items');
    expect(requests.single.data, {
      'productoId': 'product',
      'cantidad': 1,
      'color': {'name': 'Rosado', 'pantone': '#ABCDEF', 'hex': '#ABCDEF'},
    });
    await vm.change(vm.cart!.lines.single, 2);
    expect(vm.cart!.total, 12700);
    expect(vm.cart!.count, 2);
    expect(requests.last.path, '/api/carrito/cart/items/line');
    expect(requests.last.method, 'PUT');
    expect(await vm.change(vm.cart!.lines.single, 3), isFalse);
    await vm.remove(vm.cart!.lines.single);
    expect(requests.last.method, 'DELETE');
    expect(vm.cart!.lines, isEmpty);
    expect(vm.cart!.canCheckout, isFalse);
    expect(requests.length, 3);
  });
  test('checkout never reuses a possibly closed cart id', () async {
    await vm.refresh();
    vm.leaveForCheckout();
    expect(vm.cart, isNull);
    await vm.add('p', 1, null);
    expect(requests.last.path, '/api/carrito/items');
    expect(
      requests.first.headers['x-session-id'],
      requests.last.headers['x-session-id'],
    );
  });

  test(
    '403 clears the stale cart without logging out or replaying a write',
    () async {
      await vm.refresh();
      status = 403;
      expect(await vm.add('product', 1, null), isFalse);
      expect(vm.error, contains('403'));
      expect(vm.error, isNot(contains('cantidad')));
      expect(vm.cart, isNull);
      expect(expired, isFalse);
      expect(requests.length, 2);
      status = 200;
      expect(await vm.refresh(), isTrue);
      expect(requests.last.path, '/api/carrito');
      expect(requests.last.headers['x-session-id'], remote.sessionId);
    },
  );

  test('expired session discards cart', () async {
    await vm.refresh();
    status = 401;
    expect(await vm.refresh(), isFalse);
    expect(expired, isTrue);
    expect(vm.cart, isNull);
  });
  test(
    'only server session cookies are accepted, without exposing JWT in JS',
    () {
      final values = WebSession.parse([
        'mabs_sess=private-part; HttpOnly; Secure; Path=/',
        'mabs_sess_1=second-part; HttpOnly; Secure; Path=/',
        'mabs_sess_2=; Max-Age=0; HttpOnly',
        'mabs_csrf=nonce; Secure',
        'unrelated=hidden',
      ]);
      expect(
        values.keys,
        unorderedEquals(['mabs_sess', 'mabs_sess_1', 'mabs_csrf']),
      );
      final script = WebSession.script(remote.sessionId, values['mabs_csrf']);
      expect(script, contains(remote.sessionId));
      expect(script, contains("location.origin !== 'https://mabsbygabs.com'"));
      expect(script, isNot(contains('private-part')));
      expect(script, isNot(contains('test-bearer')));
    },
  );
  testWidgets('native quantity and checkout controls', (tester) async {
    await tester.runAsync(vm.refresh);
    bool checkout = false;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: vm,
        child: MaterialApp(
          home: Scaffold(
            body: CartPage(back: () {}, checkout: () => checkout = true),
          ),
        ),
      ),
    );
    expect(find.text('Labial'), findsOneWidget);
    expect(find.text('Rosado'), findsOneWidget);
    await tester.tap(find.byTooltip('Aumentar cantidad'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('Finalizar compra'));
    expect(checkout, isTrue);
  });
  testWidgets('choice required for multiple shades', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddToCart(
            cart: vm,
            productId: 'p',
            shades: const [Shade('A', 'a'), Shade('B', 'b')],
          ),
        ),
      ),
    );
    final button = find.ancestor(
      of: find.text('Agregar al carrito'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });
}
