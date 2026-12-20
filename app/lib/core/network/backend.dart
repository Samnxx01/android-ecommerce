/// API routes and the socket use the same HTTPS origin, including its port.
String? backendOrigin(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.port < 1 ||
      uri.port > 65535) {
    return null;
  }
  return uri.origin;
}

/// Resolve relative media and API links against the same server as Dio.
/// External HTTPS images (for example, a CDN) keep their own origin.
Uri? backendMedia(String baseUrl, String source) {
  final path = source.trim();
  if (path.isEmpty) return null;
  final parsed = Uri.tryParse(path);
  if (parsed == null) return null;
  final api = Uri.parse(baseUrl);
  final url = api.resolveUri(parsed);
  if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
    return null;
  }
  // Older branding and catalog records may still point at a previous server.
  final apiImage =
      url.path.startsWith('/api/front/imgFondo/ver/') ||
      url.path.startsWith('/api/configuration/contenido/destacado/media/');
  if (apiImage && api.scheme == 'https' && api.host.isNotEmpty) {
    return url.replace(host: api.host, port: api.port);
  }
  return url;
}
