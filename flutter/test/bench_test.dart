import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cryptopulse_flutter/main.dart';

void main() {
  testWidgets('la prueba corre y muestra resultados', (tester) async {
    await tester.pumpWidget(const CryptoPulseApp());
    await tester.tap(find.text('Iniciar'));
    for (var i = 0; i < 40 * 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('FPS promedio'), findsOneWidget);
    expect(find.textContaining('Eventos/s'), findsOneWidget);
  });
}
