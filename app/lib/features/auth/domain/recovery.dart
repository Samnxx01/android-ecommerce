abstract interface class RecoveryRepository {
  Future<String?> siteKey();
  Future<void> request(String email, String? challenge);
  Future<void> reset(String token, String password);
}

class RecoveryLink {
  static String token(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        !{'mabsbygabs.com', 'www.mabsbygabs.com'}.contains(uri.host)) {
      throw const FormatException(
        'Pega el enlace completo recibido por correo.',
      );
    }
    final value =
        uri.queryParameters['token'] ??
        uri.queryParameters['fantasma'] ??
        (uri.pathSegments.length > 1 ? uri.pathSegments.last : '');
    if (value.isEmpty || RegExp(r'[\s\x00-\x1f]').hasMatch(value)) {
      throw const FormatException('Enlace incompleto.');
    }
    return value;
  }
}
