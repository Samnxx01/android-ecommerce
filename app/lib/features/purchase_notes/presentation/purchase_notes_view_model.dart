import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/purchase_notes.dart';

typedef NoteSubmission = Future<PurchaseNote> Function(String key);

class PurchaseNotesViewModel extends ChangeNotifier {
  PurchaseNotesViewModel(this.repository, this.view, this.validate) {
    _subscription = repository.changes.listen((_) {
      _pending = true;
      _schedule();
    });
  }
  final PurchaseNotesRepository repository;
  final String view;
  final Future<bool> Function() validate;
  late final StreamSubscription<void> _subscription;
  Timer? _timer;
  bool _closed = false, _pending = false, _editing = false;
  bool busy = false, writable = false;
  int page = 1;
  NoteFilters filters = emptyFilters;
  NotePageData? data;
  PurchaseNote? selected;
  Map<String, num>? balance;
  String? error, notice;
  final _random = Random.secure();
  String _key() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  void _schedule() {
    _timer?.cancel();
    if (_closed || !_pending || busy || _editing) return;
    _timer = Timer(const Duration(milliseconds: 300), () {
      if (!_closed && !busy && !_editing && _pending) unawaited(refresh());
    });
  }

  Future<void> _run(
    Future<void> Function() task, {
    bool mutation = false,
  }) async {
    if (_closed || busy) return;
    busy = true;
    error = null;
    if (mutation) notice = null;
    notifyListeners();
    try {
      await task();
    } catch (e) {
      if (_closed) return;
      if (mutation || e == NoteFailure.denied || e == NoteFailure.expired) {
        writable = false;
      }
      if (e == NoteFailure.denied || e == NoteFailure.expired) {
        data = null;
        selected = null;
        balance = null;
      }
      error = switch (e) {
        NoteFailure.expired => 'No se pudo validar la sesión.',
        NoteFailure.denied => 'La cuenta no tiene permiso para esta operación.',
        NoteFailure.invalid => 'Revisa los datos y el documento asociado.',
        NoteFailure.conflict =>
          'La nota o su configuración cambió. Actualiza antes de continuar.',
        FormatException() => e.message,
        _ when mutation && notice == null => 'Resultado sin confirmar. Consulta la lista antes de repetir la operación.',
        _ => 'No se pudo actualizar la información.',
      };
      if (e == NoteFailure.expired) await validate();
    } finally {
      busy = false;
      if (!_closed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  Future<void> _read({String? id}) async {
    _timer?.cancel();
    _pending = false;
    writable = false;
    balance = null;
    if (id == null) {
      data = await repository.list(view, filters, page);
    } else {
      selected = await repository.detail(view, id);
    }
    if (!_closed) writable = await repository.canWrite(view);
  }

  Future<void> refresh() => _run(() => _read(id: selected?.id));
  Future<void> list({NoteFilters? query, int? next}) => _run(() async {
    page = query != null ? 1 : next ?? page;
    filters = query ?? filters;
    data = null;
    selected = null;
    notice = null;
    await _read();
  });
  Future<void> open(PurchaseNote row) => _run(() async {
    notice = null;
    await _read(id: row.id);
  });
  Future<void> summary() => _run(() async {
    final invoice = selected?.invoice ?? '';
    if (invoice.isNotEmpty) balance = await repository.summary(view, invoice);
  });

  // Do not replace the selected note or its order while a user reviews a change.
  Future<void> review(Future<NoteSubmission?> Function() dialog) async {
    if (_closed || busy || !writable || _editing) return;
    _editing = true;
    try {
      final request = await dialog();
      if (request == null || _closed) return;
      await _run(() async {
        final result = await request(_key());
        if (_closed) return;
        notice = result.inconsistent
            ? 'Nota registrada con inconsistencias.'
            : 'Operación registrada · ${result.label}';
        selected = result;
        data = null;
        balance = null;
        if (result.inconsistent && result.messages.isNotEmpty) {
          writable = false;
          return;
        }
        await _read(id: result.id);
      }, mutation: true);
    } finally {
      _editing = false;
      _schedule();
    }
  }

  Future<List<NoteConcept>?> choices() async {
    List<NoteConcept>? result;
    await _run(() async {
      result = await repository.concepts(view);
    });
    return result;
  }

  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    _subscription.cancel();
    super.dispose();
  }
}
