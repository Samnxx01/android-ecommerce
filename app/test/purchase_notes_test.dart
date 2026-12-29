import 'dart:async';

import 'package:app/core/network/bearer_session.dart';
import 'package:app/core/network/socket_events.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:app/features/menu/domain/menu.dart';
import 'package:app/features/menu/domain/native_route.dart';
import 'package:app/features/purchase_notes/data/note_dto.dart';
import 'package:app/features/purchase_notes/data/purchase_notes_remote.dart';
import 'package:app/features/purchase_notes/domain/purchase_notes.dart';
import 'package:app/features/purchase_notes/presentation/purchase_notes_page.dart';
import 'package:app/features/purchase_notes/presentation/purchase_notes_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const view =
    '/admin/inventory/dian/consultar-factura-electronica/notas-debido-y-credito';
const api = '/api/inventario/compras/notas';
const orderApi = '/api/inventario/compras/ordenes';
const credit = NoteConcept('PR', 'Precio', 'CREDITO', NoteMode.price);
const debit = NoteConcept('P2', 'Precio', 'DEBITO', NoteMode.price);

void main() {
  late Dio dio;
  late PurchaseNotesRemote remote;
  late StreamController<SocketInvalidation> events;
  late List<RequestOptions> calls;
  late String state;
  late bool write;
  late List<Map<String, dynamic>> transitions;
  Map<String, dynamic> row() => {
    'iud': 'A',
    '_id': 'legacy',
    'numero': 'NC-1',
    'estadoCodigo': state,
    'naturaleza': 'CREDITO',
    'emisor': 'EMPRESA',
    'conceptoCodigo': 'PR',
    'facturaProveedorId': {'iud': 'F'},
    'totales': {'total': 75},
    'items': [
      {'sku': 'X', 'cantidad': 2, 'diferencia': 5},
    ],
  };
  setUp(() {
    calls = [];
    events = StreamController<SocketInvalidation>.broadcast(sync: true);
    state = 'APROBADA';
    write = true;
    transitions = [
      {
        'accion': 'APLICAR',
        'nombre': 'Aplicar',
        'estadoDestinoCodigo': 'APLICADA',
      },
      {'accion': '../otra'},
    ];
    dio = Dio(BaseOptions(baseUrl: 'https://example.org'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) {
          calls.add(r);
          final raw = switch (r.path) {
            '/api/seguridad/rutas/mis-acciones' => {
              'data': {
                'metodos': ['GET', if (write) 'POST'],
              },
            },
            api when r.method == 'GET' => {
              'data': [row()],
            },
            api => {'data': row()},
            '$api/A' => {'data': row(), 'transicionesPermitidas': transitions},
            '$api/A/acciones/aplicar' => {
              'data': {...row(), 'estadoCodigo': 'APLICADA'},
            },
            '$api/facturas/F/resumen' => {
              'data': {
                'valorOriginal': 100,
                'creditos': 30,
                'debitos': 5,
                'saldoNeto': 75,
              },
            },
            '$api/config/conceptos' => {
              'data': [
                {
                  'codigo': 'PR',
                  'naturaleza': 'CREDITO',
                  'afectaCosto': true,
                  'emisoresPermitidos': ['EMPRESA'],
                },
                {'codigo': 'OLD', 'activo': false, 'naturaleza': 'CREDITO'},
              ],
            },
            '$orderApi/O' => {
              'data': {
                'items': [
                  {'sku': 'x', 'cantidadRecibida': 1, 'costoUnitario': 20},
                  {'sku': 'X', 'cantidadOrdenada': 2, 'costoUnitario': 24},
                ],
              },
            },
            '$api/importar-xml' => {
              'data': row(),
              'inconsistente': true,
              'errores': [
                {'mensaje': 'Revisar factura'},
              ],
            },
            _ => throw StateError('Petición inesperada ${r.path}'),
          };
          h.resolve(
            Response<dynamic>(requestOptions: r, data: raw, statusCode: 200),
          );
        },
      ),
    );
    remote = PurchaseNotesRemote(
      GovernanceRemote(dio, BearerSession()..start('test')),
      events: events.stream,
    );
  });
  tearDown(() async {
    dio.close();
    await events.close();
  });

  test('resuelve el slug de la web sin absorber configuración ni dominios externos', () {
    NativeRoute route(String host, String path) =>
        NativeRoute.resolve(MenuItemRoute('Notas', Uri.https(host, path), []));
    expect(route('mabsbygabs.com', view).page, ServicePage.purchaseNotes);
    expect(
      route('mabsbygabs.com', view.replaceFirst('debido', 'debito')).page,
      ServicePage.purchaseNotes,
    );
    expect(route('example.org', view).page, isNull);
    expect(
      route('mabsbygabs.com', '/admin/dian/configuracion').page,
      ServicePage.dianSettings,
    );
  });

  test('paginación, cabeceras, id público y resumen', () async {
    final page = await remote.list(view, (
      nature: 'CREDITO',
      issuer: 'EMPRESA',
      status: '',
      concept: '',
      from: '',
      to: '',
    ), 2);
    expect(calls.first.queryParameters, {
      'page': 2,
      'limit': 20,
      'naturaleza': 'CREDITO',
      'emisor': 'EMPRESA',
    });
    expect(calls.first.headers['x-mabs-vista'], view);
    final n = page.rows.single;
    expect(n.id, 'A');
    expect(n.lines.single.sku, 'X');
    expect((await remote.summary(view, n.invoice))['saldoNeto'], 75);
  });

  test(
    'solo actúa según transiciones del rol y revalida antes de aplicar',
    () async {
      final n = await remote.detail(view, 'A');
      final action = n.actions.single;
      expect(action.slug, 'aplicar');
      final change = ChangeNoteState(remote);
      write = false;
      await expectLater(
        change(view, n, action, 'k'),
        throwsA(NoteFailure.denied),
      );
      write = true;
      state = 'RECHAZADA';
      await expectLater(
        change(view, n, action, 'k'),
        throwsA(NoteFailure.conflict),
      );
      state = n.state;
      final old = transitions;
      transitions = [];
      await expectLater(
        change(view, n, action, 'k'),
        throwsA(NoteFailure.conflict),
      );
      expect(calls.where((r) => r.method == 'POST'), isEmpty);
      transitions = old;
      expect((await change(view, n, action, 'k')).state, 'APLICADA');
      expect(calls.last.headers['Idempotency-Key'], 'k');
      expect(calls.last.data, isEmpty);
    },
  );

  test('precios de crédito y débito respetan cantidades y costo previo de la orden', () async {
    final lines = await remote.lines(view, 'O', returns: false);
    expect(lines.single.quantity, 3);
    expect(lines.single.cost, 20);
    Adjustment draft(NoteConcept c, num qty, num price) =>
        Adjustment('O', c, items: [NoteLine('X', qty, price: price)]);
    expect(() => draft(credit, 4, 10).validate(lines), throwsFormatException);
    expect(() => draft(credit, 1, 21).validate(lines), throwsFormatException);
    expect(() => draft(debit, 2, 19).validate(lines), throwsFormatException);
    draft(debit, 2, 21).validate(lines);
    await remote.create(view, draft(credit, 2, 15), 'adjustment');
    expect(calls.last.data, {
      'ordenCompraId': 'O',
      'conceptoCodigo': 'PR',
      'items': [
        {'sku': 'X', 'cantidad': 2, 'valorUnitarioNuevo': 15},
      ],
    });
  });

  test('devoluciones respetan el índice de recepción y excluyen documentos anulados', () {
    final data = {
      'items': [
        {'sku': 'ABC', 'cantidad': 2, 'recepcionItemIndex': 7},
      ],
    };
    final lines = linesOf(data, returns: true);
    const concept = NoteConcept(
      'DEV',
      'Devolución',
      'CREDITO',
      NoteMode.returned,
    );
    final draft = Adjustment(
      'O',
      concept,
      returnId: 'D',
      items: [NoteLine('ABC', 2, index: lines.single.index)],
    );
    draft.validate(lines);
    expect(adjustmentBody(draft)['items'].first['recepcionItemIndex'], 7);
    expect(
      () => linesOf({...data, 'estadoCodigo': 'ANULADA'}, returns: true),
      throwsA(NoteFailure.conflict),
    );
    expect(
      () => const Adjustment('O', concept).validate(lines),
      throwsFormatException,
    );
  });

  test(
    'importación XML reporta inconsistencias sin enviar líneas inventadas',
    () async {
      final n = await remote.importXml(
        view,
        const SupplierXml('<Nota/>', invoice: 'F'),
        'import',
      );
      expect(calls.last.data, {'xml': '<Nota/>', 'facturaProveedorId': 'F'});
      expect(n.inconsistent, isTrue);
      expect(n.messages, ['Revisar factura']);
    },
  );

  testWidgets(
    'socket conserva filtros y agrupa cambios durante la confirmación',
    (tester) async {
      final m = PurchaseNotesViewModel(remote, view, () async => true);
      final initial = m.list(next: 2);
      await tester.pump(const Duration(milliseconds: 1));
      await initial;
      expect(m.writable, isTrue);
      final confirmation = Completer<NoteSubmission?>();
      final result = m.review(() => confirmation.future);
      for (var i = 0; i < 3; i++) {
        events.add(
          const SocketInvalidation(
            'inventario:invalidado',
            scopes: {'notas-compra'},
          ),
        );
      }
      await tester.pump(const Duration(milliseconds: 350));
      expect(calls.where((r) => r.path == api), hasLength(1));
      confirmation.complete(null);
      await result;
      await tester.pump(const Duration(milliseconds: 350));
      expect(calls.where((r) => r.path == api), hasLength(2));
      expect(m.page, 2);
      m.dispose();
      expect(events.hasListener, isFalse);
    },
  );

  testWidgets('el detalle en modo lectura no ofrece aplicar ni crear notas', (
    tester,
  ) async {
    write = false;
    await tester.pumpWidget(
      Provider<PurchaseNotesRepository>.value(
        value: remote,
        child: MaterialApp(
          home: PurchaseNotesPage(
            view: view,
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Crear ajuste'), findsNothing);
    await tester.tap(find.text('Crédito · NC-1'));
    await tester.pumpAndSettle();
    expect(find.text('Aplicar'), findsNothing);
    expect(find.text('Resumen de la factura'), findsOneWidget);
  });
  testWidgets('cancelar la confirmación no registra el XML', (tester) async {
    tester.view.physicalSize = const Size(860, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      Provider<PurchaseNotesRepository>.value(
        value: remote,
        child: MaterialApp(
          home: PurchaseNotesPage(
            view: view,
            back: () {},
            validate: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar XML'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '<Nota/>');
    await tester.tap(find.text('Revisar'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar registro'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('<Nota/>'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(calls.where((r) => r.method == 'POST'), isEmpty);
  });
}
