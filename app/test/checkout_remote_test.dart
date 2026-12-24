import 'package:app/features/cart/data/checkout_remote.dart';
import 'package:app/features/cart/domain/cart.dart';
import 'package:app/features/cart/domain/guest_billing.dart';
import 'package:app/features/cart/domain/checkout.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cart = Cart('c1', [CartLine('line', 'Labial', 1, 12000)], 'COP', 12000);
  const billing = GuestBilling(
    documentType: '13',
    number: '12345678',
    name: 'Ana',
    email: 'guest@example.org',
    phone: '3000000000',
    address: 'Calle 1',
    department: (id: 'dep', name: 'Huila'),
    city: (id: 'city', name: 'Neiva'),
  );
  late CheckoutRemote repository;
  late List<RequestOptions> calls;
  late String url;
  late int total;

  setUp(() {
    calls = [];
    url = 'https://checkout.wompi.co/p/?reference=r1';
    total = 12000;
    final client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    addTearDown(() => client.close(force: true));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          calls.add(request);
          final data = switch (request.path) {
            '/api/carrito/catalogos/facturacion' => {
              'data': {
                'tiposDocumento': [
                  {'codigo': '13', 'nombre': 'Cédula'},
                ],
                'departamentos': [
                  {
                    'departamentoId': 'dep',
                    'nombre': 'Huila',
                    'ciudades': [
                      {'ciudadId': 'city', 'nombre': 'Neiva'},
                    ],
                  },
                ],
              },
            },
            '/api/terceros/buscar' => {
              'requiereVerificacion': true,
              'correoEnmascarado': 'a***@example.org',
            },
            '/api/terceros/verificacion/solicitar' => {
              'correoEnmascarado': 'a***@example.org',
            },
            '/api/terceros/verificacion/validar' => {
              'encontrado': true,
              'edicionIdentidadBloqueada': true,
              'data': {
                'tipoDocumento': '13',
                'numeroDocumento': '12345678',
                'iud': 'customer-1',
                'nombreCompleto': 'Ana',
              },
            },
            '/api/carrito/c1/checkout' => {
              'carrito': {'total': total},
            },
            '/api/carrito/c1/pago/wompi' => {
              'wompiCheckoutUrl': url,
              'reference': 'r1',
            },
            _ => {'reference': 'r1', 'status': 'APPROVED'},
          };
          handler.resolve(Response(requestOptions: request, data: data));
        },
      ),
    );
    repository = CheckoutRemote(client, 'sid', null, () async => null);
  });

  test(
    'billing uses the public catalog and keeps the cart session for payment',
    () async {
      final catalog = await repository.billing.catalog();
      final department = catalog.departments.single;
      expect(catalog.documents.single.code, '13');
      expect(department.cities.single.name, 'Neiva');
      expect(await repository.billing.account(), isNull);
      final payment = await repository.start(cart, billing, 'challenge');
      expect(payment.url.toString(), url);
      expect(calls[1].data, {
        'datosFacturacion': {
          'tipoDocumento': '13',
          'numeroDocumento': '12345678',
          'tipoPersona': 'NATURAL',
          'nombreCompleto': 'Ana',
          'email': 'guest@example.org',
          'telefono': '3000000000',
          'direccion': 'Calle 1',
          'departamentoId': 'dep',
          'departamento': 'Huila',
          'ciudadId': 'city',
          'ciudad': 'Neiva',
          'pais': 'CO',
          'esTerceroAlterno': false,
        },
      });
      expect(calls[2].data['turnstileToken'], 'challenge');
      expect(await repository.status('c1', payment.reference), 'Pago aprobado');
      expect(calls.last.path, '/api/carrito/c1/pago/estado');
      expect(calls.last.queryParameters['reference'], 'r1');
      for (final request in calls.skip(1)) {
        expect(request.headers['x-session-id'], 'sid');
        expect(request.headers.containsKey('Authorization'), isFalse);
        expect(request.followRedirects, isFalse);
      }
    },
  );
  test('guest identity uses public endpoints before checkout', () async {
    final api = repository.billing;
    expect((await api.lookup(billing.number)).required, isTrue);
    expect(calls.single.queryParameters, {'numeroDocumento': billing.number});
    expect(await api.sendCode(billing.number), 'a***@example.org');
    expect(calls.last.data, {'numeroDocumento': billing.number});
    final identity = await api.verify(billing.number, '012345');
    expect(identity.locked, isTrue);
    expect(identity.data.customerId, 'customer-1');
    expect(calls.last.data, {
      'numeroDocumento': billing.number,
      'codigo': '012345',
    });
    expect(
      calls.every(
        (c) => !c.headers.containsKey('Authorization') && !c.followRedirects,
      ),
      isTrue,
    );
  });
  test('a changed total stops checkout before payment', () async {
    total++;
    await expectLater(
      repository.start(cart, billing, null),
      throwsA(isA<CheckoutFailure>()),
    );
    expect(calls, hasLength(1));
  });
  test('a URL outside Wompi is rejected', () async {
    url = 'https://mabsbygabs.com/public/render/home';
    await expectLater(
      repository.start(cart, billing, null),
      throwsA(isA<CheckoutFailure>()),
    );
  });
}
