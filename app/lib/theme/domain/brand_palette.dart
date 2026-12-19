class BrandPalette {
  const BrandPalette({
    this.primary,
    this.accent,
    this.light,
    this.background,
    this.card,
    this.action,
    this.text,
  });

  final int? primary, accent, light, background, card, action, text;
}

abstract interface class PaletteRepository {
  Future<BrandPalette> load();
}
