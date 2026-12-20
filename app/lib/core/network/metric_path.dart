/// Emit only known API path segments. Never log query parameters or record IDs.
const _segments = {
  'api',
  'carrito',
  'items',
  'checkout',
  'pago',
  'estado',
  'wompi',
  'catalogos',
  'facturacion',
  'config',
  'parametrizacion',
  'widget',
  'branding',
  'publico',
  'publica',
  'productos',
  'catalogo',
  'categorias',
  'colores-app',
  'listar',
  'logos',
  'coporativo',
  'coporativa',
  'configuration',
  'contenido',
  'destacado',
  'lista',
  'media',
  'seguridad',
  'rutas',
  'listarRutas',
  'admin',
  'arbol',
  'public',
  'front',
  'imgFondo',
  'ver',
  'registro',
  'logout',
  'sesion',
  'actual',
  'listarRegistro',
  'captcha',
  'configuracion-publica',
  'login',
  'cliente',
  'modelo-negocio',
  'configuracion',
  'perfil',
  'tenant',
  'tipo',
  'dios',
  'sa',
  'scope',
  'jerarquia',
  'roles',
  'reglas',
  'global',
  'globales',
  'contexto',
  'permisos',
  'creacion',
  'herencia-global',
  'marco-permisos-afiliado',
  'usu',
  'selects',
  'mis-acciones',
  'catalogo-tenant',
  'gobernanza',
  'botones',
  'corporativo',
  'membresia',
  'crear',
  'usuarios',
  'actualizar',
  'modificar',
  'tenants',
  'activo',
  'desactivadas',
  'listarPerfil',
  'guardar',
  'eliminar',
  'activar',
  'desactivar',
};

String metricPath(Uri uri) {
  final parts = uri.pathSegments;
  if (parts.isEmpty || parts.first != 'api') return '/other';
  if (parts.length >= 2 && parts[1] == 'carrito') {
    return switch (parts.skip(2).toList()) {
      [] => '/api/carrito',
      ['items'] => '/api/carrito/items',
      ['catalogos', 'facturacion'] => '/api/carrito/catalogos/facturacion',
      [_, 'items'] => '/api/carrito/:cartId/items',
      [_, 'items', _] => '/api/carrito/:cartId/items/:itemId',
      [_, 'checkout'] => '/api/carrito/:cartId/checkout',
      [_, 'pago', 'wompi'] => '/api/carrito/:cartId/pago/wompi',
      [_, 'pago', 'estado'] => '/api/carrito/:cartId/pago/estado',
      _ => '/api/carrito/other',
    };
  }
  return '/${parts.map((s) => _segments.contains(s) ? s : ':id').join('/')}';
}

/// Keep server text local. Only these stable categories reach telemetry.
String blockedReason(dynamic body) {
  if (body is! Map) return 'nonJson';
  final code = body['code'];
  final message = body['msg'] ?? body['message'];
  if (code == 'ENDPOINT_NO_REGISTRADO') return 'endpointNotRegistered';
  if (message is String) {
    final lower = message.toLowerCase();
    if (lower.contains('pertenece a otro usuario')) return 'cartOwner';
    if (lower.contains('no está registrada')) return 'routeNotRegistered';
    if (lower.contains('dominio')) return 'tenantDomain';
    if (lower.contains('csrf')) return 'csrf';
    if (lower.contains('permiso') || lower.contains('rol del usuario')) {
      return 'permissions';
    }
  }
  return 'forbidden';
}
