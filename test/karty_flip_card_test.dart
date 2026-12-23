import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/services/GameFeedbackService.dart';
import 'package:stelinda/models/Karty.dart';
import 'package:stelinda/ui/widgets/SwipableCard.dart';
import 'package:stelinda/ui/widgets/karty_flip_card.dart';
import 'package:stelinda/ui/widgets/karty_play_surface.dart';

import 'helpers/silent_game_feedback.dart';

// Tanışma kartı dokununca döner, arkasında kelimenin ana dildeki karşılığı
// yazar (23 Ara 2026). İpucu (kartın bir kez kenarından kalkması) ilk yeni
// kelimelerde, kullanıcı kartı bir kez çevirene kadar.

const _image = 'assets/icons/mascot_hello.png';

Karty _card(int id) => Karty(
      kartyId: id,
      kartyUrl: _image,
      correctText: 'Koffer',
      article: 'der',
    );

/// Basış titreşimini sayar (`pressHaptic` → `GameFeedbackService.pressed`).
class _Feedback extends SilentGameFeedback {
  int presses = 0;

  @override
  void pressed() => presses += 1;
}

class _Host extends StatelessWidget {
  const _Host({
    required this.karty,
    this.meaning,
    this.reduceMotion = false,
    this.feedback,
  });

  final Karty karty;
  final String? meaning;
  final bool reduceMotion;
  final GameFeedbackService? feedback;

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      home: Builder(builder: (context) {
        final media = MediaQuery.of(context);
        final s = media.size.width / 750;
        return MediaQuery(
          data: media.copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SwipableCard(
                karty: karty,
                meaning: meaning,
                layout: KartyCardLayout(
                  size: Size(601.5 * s, 802 * s),
                  titleToCardGap: 120 * s,
                  layerOffset: 30 * s,
                  borderWidth: 23.25 * s,
                ),
                showRestartState: false,
                isAdvancingDeck: false,
                boostEnabled: false,
                boostCharge: 0,
                boostChargeGoal: 5,
                isBoostReady: false,
                isBoostActive: false,
                isBoostActivating: false,
                boostProgress: ValueNotifier(0),
                onRestart: () {},
                onBoostTap: () {},
                isTrueAnswerBlurActive: ValueNotifier(false),
                isFalseAnswerBlurActive: ValueNotifier(false),
              ),
            ),
          ),
        );
      }),
    );
    final service = feedback;
    return service == null
        ? app
        : Provider<GameFeedbackService>.value(value: service, child: app);
  }
}

double _angle(WidgetTester tester) =>
    tester.widget<KartyFlipSlab>(find.byType(KartyFlipSlab)).angle;

double _sink(WidgetTester tester) =>
    tester.widget<KartyFlipSlab>(find.byType(KartyFlipSlab)).sink;

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(402 * 3, 874 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('dokununca çöker, döner; arkasında karşılık yazar',
      (tester) async {
    await _phone(tester);
    await tester.pumpWidget(_Host(karty: _card(7), meaning: 'valiz'));
    await tester.pump();

    // Ön yüz: karşılık çizilmiyor (arka yüz ekranda tutulur, çizilmez).
    expect(find.text('valiz'), findsNothing);
    expect(_angle(tester), 0);

    final card = find.byType(KartyFlipSlab);
    final gesture = await tester.startGesture(tester.getCenter(card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    // Basılı: yüz kalınlığına çöktü, henüz dönmedi.
    expect(_sink(tester), closeTo(1, .01));
    expect(_angle(tester), 0);

    await gesture.up();
    // Dönüşün ortası (yan dönük) yarım saniye içinde gelir; kalınlık
    // kalkıyor.
    var elapsed = 0;
    while (_angle(tester) < math.pi / 2 && elapsed < 500) {
      await tester.pump(const Duration(milliseconds: 16));
      elapsed += 16;
    }
    expect(elapsed, inInclusiveRange(220, 320));
    expect(_angle(tester), lessThan(2.2));
    expect(_sink(tester), lessThan(.5));

    await tester.pumpAndSettle();
    expect(_angle(tester), closeTo(3.1416, .001));
    expect(_sink(tester), 0);
    expect(find.text('valiz'), findsOneWidget);
    expect(find.text('Türkçesi'), findsOneWidget);
    // Almanca arka yüzde yazmaz.
    expect(
        find.descendant(
            of: find.byType(KartyMeaningFace), matching: find.text('Koffer')),
        findsNothing);

    // Tekrar dokununca resme döner.
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(_angle(tester), 0);
    expect(find.text('valiz'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('basınca öbür düğmeler gibi titrer', (tester) async {
    await _phone(tester);
    final feedback = _Feedback();
    await tester.pumpWidget(
        _Host(karty: _card(7), meaning: 'valiz', feedback: feedback));
    await tester.pump();
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(KartyFlipSlab)));
    await tester.pump();
    // Titreşim basıldığı an, parmak kalkmadan.
    expect(feedback.presses, 1);
    await gesture.up();
    await tester.pumpAndSettle();
    // Geri dönüşte de.
    await tester.tap(find.byType(KartyFlipSlab));
    await tester.pumpAndSettle();
    expect(feedback.presses, 2);
  });

  testWidgets('karşılığı olmayan kart dönmez', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(_Host(karty: _card(7)));
    await tester.pump();
    expect(find.byType(KartyFlipSlab), findsNothing);

    await tester.tapAt(tester.getCenter(find.byType(SwipableCard)));
    await tester.pumpAndSettle();
    expect(find.byType(KartyFlipSlab), findsNothing);
    expect(find.text('Türkçesi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sıradaki kart önüyle gelir', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(_Host(karty: _card(7), meaning: 'valiz'));
    await tester.tap(find.byType(KartyFlipSlab));
    await tester.pumpAndSettle();
    expect(_angle(tester), closeTo(3.1416, .001));

    await tester.pumpWidget(_Host(karty: _card(8), meaning: 'ada'));
    await tester.pump();
    expect(_angle(tester), 0);
    expect(find.text('ada'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('parantezli ek ayrı satırda', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(_Host(karty: _card(73), meaning: 'doktor (erkek)'));
    await tester.tap(find.byType(KartyFlipSlab));
    await tester.pumpAndSettle();
    expect(find.text('doktor'), findsOneWidget);
    expect(find.text('(erkek)'), findsOneWidget);
    expect(KartyMeaningFace.split('valiz'), ('valiz', null));
    expect(KartyMeaningFace.split('police officer (male)'),
        ('police officer', 'male'));
  });

  testWidgets('hareket azaltılmışsa döner ama canlandırılmaz', (tester) async {
    await _phone(tester);
    await tester.pumpWidget(
        _Host(karty: _card(7), meaning: 'valiz', reduceMotion: true));
    await tester.tap(find.byType(KartyFlipSlab));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_angle(tester), closeTo(3.1416, .001));
    expect(find.text('valiz'), findsOneWidget);
  });

  testWidgets('ekran okuyucu kartı düğme olarak duyar ve çevirebilir',
      (tester) async {
    await _phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_Host(karty: _card(7), meaning: 'valiz'));
    await tester.pump();
    final node = find.bySemanticsLabel('Kartı çevir');
    expect(node, findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Kartı çevir'));
    await tester.pumpAndSettle();
    expect(find.text('valiz'), findsOneWidget);
    handle.dispose();
  });

  group('ipucu', () {
    setUp(() {
      debugKartyFlipHintOverride = false;
    });
    tearDown(() {
      debugKartyFlipHintOverride = true;
    });

    testWidgets('kart inince bir kez kenarından kalkıp oturur', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_Host(karty: _card(7), meaning: 'valiz'));
      await tester.pump();
      // 20 ms'de bir açıyı ölç: 0,9 sn bekler, 0,42 rad kalkar, hafifçe
      // taşarak yerine oturur.
      final angles = <double>[];
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        angles.add(_angle(tester));
      }
      final firstMove = angles.indexWhere((a) => a != 0);
      expect(firstMove * 20, inInclusiveRange(880, 960));
      expect(angles.reduce(math.max), closeTo(.42, .005));
      expect(angles.reduce(math.min), lessThan(0));
      expect(angles.last, 0);
      // İpucu kartı çevirmez.
      expect(find.text('valiz'), findsNothing);
    });

    testWidgets('hareket azaltılmışsa kalkmaz', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(
          _Host(karty: _card(7), meaning: 'valiz', reduceMotion: true));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(_angle(tester), 0);
      }
    });

    testWidgets('karşılığı olmayan kartta kalkmaz', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(_Host(karty: _card(7)));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(KartyFlipSlab), findsNothing);
    });
  });

  group('ipucu bilgisi cihazda', () {
    setUp(() {
      debugKartyFlipHintOverride = null;
      KartyFlipHint.debugReset();
      FlutterSecureStorage.setMockInitialValues({});
    });
    tearDown(() {
      debugKartyFlipHintOverride = true;
      KartyFlipHint.debugReset();
    });

    test('en çok ${KartyFlipHint.maxPeeks} kartta görünür', () async {
      for (var i = 0; i < KartyFlipHint.maxPeeks; i++) {
        expect(await KartyFlipHint.shouldPeek(), isTrue);
        await KartyFlipHint.recordPeek();
      }
      expect(await KartyFlipHint.shouldPeek(), isFalse);
    });

    test('kart bir kez çevrilince bir daha görünmez', () async {
      expect(await KartyFlipHint.shouldPeek(), isTrue);
      await KartyFlipHint.recordFlip();
      expect(await KartyFlipHint.shouldPeek(), isFalse);
      // Uygulama yeniden açılsa da (bellekteki bilgi silinse de).
      KartyFlipHint.debugReset();
      expect(await KartyFlipHint.shouldPeek(), isFalse);
    });
  });
}
