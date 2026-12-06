import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';

/// Patikadaki deste düğümleri hızlı dokunuşta çökmüyordu, yalnız basılı
/// tutunca çöküyordu (6 Ara 2026, kullanıcı). Kaydırılabilir listede dokunuş
/// tanıyıcısı kaydırmayla yarıştığı için onTapDown ile onTapUp aynı karede
/// geliyordu. Basılı görünüm artık en az 120 ms sürer.
void main() {
  const key = ValueKey('button');
  late int presses;

  setUp(() => presses = 0);

  Widget app() => MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              const SizedBox(height: 200),
              Center(
                child: DepthPressableButton(
                  key: key,
                  text: 'Deste',
                  width: 200,
                  height: 60,
                  radius: 16,
                  shadowOffset: 8,
                  backgroundColor: const Color(0xFF163258),
                  shadowColor: const Color(0xFF0B2143),
                  fontSize: 18,
                  onPressed: () => presses++,
                ),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );

  /// Yüzün düğmenin tepesinden ne kadar aşağıda olduğu (çökünce artar).
  double sink(WidgetTester tester) =>
      tester.getTopLeft(find.text('Deste')).dy -
      tester.getTopLeft(find.byKey(key)).dy;

  testWidgets('listede hızlı dokunuşta da yüz çöker, sonra kalkar',
      (tester) async {
    await tester.pumpWidget(app());
    final rest = sink(tester);

    await tester.tap(find.text('Deste'));
    await tester.pump();
    expect(presses, 1);

    await tester.pump(const Duration(milliseconds: 80));
    expect(sink(tester), greaterThan(rest), reason: 'çökme görünür');

    // 120 ms dolunca kalkar, kalkış 80 ms sürer.
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 100));
    expect(sink(tester), rest);
    expect(presses, 1);
  });

  testWidgets('uzun basışta bırakınca beklemeden kalkar', (tester) async {
    await tester.pumpWidget(app());
    final rest = sink(tester);

    final gesture =
        await tester.startGesture(tester.getCenter(find.byKey(key)));
    // Listede onTapDown 100 ms sonra gelir, çökme 80 ms sürer.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(sink(tester), greaterThan(rest));

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(sink(tester), rest);
    expect(presses, 1);
  });

  testWidgets('kaydırma dokunuşu iptal ederse yüz kalkar, basılmaz',
      (tester) async {
    await tester.pumpWidget(app());
    final rest = sink(tester);

    final gesture =
        await tester.startGesture(tester.getCenter(find.byKey(key)));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 100));
    expect(sink(tester), greaterThan(rest));

    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(sink(tester), rest);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(presses, 0);
  });
}
