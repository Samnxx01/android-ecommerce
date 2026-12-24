import 'dart:async';

import 'package:app/features/admin/domain/invoicing.dart';
import 'package:app/features/admin/presentation/invoicing_view_model.dart';
import 'package:app/features/governance/domain/governance.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements InvoicingRepository {
  final row = const SalesRecord(
    id: 'doc-1',
    number: '001',
    customer: 'Cliente de prueba',
    status: 'DRAFT',
  );
  bool permitted = true;
  int issued = 0;
  int transmitted = 0;
  String search = '';
  int page = 0;
  Object? failure;
  Completer<String>? pending;

  @override
  Future<SalesPageData> list(
    SalesResource resource,
    String view,
    String search,
    int page,
  ) async {
    this.search = search;
    this.page = page;
    if (failure case final reason?) throw reason;
    return SalesPageData([row], permitted, environment: 'HABILITACION');
  }

  @override
  Future<String> issue(String view, String orderId) async {
    issued++;
    if (pending != null) return pending!.future;
    return 'Generada';
  }

  @override
  Future<String> transmit(String view, String invoiceId) async {
    transmitted++;
    return 'Solicitada';
  }
}

void main() {
  late _Repository repo;
  int validations = 0;
  InvoicingViewModel create(SalesResource resource) {
    final vm = InvoicingViewModel(repo, resource, '/admin/test', () async {
      validations++;
      return true;
    });
    addTearDown(vm.dispose);
    return vm;
  }

  setUp(() {
    repo = _Repository();
    validations = 0;
  });

  test('buscar vuelve a la primera página y conserva el filtro', () async {
    final vm = create(SalesResource.orders);
    await vm.load(next: 3);
    await vm.load(search: '  abc ');
    expect(repo.page, 1);
    await vm.load(next: 2);
    expect(repo.search, 'abc');
    expect(repo.page, 2);
  });

  test(
    'no repite una emisión en curso ni después de perder la respuesta',
    () async {
      final vm = create(SalesResource.orders);
      await vm.load();
      repo.pending = Completer<String>();
      final result = vm.submit(repo.row);
      await vm.submit(repo.row);
      expect(repo.issued, 1);
      repo.pending!.completeError(TimeoutException('offline'));
      await result;
      expect(vm.busy, isFalse);
      expect(vm.error, contains('sin confirmar'));
      await vm.submit(repo.row);
      expect(repo.issued, 1);
      expect(repo.transmitted, 0);
    },
  );

  test('transmite solo la factura autorizada sin volver a emitir', () async {
    final vm = create(SalesResource.invoices);
    repo.permitted = false;
    await vm.load();
    await vm.submit(repo.row);
    expect(repo.transmitted, 0);
    repo.permitted = true;
    await vm.load();
    await vm.submit(repo.row);
    expect(repo.transmitted, 1);
    expect(repo.issued, 0);
    expect(vm.notice, 'Solicitada');
    expect(vm.allowed(repo.row), isFalse);
  });

  test('solo revalida la sesión cuando el servidor responde 401', () async {
    final vm = create(SalesResource.orders);
    repo.failure = GovernanceFailure.denied;
    await vm.load();
    expect(validations, 0);
    repo.failure = GovernanceFailure.unauthorized;
    await vm.load();
    expect(validations, 1);
    expect(vm.data, isNull);
    expect(vm.busy, isFalse);
  });
}
