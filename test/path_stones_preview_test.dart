import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/ui/screens/karty_path_screen.dart';

import 'helpers/karty_path_preview.dart';
import 'helpers/preview_fonts.dart';

/// Patikanın taşları (6 Ara 2026, kullanıcı: "patika noktaları düzensiz ve
/// deste altlarında kaldığı oluyor"). İki sahne, iPhone 17 boyunda
/// kaydırmanın tamamı: ünitenin başı (Deste 1 şu anki düğüm) ve ortası
/// (Artikel geçilmiş, Deste 3 şu anki düğüm).
///
///   PATH_STONES_CAPTURE=true flutter test --update-goldens test/path_stones_preview_test.dart
void main() {
  setUpAll(loadPreviewFonts);

  ImageProvider img(String name) => MemoryImage(
        File('test/fixtures/karty_words/$name.png').readAsBytesSync(),
      );

  KartyWord w(String word, String article, String image) => KartyWord(
        word: word,
        article: article,
        image: img(image),
        box: 1,
      );

  final words = [
    w('Buch', 'das', 'buch'),
    w('Tasche', 'die', 'tasche'),
    w('Schlüssel', 'der', 'schluessel'),
    w('Katze', 'die', 'katze'),
  ];

  KartyStep deck(KartyStepState state, int number) => KartyStep(
        state: state,
        deck: number,
        label: 'Deste $number',
        title: 'Deste $number',
        words: state == KartyStepState.done ? words : const [],
      );

  KartyStep article(KartyStepState state) => KartyStep(
        state: state,
        label: 'Artikel',
        title: 'Artikel',
        newGoal: 16,
        learnedCount: state == KartyStepState.done ? 16 : 0,
        article: true,
      );

  const current1 = KartyStep(
    state: KartyStepState.current,
    deck: 1,
    label: 'Deste 1',
    title: 'Deste 1',
  );
  const current3 = KartyStep(
    state: KartyStepState.current,
    deck: 3,
    label: 'Deste 3',
    title: 'Deste 3',
    newCount: 3,
    learnedCount: 2,
  );

  KartyPathData path({required bool middle}) => KartyPathData(
        units: [
          KartyUnit(
            number: 1,
            title: 'Evde',
            state: KartyUnitState.current,
            wordCount: 24,
            consolidatedCount: middle ? 9 : 0,
            emblem: img('haus'),
            steps: middle
                ? [
                    deck(KartyStepState.done, 1),
                    deck(KartyStepState.done, 2),
                    article(KartyStepState.done),
                    current3,
                  ]
                : [
                    current1,
                    deck(KartyStepState.upcoming, 2),
                    article(KartyStepState.upcoming),
                    deck(KartyStepState.upcoming, 3),
                  ],
          ),
          KartyUnit(
            number: 2,
            title: 'Sofrada',
            state: KartyUnitState.locked,
            wordCount: 24,
            emblem: img('brot'),
            steps: [
              deck(KartyStepState.locked, 1),
              deck(KartyStepState.locked, 2),
              article(KartyStepState.locked),
              deck(KartyStepState.locked, 3),
            ],
          ),
        ],
      );

  testWidgets('patika taşları — iki sahne', (tester) async {
    if (Platform.environment['PATH_STONES_CAPTURE'] != 'true') return;
    // iPhone 17 (402 × 874), alt menü (~84 pt) çıkınca kalan patika alanı.
    const width = 402.0;
    const height = 790.0;
    const gap = 24.0;
    Widget phone(KartyPathData data) => ClipRect(
          child: SizedBox(
            width: width,
            height: height,
            child: MediaQuery(
              data: const MediaQueryData(
                disableAnimations: true,
                size: Size(width, height),
                padding: EdgeInsets.only(top: 47),
                devicePixelRatio: 2,
              ),
              child: KartyPathScreen(
                data: data,
                header: previewPathHeader,
                stations: previewStations(),
                onContinue: () {},
                scrollToCurrent: false,
              ),
            ),
          ),
        );

    const size = Size(width * 4 + gap * 3, height);
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Material(
        color: const Color(0xFF020A18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            phone(path(middle: false)),
            const SizedBox(width: gap),
            phone(path(middle: false)),
            const SizedBox(width: gap),
            phone(path(middle: true)),
            const SizedBox(width: gap),
            phone(path(middle: true)),
          ],
        ),
      ),
    ));
    await tester.pump();
    // İkinci ve dördüncü telefon ünitenin devamını gösterir.
    for (final i in [1, 3]) {
      final scrollable = find.byType(Scrollable).at(i);
      tester.state<ScrollableState>(scrollable).position.jumpTo(560);
    }
    await tester.pump();
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/path_stones.png'),
    );
  });
}
