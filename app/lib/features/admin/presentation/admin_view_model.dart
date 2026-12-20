import 'package:flutter/foundation.dart';

import '../domain/admin.dart';

class AdminViewModel extends ChangeNotifier {
  AdminViewModel(this.repository, this.module, this.expire);
  final AdminRepository repository;
  final AdminModule module;
  final VoidCallback expire;
  AdminFailure? failure;
  List<AdminEntry>? _items;
  String _query = '';
  int _version = 0;

  List<AdminEntry>? get visible =>
      _items?.where((entry) => entry.matches(_query)).toList();

  void search(String value) {
    _query = value.toLowerCase().trim();
    notifyListeners();
  }

  Future<void> load() async {
    final version = ++_version;
    failure = null;
    _items = null;
    _query = '';
    notifyListeners();
    try {
      final items = switch (module) {
        AdminModule.profile => [await repository.profile()],
        AdminModule.products => await repository.products(),
        AdminModule.dashboard => await repository.users(),
        _ => throw StateError('El módulo utiliza los accesos de la sesión.'),
      };
      if (version != _version) return;
      _items = items;
    } catch (error) {
      if (version != _version) return;
      failure = error is AdminFailure ? error : AdminFailure.unavailable;
      if (failure == AdminFailure.expired) {
        expire();
        if (version != _version) return;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _version++;
    super.dispose();
  }
}
