import 'dart:async';

import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/cart/domain/checkout.dart';
import 'package:app/features/cart/domain/guest_billing.dart';
import 'package:app/features/cart/data/guest_billing_remote.dart';
import 'package:app/features/cart/presentation/checkout_page.dart';
import 'package:app/features/cart/presentation/guest_billing_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const sample = GuestBilling(
  number: '12345678',
  documentType: '13',
  customerId: 'abc',
  name: 'Ana',
  email: 'ana@example.org',
  phone: '3100000000',
  address: 'Calle 1',
  department: (id: '', name: 'bogota'),
  city: (id: '', name: 'bogota'),
);

class _Billing extends Fake implements GuestBillingRepository {
  BillingIdentity? profile;
  bool registered = false;
  int searches = 0;
  Completer<BillingChallenge>? pending;

  @override
  Future<BillingIdentity?> account() async => profile;
  @override
  Future<BillingCatalog> catalog() async => (
    documents: [
      const BillingDocument('13', 'Cédula', min: 8, max: 10, numeric: true),
      const BillingDocument('31', 'NIT', min: 9, max: 9, numeric: true),
    ],
    departments: [
      (
        location: (id: '1', name: 'Bogotá'),
        cities: [(id: '2', name: 'Bogotá')],
      ),
      (location: (id: '3', name: 'Huila'), cities: [(id: '4', name: 'Neiva')]),
    ],
  );
  @override
  Future<BillingChallenge> lookup(String number) async {
    searches++;
    if (pending != null) return pending!.future;
    return (required: registered, maskedEmail: 'a***@example.org');
  }

  @override
  Future<String> sendCode(String number) async => 'a***@example.org';
  @override
  Future<BillingIdentity> verify(String number, String code) async {
    if (code != '012345') throw CartFailure.rejected;
    return (data: sample, locked: true);
  }
}

class _Checkout extends Fake implements CheckoutRepository {
  @override
  final _Billing billing = _Billing();
  GuestBilling? sent;
  @override
  Future<String?> siteKey() async => null;
  @override
  Future<Payment> start(Cart cart, GuestBilling billing, String? token) async {
    sent = billing;
    throw const CheckoutFailure('Pago simulado');
  }
}

Future<void> _open(WidgetTester tester, _Checkout checkout) async {
  await tester.pumpWidget(
    Provider<CheckoutRepository>.value(
      value: checkout,
      child: MaterialApp(
        home: CheckoutPage(
          cart: const Cart(
            'id',
            [CartLine('id', 'Labial', 1, 9000)],
            'COP',
            9000,
          ),
          back: (_) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, String key, String value) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> select(WidgetTester tester, int index, String label) async {
  await tap(
    tester,
    find.byWidgetPredicate((w) => w is DropdownButtonFormField).at(index),
  );
  await tap(tester, find.text(label).last);
}

void main() {
  testWidgets('new company validates location and confirms before paying', (
    tester,
  ) async {
    final checkout = _Checkout();
    await _open(tester, checkout);
    await tap(tester, find.text('Empresa'));
    await fill(tester, 'numeroDocumento', '1234');
    await tester.pump(const Duration(milliseconds: 500));
    expect(checkout.billing.searches, 0);
    await fill(tester, 'numeroDocumento', '123456789');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nombreCompleto')), findsNothing);
    await fill(tester, 'dv', '0');
    await fill(tester, 'razonSocial', ' Empresa SAS ');
    await fill(tester, 'email', 'guest@example.org');
    await fill(tester, 'telefono', '3000000000');
    await fill(tester, 'direccion', 'Calle 1');
    await select(tester, 1, 'Bogotá');
    await select(tester, 2, 'Bogotá');
    await select(tester, 1, 'Huila');
    await tap(tester, find.text('Continuar al pago'));
    expect(find.text('Selecciona una opción'), findsOneWidget);
    await select(tester, 2, 'Neiva');
    await tap(tester, find.text('Continuar al pago'));
    expect(checkout.sent, isNull);
    await tap(tester, find.text('Pagar con Wompi'));
    final payload = checkout.sent!.toJson();
    expect(payload['tipoPersona'], 'JURIDICA');
    expect(payload['razonSocial'], 'Empresa SAS');
    expect(payload['dv'], '0');
    expect(payload.containsKey('nombreCompleto'), isFalse);
    expect(payload['ciudadId'], '4');
    expect(payload['departamentoId'], '3');
  });

  testWidgets('registered guest must verify before seeing private fields', (
    tester,
  ) async {
    final checkout = _Checkout();
    checkout.billing.registered = true;
    await _open(tester, checkout);
    await fill(tester, 'numeroDocumento', sample.number);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.textContaining('a***@example.org'), findsOneWidget);
    expect(find.byKey(const ValueKey('email')), findsNothing);
    await tap(tester, find.text('Enviar código'));
    await tap(tester, find.text('Cancelar'));
    await tap(tester, find.text('Completar facturación'));
    expect(checkout.billing.searches, 1);
    final code = find.widgetWithText(TextField, 'Código de verificación');
    await tester.enterText(code, '123456');
    await tap(tester, find.text('Validar'));
    expect(find.textContaining('No pudimos verificar'), findsOneWidget);
    expect(find.text(sample.email), findsNothing);
    await tester.enterText(code, '012345');
    await tap(tester, find.text('Validar'));
    expect(find.text(sample.email), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('email')),
              matching: find.byType(TextField),
            ),
          )
          .readOnly,
      isTrue,
    );
    await tap(tester, find.text('Continuar al pago'));
    await tap(tester, find.text('Pagar con Wompi'));
    expect(checkout.sent!.customerId, 'abc');
    expect(checkout.sent!.city.id, '2');
  });

  testWidgets(
    'changing recipient clears identity and ignores obsolete lookups',
    (tester) async {
      final repo = _Billing()..profile = (data: sample, locked: true);
      final model = GuestBillingViewModel(repo);
      addTearDown(model.dispose);
      await model.load();
      expect(model.confirm()!.customerId, 'abc');
      model.switchRecipient(true);
      expect(model.email, isEmpty);
      expect(model.confirm(), isNull);
      final pending = Completer<BillingChallenge>();
      repo.pending = pending;
      model.changeNumber('87654321');
      await tester.pump(const Duration(milliseconds: 500));
      model.switchRecipient(false);
      pending.complete((required: true, maskedEmail: 'private'));
      await tester.pump();
      expect(model.maskedEmail, isEmpty);
      expect(model.confirm()!.alternate, isFalse);
      expect(model.confirm()!.customerId, 'abc');
    },
  );
}
