import 'package:app/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Login validates input before calling the API', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Ingresar'));
    await tester.pump();
    expect(find.text('Ingresa un correo válido.'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'cliente@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'password');
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
  });
}
