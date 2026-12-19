import 'package:dio/dio.dart';

import '../domain/home.dart';
import '../domain/store.dart';

class HomeRepositoryImpl implements HomeRepository {
  const HomeRepositoryImpl(this.client, this.catalog);
  final Dio client;
  final StoreRepository catalog;

  static const home = '/public/render/home';
  static String text(dynamic v) => v is String
      ? v
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll('&nbsp;', ' ')
            .replaceAll('&amp;', '&')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim()
      : '';

  Uri? image(dynamic value) {
    if (value is List) return value.map(image).whereType<Uri>().firstOrNull;
    if (value is Map) {
      final url = value['url'] ?? value['src'] ?? value['imagenUrl'];
      if (url != null) return image(url);
      final id = text(value['iud']);
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) return null;
      return image('/api/configuration/contenido/destacado/media/$id');
    }
    final path = text(value);
    if (path.isEmpty) return null;
    final parsed = Uri.tryParse(path);
    if (parsed == null) return null;
    final uri = Uri.parse(client.options.baseUrl).resolveUri(parsed);
    return uri.scheme == 'https' && uri.userInfo.isEmpty ? uri : null;
  }

  Future<List<Map>> _list(
    String endpoint,
    String key, {
    Map<String, String>? query,
  }) async {
    try {
      final body = (await client.get<dynamic>(
        endpoint,
        queryParameters: query,
      )).data;
      if (body is Map && body[key] is List) {
        return (body[key] as List).whereType<Map>().toList();
      }
    } on DioException {
      // A missing campaign must not block the catalog.
    }
    return [];
  }

  Future<List<Map>> _campaigns() async {
    const url = '/api/configuration/contenido/destacado/lista';
    final scoped = await _list(
      url,
      'publicidades',
      query: {'path': home, 'seccionPath': home},
    );
    if (scoped.any((r) => r['presentacion'] == 'CARRUSEL')) return scoped;
    final extra = await _list(
      url,
      'publicidades',
      query: {'path': home, 'presentacion': 'CARRUSEL'},
    );
    return [...scoped, ...extra];
  }

  @override
  Future<HomeContent> load() async {
    final (ads, rows, products) = await (
      _campaigns(),
      _list('/api/productos/categorias', 'data'),
      catalog.products(),
    ).wait;
    final categories = <HomeCategory>[];
    for (final row in rows) {
      if (row['estado'] == false || row['nivel'].toString() != '1') continue;
      final id = text(row['iud'] ?? row['_id']);
      final name = text(row['nombre']);
      if (id.isEmpty || name.isEmpty) continue;
      final photo =
          image(row['media']) ??
          products
              .where((p) => p.categoryId == id)
              .map((p) => p.image)
              .whereType<Uri>()
              .firstOrNull;
      categories.add(HomeCategory(id, name, photo));
    }
    final banners = <HomeBanner>[], promos = <HomeBanner>[];
    String heading = '', message = '';
    void addBanner(Map data, dynamic source, List<HomeBanner> output) {
      final media = image(source);
      if (media == null) return;
      final path = text(data['buttonLink']);
      final link = path.isEmpty ? null : Uri.tryParse(path);
      final target = link == null
          ? null
          : Uri.https('mabsbygabs.com', '/').resolveUri(link);
      output.add(
        HomeBanner(
          media,
          text(data['buttonText']),
          target != null &&
                  target.scheme == 'https' &&
                  target.host == 'mabsbygabs.com' &&
                  target.port == 443 &&
                  target.userInfo.isEmpty
              ? target
              : null,
        ),
      );
    }

    for (final ad in ads) {
      if (ad['estado'] == false) continue;
      switch (ad['presentacion']) {
        case 'SECCION':
          heading = text(ad['tittle']);
          message = text(ad['body']);
        case 'CARRUSEL':
          final slides = ad['diapositivas'];
          if (slides is List && slides.isNotEmpty) {
            int order(Map row) => int.tryParse('${row['orden']}') ?? 0;
            final sorted = slides.whereType<Map>().toList()
              ..sort((a, b) => order(a).compareTo(order(b)));
            for (final slide in sorted) {
              addBanner(slide, slide['img'], banners);
            }
          } else {
            addBanner(ad, ad['imagenes'], banners);
          }
        case 'WIDGET-PLASMADO':
          addBanner(ad, ad['imagenes'], promos);
      }
    }
    return HomeContent(
      products: products,
      categories: categories,
      banners: banners,
      promotions: promos,
      heading: heading,
      message: message,
    );
  }
}
