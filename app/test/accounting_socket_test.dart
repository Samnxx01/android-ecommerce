import 'dart:async';

import 'package:app/core/network/bearer_session.dart';
import 'package:app/core/network/socket_events.dart';
import 'package:app/features/accounting/data/accounting_remote.dart';
import 'package:app/features/accounting/domain/accounting.dart';
import 'package:app/features/accounting/presentation/accounting_view_model.dart';
import 'package:app/features/governance/data/governance_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository extends AccountingRemote {
  _Repository(Stream<SocketInvalidation> events)
    : super(GovernanceRemote(Dio(), BearerSession()), events: events);

  final requests = <({int page, String search, DateTime period})>[];
  Completer<void>? waiting;
  int saves = 0;

  @override
  Future<AccountingList> list(
    String view,
    AccountingArea area, {
    required int page,
    required String search,
    required DateTime period,
  }) async {
    requests.add((page: page, search: search, period: period));
    if (waiting != null) await waiting!.future;
    return AccountingList(
      [AccountingEntry('1', 'Versión ${requests.length}', const {})],
      56,
      const {AccountingAction.delete},
    );
  }

  @override
  Future<void> save(String view, AccountingChange change) async {
    saves++;
  }
}

void main() {
  const tick = Duration(milliseconds: 300);
  const inventory = 'inventario:invalidado';
  const payment = SocketInvalidation(
    'parametrizacion:invalidada',
    scopes: {'metodos-pago'},
  );
  late StreamController<SocketInvalidation> events;
  late _Repository repo;

  setUp(() {
    events = StreamController<SocketInvalidation>.broadcast(sync: true);
    repo = _Repository(events.stream);
  });
  tearDown(() => events.close());

  AccountingViewModel screen(AccountingArea area) => AccountingViewModel(
    repo,
    area,
    '/admin/inventory/contable',
    () async => true,
  );

  test('distribuye por ámbito y recurso sin procesar eventos ajenos', () async {
    final calls = <AccountingArea>[];
    final subscriptions = [
      for (final area in AccountingArea.values)
        repo.changes(area).listen((_) => calls.add(area)),
    ];
    events.add(
      SocketInvalidation.fromPayload(inventory, {
        'resource': '/config/reglas-contables/:codigo',
        'scopes': ['configuracion', 'catalogos'],
      }),
    );
    expect(calls, [AccountingArea.rules]);
    calls.clear();
    events.add(payment);
    expect(calls, [AccountingArea.payments, AccountingArea.gateways]);
    calls.clear();
    events.add(
      SocketInvalidation.fromPayload(inventory, {
        'scopes': ['movimientos', 'comprobantes', 'stock'],
      }),
    );
    events.add(const SocketInvalidation(inventory, scopes: {'proveedores'}));
    events.add(const SocketInvalidation('auditoria-crud:invalidada'));
    events.add(
      const SocketInvalidation('parametrizacion:invalidada', scopes: {'seo'}),
    );
    expect(calls, [AccountingArea.vouchers]);
    for (final sub in subscriptions) {
      await sub.cancel();
    }
  });

  testWidgets('agrupa avisos y reconexión conservando búsqueda, mes y página', (
    tester,
  ) async {
    final model = screen(AccountingArea.vouchers);
    await model.load(month: DateTime(2026, 3), search: 'CE', next: 2);
    for (var i = 0; i < 5; i++) {
      events.add(const SocketInvalidation(inventory, scopes: {'comprobantes'}));
    }
    await tester.pump(tick);
    expect(repo.requests, hasLength(2));
    expect(repo.requests.last, (
      page: 2,
      search: 'CE',
      period: DateTime(2026, 3),
    ));
    expect(model.data!.items.single.title, 'Versión 2');
    events.add(const SocketInvalidation(''));
    await tester.pump(tick);
    expect(repo.requests, hasLength(3));
    events.add(const SocketInvalidation(''));
    model.dispose();
    expect(events.hasListener, isFalse);
    await tester.pump(tick);
    expect(repo.requests, hasLength(3));
  });

  testWidgets('aplaza la consulta durante la edición y refresca al cancelar', (
    tester,
  ) async {
    final model = screen(AccountingArea.payments);
    await model.load();
    final row = model.data!.items.single;
    final draft = Completer<AccountingChange?>();
    final dialog = model.withDialog(() => draft.future);
    events.add(payment);
    await tester.pump(tick);
    expect(model.data!.items.single, same(row));
    draft.complete(null);
    await dialog;
    await tester.pump(tick);
    expect(repo.requests, hasLength(2));
    expect(repo.saves, 0);
    model.dispose();
  });

  testWidgets(
    'el guardado absorbe los avisos previos y conserva el registro seleccionado',
    (tester) async {
      final model = screen(AccountingArea.payments);
      await model.load();
      final row = model.data!.items.single;
      await model.withDialog(() async {
        events.add(payment);
        return AccountingChange(
          model.area,
          AccountingAction.delete,
          entry: row,
        );
      });
      await tester.pump(tick);
      expect(repo.saves, 1);
      expect(repo.requests, hasLength(2));
      model.dispose();
    },
  );

  testWidgets(
    'un aviso durante una consulta lenta provoca una sola lectura posterior',
    (tester) async {
      final model = screen(AccountingArea.gateways);
      repo.waiting = Completer<void>();
      final first = model.load();
      events.add(payment);
      events.add(payment);
      await tester.pump(tick);
      expect(repo.requests, hasLength(1));
      repo.waiting!.complete();
      await first;
      await tester.pump(tick);
      expect(repo.requests, hasLength(2));
      model.dispose();
    },
  );
}
