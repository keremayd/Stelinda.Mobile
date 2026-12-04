import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/ui/screens/karty_path_screen.dart';

import 'helpers/preview_fonts.dart';

/// Biten destenin penceresi (4 Ara 2026, kullanıcı): "+N kelime daha"ya
/// basılınca öteki kelimeler aynı pencerede, kaydırılabilir listede görünür;
/// pencere uzamaz.
///
/// Önizleme: `STEP_SHEET_CAPTURE=true flutter test --update-goldens
/// test/karty_step_sheet_more_words_test.dart`
void main() {
  final capture = Platform.environment['STEP_SHEET_CAPTURE'] == 'true';
  setUpAll(loadPreviewFonts);

  ImageProvider img(String name) => MemoryImage(
        File('test/fixtures/karty_words/$name.png').readAsBytesSync(),
      );

  KartyWord w(String word, String article, String image, int box,
          {bool due = false}) =>
      KartyWord(
        word: word,
        article: article,
        image: img(image),
        box: box,
        due: due,
        reinforced: box >= 2,
      );

  final words = [
    w('Buch', 'das', 'buch', 5),
    w('Tasche', 'die', 'tasche', 4),
    w('Schlüssel', 'der', 'schluessel', 1, due: true),
    w('Klosett', 'das', 'klosett', 1, due: true),
    w('Katze', 'die', 'katze', 3),
    w('Wolke', 'die', 'wolke', 2),
    w('Brot', 'das', 'brot', 2),
    w('Lampe', 'die', 'lampe', 1),
  ];

  KartyStep deck(List<KartyWord> words) => KartyStep(
        state: KartyStepState.done,
        deck: 1,
        label: 'Deste 1',
        title: 'Deste 1',
        words: words,
      );

  const unit = KartyUnit(
    number: 1,
    title: 'Evde',
    state: KartyUnitState.current,
    wordCount: 24,
  );

  const phone = Size(402, 874);

  Future<void> pumpSheet(WidgetTester tester, KartyStep step,
      {bool reduceMotion = false}) async {
    tester.view.physicalSize = phone * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: MediaQuery(
        data: MediaQueryData(size: phone, disableAnimations: reduceMotion),
        child: ColoredBox(
          color: const Color(0xFF020A18),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: KartyStepSheet(
              unit: unit,
              step: step,
              scale: phone.width / 750,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  Finder sheetList() => find.byKey(const ValueKey('step-sheet-word-list'));

  testWidgets('kelime daha: liste aynı pencerede açılır, pencere uzamaz',
      (tester) async {
    await pumpSheet(tester, deck(words));

    for (final word in ['Buch', 'Tasche', 'Schlüssel', 'Klosett']) {
      expect(find.text(word), findsOneWidget);
    }
    expect(find.text('Katze'), findsNothing);
    expect(find.text('+4 kelime daha'), findsOneWidget);

    final sheetSize = tester.getSize(find.byType(KartyStepSheet));
    final listRect = tester.getRect(sheetList());

    await tester.tap(find.byKey(const ValueKey('step-sheet-more-words')));
    await tester.pumpAndSettle();

    expect(find.text('+4 kelime daha'), findsNothing);
    expect(tester.getSize(find.byType(KartyStepSheet)), sheetSize,
        reason: 'pencere uzamaz');
    expect(tester.getRect(sheetList()), listRect,
        reason: 'liste kapalı hâlin yerinde ve boyunda');

    // Liste kalan kelimelere kaydı: son kelime listenin içinde görünüyor.
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: sheetList(), matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, greaterThan(0));
    for (final word in ['Katze', 'Wolke', 'Brot', 'Lampe']) {
      final rect = tester.getRect(find.text(word));
      expect(listRect.contains(rect.center), isTrue, reason: '$word görünür');
    }

    // Geri kaydırınca ilk kelimeler yine orada.
    await tester.drag(sheetList(), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, 0);
    expect(listRect.contains(tester.getRect(find.text('Buch')).center), isTrue);
  });

  testWidgets('hareket azaltılmışsa liste beklemeden kayar', (tester) async {
    await pumpSheet(tester, deck(words), reduceMotion: true);
    await tester.tap(find.byKey(const ValueKey('step-sheet-more-words')));
    await tester.pump();
    await tester.pump();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: sheetList(), matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
  });

  testWidgets('dört kelimelik destede bağlantı ve kaydırma yok',
      (tester) async {
    await pumpSheet(tester, deck(words.take(4).toList()));
    expect(find.textContaining('kelime daha'), findsNothing);
    expect(sheetList(), findsNothing);
    expect(find.byType(Scrollable), findsNothing);
  });

  // ------------------------------------------------------------ Önizleme --

  for (final (name, open) in [('kapali', false), ('acik', true)]) {
    testWidgets('önizleme: $name', (tester) async {
      await pumpSheet(tester, deck(words), reduceMotion: true);
      await precachePreviewImages(tester);
      if (open) {
        await tester.tap(find.byKey(const ValueKey('step-sheet-more-words')));
        await tester.pump();
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/karty_step_sheet_more_words_$name.png'));
    }, skip: !capture);
  }
}
