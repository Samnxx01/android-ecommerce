import 'package:dio/dio.dart';

import '../domain/store.dart';

class StoreRepositoryImpl implements StoreRepository {
  const StoreRepositoryImpl(this.client);
  final Dio client;

  Future<dynamic> _read(String endpoint, String key) async {
    final response = await client.get<dynamic>(endpoint);
    final body = response.data;
    if (body is! Map || body['ok'] == false) throw const FormatException();
    return body[key];
  }

  static String _text(dynamic value) => value is String
      ? value
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll('&nbsp;', ' ')
            .replaceAll('&amp;', '&')
            .trim()
      : '';

  @override
  Future<Company> businessModel() async {
    final content = await _read('/api/modelo-negocio/publica', 'contenido');
    if (content is! Map) throw const FormatException();
    Map block(String key) =>
        content[key] is Map ? content[key] as Map : const {};
    final hero = block('hero'),
        summary = block('resumen'),
        flow = block('flujo'),
        cta = block('cta');
    String join(List values, [String separator = '\n\n']) => values
        .map(_text)
        .where((s) => s.isNotEmpty)
        .join(separator)
        .replaceAll('**', '');
    final sections = <String, String>{};
    void add(dynamic title, List lines) {
      final label = _text(title);
      final body = join(lines);
      if (body.isNotEmpty) sections[label] = body;
    }

    add(hero['badge'], [hero['subtitulo']]);
    final paragraphs = summary['parrafos'];
    add(summary['titulo'], [
      if (paragraphs is List)
        for (final p in paragraphs.whereType<Map>()) p['texto'],
    ]);
    final steps = flow['pasos'];
    add(flow['titulo'], [
      flow['subtitulo'],
      if (steps is List)
        for (final step in steps.whereType<Map>())
          join([step['titulo'], step['descripcion']], '\n'),
    ]);
    add(cta['titulo'], [cta['subtitulo'], cta['nota']]);
    final title = join([hero['tituloLinea1'], hero['tituloLinea2']], ' ');
    return Company(
      title.isEmpty ? 'Modelo de negocio' : title,
      sections,
      const {},
    );
  }

  @override
  Future<Company> company() async {
    final row = await _read(
      '/api/configuracion/listar/coporativo/perfil/publico',
      'perfil',
    );
    if (row is! Map || row['publicar'] == false || row['estado'] == false) {
      throw const FormatException();
    }
    Map<String, String> fields(Map<String, String> keys) => {
      for (final entry in keys.entries)
        if (_text(row[entry.value]).isNotEmpty)
          entry.key: _text(row[entry.value]),
    };
    final title = _text(row['titulo']);
    final location = row['direccion_empresa_relacion'];
    final city = location is Map ? location['ciudad'] : null;
    final region = location is Map ? location['departamento_estado'] : null;
    final address = [
      _text(row['direccion_empresa']),
      _text(city is Map ? city['nombre_ciudad'] : city),
      _text(
        region is Map
            ? region['nombre_Dapartamento'] ?? region['nombre_Departamento']
            : region,
      ),
    ].where((part) => part.isNotEmpty).join(', ');
    return Company(
      title.isEmpty ? _text(row['razon_social']) : title,
      fields({
        'Nuestra historia': 'descripcion',
        'Misión': 'descripcion_mision_empresa',
        'Visión': 'descripcion_vision_empresa',
      }),
      fields({'Empresa': 'razon_social', 'Teléfono': 'movil_corporativo'}),
      address: address,
    );
  }

  @override
  Future<List<Product>> products() async {
    final rows = await _read('/api/productos/catalogo', 'data');
    if (rows is! List) throw const FormatException();
    return [
      for (final row in rows.whereType<Map>())
        if (_text(row['nombre']).isNotEmpty &&
            row['estadoProducto'] != false &&
            row['estadoCatalogo'] != false &&
            (row['estadoCatalogo'] is! String ||
                row['estadoCatalogo'] == 'ACTIVO'))
          _product(row),
    ];
  }

  Product _product(Map row) {
    final price = row['precioFinal'] ?? row['precio'];
    final currency = row['moneda'];
    final code = _text(currency is Map ? currency['codigo'] : currency);
    final images = row['imagenes'];
    Uri? image;
    for (final raw in [row['imagenCard'], if (images is List) ...images]) {
      final url = _text(
        raw is Map ? raw['url'] ?? raw['imageUrl'] ?? raw['src'] : raw,
      );
      if (url.isEmpty || url.startsWith('data:')) continue;
      final parsed = Uri.tryParse(url);
      if (parsed == null) continue;
      final resolved = Uri.parse(client.options.baseUrl).resolveUri(parsed);
      if (resolved.scheme == 'https' && resolved.userInfo.isEmpty) {
        image = resolved;
        break;
      }
    }
    final category = row['categoria'];
    final sub = row['subcategoria'];
    final relation = row['productoVentaRelacion'];
    final shades = <({String name, String value})>[];
    if (relation is Map && relation['coloresPermitidos'] is List) {
      final colors = relation['coloresPermitidos'] as List;
      final limit = int.tryParse('${relation['cantidadColoresRender']}') ?? 0;
      for (final color
          in colors.take(limit > 0 ? limit : colors.length).whereType<Map>()) {
        final value = _text(color['valor']);
        if (value.isEmpty || shades.any((s) => s.value == value)) continue;
        final name = _text(color['nombre']);
        shades.add((name: name.isEmpty ? value : name, value: value));
      }
    }
    return Product(
      _text(row['nombre']),
      _text(row['descripcion'] ?? row['descripcionCorta']),
      price is num && price == price.truncate() && code == 'COP'
          ? '\$ ${price.toInt().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}'
          : price is num || price is String
          ? '$price $code'.trim()
          : '',
      image,
      id: _text(row['iud'] ?? row['_id']),
      amount: price is num ? price : num.tryParse(_text(price)),
      categoryName: _text(category is Map ? category['nombre'] : category),
      categoryId: category is Map
          ? _text(category['iud'] ?? category['_id'])
          : _text(category),
      category: _text(
        sub is Map
            ? sub['nombre']
            : category is Map
            ? category['nombre']
            : category,
      ),
      featured:
          row['destacado'] == true ||
          (relation is Map && relation['destacado'] == true),
      shades: shades,
    );
  }
}
