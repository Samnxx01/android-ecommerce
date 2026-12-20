import 'dart:typed_data';

abstract interface class LoginLogo {
  Future<Uint8List?> load();
  Future<Uri?> background({bool loading = false});
}
