import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../features/auth/domain/login_logo.dart';

class BrandLoader extends StatefulWidget {
  const BrandLoader({super.key});

  @override
  State<BrandLoader> createState() => _BrandLoaderState();
}

class _BrandLoaderState extends State<BrandLoader> {
  late final _background = context.read<LoginLogo?>()?.background(
    loading: true,
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Cargando MABS by Gabs',
      child: FutureBuilder<Uri?>(
        future: _background,
        builder: (context, snapshot) {
          final url = snapshot.data;
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: ColoredBox(color: colors.surface)),
              if (url != null)
                Positioned.fill(
                  child: Image.network(
                    url.toString(),
                    fit: BoxFit.cover,
                    opacity: const AlwaysStoppedAnimation(0.28),
                    cacheWidth:
                        (MediaQuery.sizeOf(context).width *
                                MediaQuery.devicePixelRatioOf(context))
                            .clamp(320, 1400)
                            .round(),
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              // Keep the same canvas and aspect ratio as the Android splash.
              Center(
                child: SizedBox.square(
                  dimension: 150,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Image.asset(
                        'assets/brand/mabs.png',
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      const Align(
                        alignment: Alignment.bottomCenter,
                        child: RepaintBoundary(child: _LoadingDots()),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LoadingDots extends StatefulWidget {
  const _LoadingDots();

  @override
  State<_LoadingDots> createState() => _LoadingDotsState();
}

class _LoadingDotsState extends State<_LoadingDots>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0.5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (_, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          final phase = (_pulse.value - index * 0.15) % 1;
          final strength = Curves.easeInOut.transform(
            1 - (phase * 2 - 1).abs(),
          );
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.25 + 0.75 * strength),
              ),
              child: const SizedBox.square(dimension: 6),
            ),
          );
        }),
      ),
    );
  }
}
