import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/accounting.dart';

class AccountingViewModel extends ChangeNotifier {
  AccountingViewModel(this.repository, this.area, this.view, this.validate) {
    _subscription = repository.changes(area).listen((_) {
      _pending = true;
      _scheduleRefresh();
    });
  }

  late final StreamSubscription<void> _subscription;
  Timer? _timer;
  bool _pending = false, _dialogOpen = false;

  void _scheduleRefresh() {
    _timer?.cancel();
    if (_closed || !_pending || busy || _dialogOpen) return;
    _timer = Timer(const Duration(milliseconds: 250), () {
      if (!_closed && !_dialogOpen && !busy && _pending) {
        unawaited(_run(_read, background: true));
      }
    });
  }

  // Keep the selected row and draft intact until the dialog has returned.
  Future<void> withDialog(Future<AccountingChange?> Function() open) async {
    if (_closed || _dialogOpen || busy) return;
    _dialogOpen = true;
    try {
      final change = await open();
      if (!_closed && change != null) await save(change);
    } finally {
      _dialogOpen = false;
      _scheduleRefresh();
    }
  }

  final AccountingRepository repository;
  final AccountingArea area;
  final String view;
  final Future<bool> Function() validate;
  AccountingList? data;
  bool busy = false, _closed = false;
  int page = 1;
  String query = '';
  DateTime period = DateTime.now();
  String? error, notice;
  bool get isVoucher => area == AccountingArea.vouchers;
  bool get hasNext => isVoucher && page * 20 < (data?.total ?? 0);
  bool allows(AccountingAction action, [AccountingEntry? item]) =>
      !busy && !_closed && data?.allows(area, action, item) == true;

  Future<void> _run(
    Future<void> Function() work, {
    bool writing = false,
    bool background = false,
  }) async {
    if (busy || _closed) return;
    busy = true;
    error = null;
    if (!background) notice = null;
    notifyListeners();
    try {
      await work();
    } catch (e) {
      if (_closed) return;
      if (writing ||
          e == AccountingFailure.denied ||
          e == AccountingFailure.expired) {
        data = null;
      }
      error = switch (e) {
        AccountingFailure.expired => 'No se pudo validar tu sesión.',
        AccountingFailure.denied =>
          'Tu cuenta no tiene permiso para esta operación.',
        AccountingFailure.conflict =>
          'El registro cambió o ya existe. Actualiza la lista.',
        AccountingFailure.invalid =>
          'Revisa los datos y la configuración del módulo.',
        FormatException() => e.message,
        _ when writing && notice == null => 'Resultado sin confirmar. Consulta la lista antes de repetir el cambio.',
        _ => 'No se pudo cargar la información.',
      };
      if (e == AccountingFailure.expired) await validate();
    } finally {
      busy = false;
      if (!_closed) {
        notifyListeners();
        _scheduleRefresh();
      }
    }
  }

  Future<void> _read() async {
    _timer?.cancel();
    _pending = false;
    data = await repository.list(
      view,
      area,
      page: page,
      search: query,
      period: period,
    );
  }

  Future<void> load({String? search, int? next, DateTime? month}) =>
      _run(() async {
        data = null;
        if (search != null || month != null) page = 1;
        if (search != null) query = search.trim();
        if (month != null) period = month;
        if (next != null && next > 0) page = next;
        await _read();
      });

  Future<AccountingOptions?> form(AccountingEntry? row) async {
    if (!allows(
      row == null ? AccountingAction.create : AccountingAction.edit,
      row,
    )) {
      return null;
    }
    AccountingOptions? result;
    await _run(() async {
      result = await repository.options(view, area);
    });
    return result;
  }

  Future<void> save(AccountingChange change) async {
    if (change.area != area || !allows(change.action, change.entry)) return;
    await _run(() async {
      await SaveAccounting(repository)(view, data!, change);
      if (_closed) return;
      notice = change.action == AccountingAction.delete
          ? 'Registro eliminado.'
          : 'Cambios guardados.';
      if (change.action == AccountingAction.create) {
        page = 1;
        if (isVoucher) period = DateTime.parse(change.value('date'));
      }
      await _read();
    }, writing: true);
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _subscription.cancel();
    super.dispose();
  }
}
