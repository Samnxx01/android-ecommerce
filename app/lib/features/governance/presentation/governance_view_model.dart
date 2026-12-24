import 'package:flutter/foundation.dart';

import '../domain/governance.dart';

class GovernanceViewModel extends ChangeNotifier {
  GovernanceViewModel(this.repository, this.section, this.path, this.validate);
  final GovernanceRepository repository;
  final Section section;
  final String path;
  final Future<bool> Function() validate;
  List<Choice> tenants = const [];
  String tenant = '', query = '';
  Panel? panel;
  bool busy = false;
  String? error;
  int _revision = 0;

  Selection get scope => Selection(section, path, tenant: tenant);

  List<RecordItem> get filtered => [
    for (final item in panel?.rows ?? const <RecordItem>[])
      if (query.isEmpty ||
          [
            item.title,
            ...item.fields.values,
          ].any((s) => s.toLowerCase().contains(query)))
        item,
  ];

  void search(String value) {
    query = value.trim().toLowerCase();
    notifyListeners();
  }

  Future<void> _failure(Object failure, int version) async {
    if (version != _revision) return;
    var denied = failure == GovernanceFailure.denied;
    if (failure == GovernanceFailure.unauthorized) {
      denied = await validate();
      if (version != _revision) return;
    }
    error = denied
        ? 'Tu cuenta no tiene permiso para esta operación.'
        : switch (failure) {
            GovernanceFailure.conflict =>
              'Los datos cambiaron. Actualiza el módulo antes de continuar.',
            GovernanceFailure.invalid =>
              'El servidor no pudo validar los datos de este módulo.',
            _ => 'No se pudo completar la operación. Comprueba la conexión e inténtalo de nuevo.',
          };
  }

  Future<void> load({String? selected}) async {
    final version = ++_revision;
    busy = true;
    error = null;
    panel = null;
    query = '';
    notifyListeners();
    try {
      if (section == Section.updateTg) {
        tenant = selected ?? '';
      }
      if (section.scoped) {
        if (selected == null) {
          final list = await repository.tenants(scope);
          if (version != _revision) return;
          tenants = list;
        }
        final key = selected ?? tenant;
        tenant = tenants.any((c) => c.id == key)
            ? key
            : tenants.length == 1
            ? tenants.first.id
            : '';
        if (tenant.isEmpty) return;
      }
      final data = await repository.read(scope);
      if (version != _revision) return;
      if (section == Section.updateTg) {
        tenant = data.rows.firstOrNull?.id ?? '';
      }
      panel = data;
    } catch (e) {
      await _failure(e, version);
    } finally {
      if (version == _revision) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<bool> save(Edit edit) async {
    final data = panel;
    if (busy || data == null) return false;
    final version = ++_revision;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await ApplyChange(repository)(scope, data, edit);
      if (version != _revision) return false;
      await load(selected: section == Section.updateTg ? tenant : null);
      return true;
    } catch (e) {
      await _failure(e, version);
      if (version == _revision) {
        busy = false;
        notifyListeners();
      }
      return false;
    }
  }

  @override
  void dispose() {
    _revision++;
    super.dispose();
  }
}
