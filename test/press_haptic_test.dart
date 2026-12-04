import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/services/GameFeedbackService.dart';
import 'package:stelinda/services/PronunciationService.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/karty_question_parts.dart';

class _Pronunciation extends Fake implements PronunciationService {
  @override
  final ValueNotifier<bool> isMuted = ValueNotifier(false);
}

/// Basılabilir yüzey çöktüğü an ünite başlığının oturmasındaki hafif titreşim
/// gelir (4 Ara 2026, kullanıcı): bırakmayı beklemez, Titreşim ayarına uyar.
void main() {
  late List<String> haptics;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
  });

  Widget app(GameFeedbackService? feedback, {bool enabled = true}) {
    Widget button = Center(
      child: DepthPressableButton(
        key: const ValueKey('button'),
        text: 'DEVAM ET',
        width: 200,
        height: 60,
        radius: 16,
        shadowOffset: 8,
        backgroundColor: const Color(0xFF93D334),
        shadowColor: const Color(0xFF628C22),
        fontSize: 18,
        enabled: enabled,
        onPressed: () {},
      ),
    );
    if (feedback != null) {
      button = Provider<GameFeedbackService>.value(
        value: feedback,
        child: button,
      );
    }
    return MaterialApp(home: Scaffold(body: button));
  }

  testWidgets('çökme anında ünite başlığındaki titreşim gelir', (tester) async {
    final feedback = GameFeedbackService(_Pronunciation());
    await tester.pumpWidget(app(feedback));

    final gesture = await tester
        .startGesture(tester.getCenter(find.byKey(const ValueKey('button'))));
    await tester.pump(const Duration(milliseconds: 20));
    expect(haptics, ['HapticFeedbackType.lightImpact'],
        reason: 'parmak kalkmadan, çökerken');

    await gesture.up();
    await tester.pump();
    expect(haptics, hasLength(1), reason: 'bırakınca ikinci titreşim yok');

    // Ünite başlığının oturmasıyla aynı titreşim.
    feedback.docked();
    await tester.pump();
    expect(haptics.last, haptics.first);
  });

  testWidgets('Titreşim kapalıysa titremez', (tester) async {
    final feedback = GameFeedbackService(_Pronunciation());
    await feedback.setVibrationEnabled(false);
    await tester.pumpWidget(app(feedback));

    await tester.tap(find.byKey(const ValueKey('button')));
    await tester.pump();
    expect(haptics, isEmpty);
  });

  testWidgets('kapalı düğme çökmez, titremez', (tester) async {
    final feedback = GameFeedbackService(_Pronunciation());
    await tester.pumpWidget(app(feedback, enabled: false));

    await tester.tap(find.byKey(const ValueKey('button')),
        warnIfMissed: false);
    await tester.pump();
    expect(haptics, isEmpty);
  });

  Widget host(GameFeedbackService feedback, Widget child) => MaterialApp(
        home: Scaffold(
          body: Provider<GameFeedbackService>.value(
            value: feedback,
            child: Center(child: SizedBox(width: 400, child: child)),
          ),
        ),
      );

  testWidgets('der/die/das karosu basışta titremez: titreşimi cevap verir',
      (tester) async {
    final feedback = GameFeedbackService(_Pronunciation());
    await tester.pumpWidget(
        host(feedback, KartyArticleChoices(scale: .5, onPick: (_) {})));

    await tester.tap(find.text('die'));
    await tester.pump();
    expect(haptics, isEmpty);
  });

  testWidgets('harf dizmede ara harf titrer, kelimeyi bitiren son harf titremez',
      (tester) async {
    final feedback = GameFeedbackService(_Pronunciation());
    Widget tiles(Set<int> used) => host(
          feedback,
          KartyLetterTiles(
            scale: .5,
            width: 400,
            letters: const ['a', 'b', 'c'],
            used: used,
            onTap: (_) {},
          ),
        );

    await tester.pumpWidget(tiles({}));
    await tester.tap(find.byKey(const ValueKey('karty-letter-0')));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.lightImpact']);

    await tester.pumpWidget(tiles({0, 1}));
    await tester.tap(find.byKey(const ValueKey('karty-letter-2')));
    await tester.pump();
    expect(haptics, hasLength(1), reason: 'son harf');
  });

  testWidgets('sağlayıcı yoksa (önizlemeler) sessiz geçer', (tester) async {
    await tester.pumpWidget(app(null));

    await tester.tap(find.byKey(const ValueKey('button')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(haptics, isEmpty);
  });
}
