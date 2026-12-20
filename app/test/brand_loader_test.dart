import 'package:app/widgets/brand_loader.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('logo remains centered and still when motion is disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 560,
              child: MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: BrandLoader(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final logo = find.byType(Image);
    expect(tester.getCenter(logo), tester.getCenter(find.byType(BrandLoader)));
    expect(tester.widget<Image>(logo).fit, BoxFit.contain);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
