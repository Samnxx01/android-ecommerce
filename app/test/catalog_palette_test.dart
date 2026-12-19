import 'package:app/features/store/data/store_repository_impl.dart';
import 'package:app/features/store/domain/store.dart';
import 'package:app/features/store/presentation/store_page.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/theme/data/remote_palette.dart';
import 'package:app/theme/presentation/palette_view_model.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'public colors update the actual catalog card and survive failed refresh',
    (tester) async {
      final client = Dio(BaseOptions(baseUrl: 'https://example.org'));
      addTearDown(() => client.close(force: true));
      String? card = '#113355';
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.path == '/api/colores-app/publica') {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'ok': card != null,
                    'colores': {
                      'COLOR_CHAMPAGNE': card,
                      'COLOR_BG': '#fdfdfd',
                      'COLOR_LIGHT': 'invalid',
                    },
                  },
                ),
              );
              return;
            }
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'data': [
                    for (int i = 1; i <= 13; i++)
                      {
                        'nombre': 'Labial $i',
                        'precioFinal': 1000,
                        'moneda': 'COP',
                      },
                  ],
                },
              ),
            );
          },
        ),
      );
      final model = PaletteViewModel(RemotePalette(client));
      addTearDown(model.dispose);
      Future<void> refreshPalette() async {
        final request = model.refresh();
        await tester.pump(const Duration(milliseconds: 10));
        await request;
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<StoreRepository>.value(value: StoreRepositoryImpl(client)),
            ChangeNotifierProvider.value(value: model),
          ],
          child: Consumer<PaletteViewModel>(
            builder: (_, vm, _) => MaterialApp(
              theme: AppTheme.fromPalette(vm.palette),
              home: Scaffold(
                body: StorePage(
                  path: '/public/render/productos',
                  links: const [],
                  select: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await refreshPalette();
      Color? cardColor() => tester
          .widget<Material>(
            find
                .ancestor(
                  of: find.text('Labial 1'),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color;
      expect(cardColor(), const Color(0xff113355));
      expect(find.text('13 productos encontrados'), findsOneWidget);
      card = '#e4ffa0';
      await refreshPalette();
      expect(cardColor(), const Color(0xffe4ffa0));
      card = null;
      await refreshPalette();
      expect(cardColor(), const Color(0xffe4ffa0));
      final next = find.byTooltip('Siguiente');
      await tester.scrollUntilVisible(
        next,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Labial 13'), findsOneWidget);
      expect(find.text('Labial 1'), findsNothing);
    },
  );
}
