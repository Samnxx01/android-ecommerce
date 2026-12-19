import 'package:dio/dio.dart';

import '../domain/brand_palette.dart';

class RemotePalette implements PaletteRepository {
  const RemotePalette(this.client);
  final Dio client;

  @override
  Future<BrandPalette> load() async {
    final response = await client.get<dynamic>('/api/colores-app/publica');
    final body = response.data;
    if (body is! Map || body['ok'] == false || body['colores'] is! Map) {
      throw const FormatException('Paleta no disponible');
    }
    final values = body['colores'] as Map;
    int? color(String key) {
      final value = values[key];
      if (value is! String) return null;
      final hex = value.trim().replaceFirst(RegExp(r'^#'), '');
      if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
      return 0xFF000000 | int.parse(hex, radix: 16);
    }

    return BrandPalette(
      primary: color('COLOR_PRIMARY'),
      accent: color('COLOR_ACCENT'),
      light: color('COLOR_LIGHT'),
      background: color('COLOR_BG'),
      card: color('COLOR_CHAMPAGNE'),
      action: color('COLOR_SUNSET'),
      text: color('COLOR_TEXT'),
    );
  }
}
