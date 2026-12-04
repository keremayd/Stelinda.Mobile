import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/models/karty_session_summary.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/screens/karty_path_screen.dart';
import 'package:stelinda/ui/screens/karty_session_summary_screen.dart';
import 'package:stelinda/ui/widgets/home_top_bar.dart';
import 'package:stelinda/ui/widgets/practice_station_marks.dart';

import 'helpers/karty_path_preview.dart';
import 'helpers/preview_fonts.dart';

/// "Günün tekrarı" yan durağı (4 Ara 2026, kullanıcı onayı;
/// `docs/TEKRAR_ARASTIRMA.md`): Artikel kendi düğümüne taşınınca boşalan
/// sol yuvada; vakti gelen kelimeleri biletsiz, 15'erli sorar, yeni desteyi
/// engellemez. Üç pano: patikada üç hâl, simge, turun özeti. Ana ekranın
/// durağı kurduğu kod `home_screen.dart`'ta (`_stations`); burada aynı
/// hâller elle verilir.
///
///   DAILY_CAPTURE=true flutter test --update-goldens test/daily_review_preview_test.dart
void main() {
  final capture = Platform.environment['DAILY_CAPTURE'] == 'true';
  setUpAll(loadPreviewFonts);

  ImageProvider img(String name) => MemoryImage(
        File('test/fixtures/karty_words/$name.png').readAsBytesSync(),
      );

  KartyStep deck(KartyStepState state, int number) => KartyStep(
        state: state,
        deck: number,
        label: 'Deste $number',
        title: 'Deste $number',
        upcoming: state == KartyStepState.upcoming
            ? [
                for (final n in ['apfel', 'banane', 'brot', 'wolke']) img(n)
              ]
            : const [],
      );

  KartyStep article(KartyStepState state) => KartyStep(
        state: state,
        label: 'Artikel',
        title: 'Artikel',
        newGoal: 16,
        article: true,
      );

  // Ünitenin ortası: iki deste ve Artikel bitti, şu anki adım Deste 3.
  final midUnit = KartyPathData(
    units: [
      KartyUnit(
        number: 1,
        title: 'Evde',
        state: KartyUnitState.current,
        wordCount: 24,
        consolidatedCount: 9,
        emblem: img('haus'),
        steps: [
          deck(KartyStepState.done, 1),
          deck(KartyStepState.done, 2),
          article(KartyStepState.done),
          const KartyStep(
            state: KartyStepState.current,
            deck: 3,
            label: 'Deste 3',
            title: 'Deste 3',
            newCount: 0,
            learnedCount: 0,
          ),
        ],
      ),
      KartyUnit(
        number: 2,
        title: 'Sofrada',
        state: KartyUnitState.locked,
        wordCount: 16,
        emblem: img('brot'),
        steps: [
          deck(KartyStepState.locked, 1),
          article(KartyStepState.locked),
          deck(KartyStepState.locked, 2),
        ],
      ),
    ],
  );

  // İlk gün: henüz tekrar vakti gelmiş kelime yok.
  final firstDay = KartyPathData(
    units: [
      KartyUnit(
        number: 1,
        title: 'Evde',
        state: KartyUnitState.current,
        wordCount: 24,
        emblem: img('haus'),
        steps: [
          const KartyStep(
            state: KartyStepState.current,
            deck: 1,
            label: 'Deste 1',
            title: 'Deste 1',
          ),
          deck(KartyStepState.upcoming, 2),
          article(KartyStepState.upcoming),
          deck(KartyStepState.upcoming, 3),
        ],
      ),
    ],
  );

  KartyPathStation daily(String detail,
          {bool open = false, bool done = false}) =>
      KartyPathStation(
        title: 'Günün tekrarı',
        spokenName: 'Günün tekrarı',
        icon: (tile) => DailyReviewMark(size: tile * 0.8, done: done),
        detail: detail,
        onTap: open ? () {} : null,
      );

  KartyPathStations stations(KartyPathStation left, {bool mistakes = true}) =>
      KartyPathStations(
        daily: left,
        review: previewReviewStation(
          detail: mistakes ? '2 hatanı düzelt' : 'Hatan yok',
          onTap: mistakes ? () {} : null,
        ),
      );

  Widget Function(double) header({required bool played}) =>
      (scale) => HomeTopBar(
            scale: scale,
            streakDays: played ? 7 : 6,
            playedToday: played,
            tickets: 4,
            maxTickets: 5,
          );

  Widget phone(Widget child) => ClipRRect(
        borderRadius: BorderRadius.circular(44),
        child: SizedBox(
          width: 430,
          height: 932,
          child: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              size: Size(430, 932),
              padding: EdgeInsets.only(top: 47),
              devicePixelRatio: 2,
            ),
            child: ColoredBox(color: const Color(0xFF041227), child: child),
          ),
        ),
      );

  Widget path(KartyPathData data, KartyPathStations stations,
          {double offset = 0, bool played = false}) =>
      SafeArea(
        child: KartyPathScreen(
          data: data,
          header: header(played: played),
          stations: stations,
          onContinue: () {},
          controller: ScrollController(initialScrollOffset: offset),
          scrollToCurrent: false,
        ),
      );

  Widget board(List<(String, String, Widget)> frames, {double width = 430}) =>
      Material(
        color: const Color(0xFF020A18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 34, 40, 40),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (title, subtitle, frame)) in frames.indexed) ...[
                if (i > 0) const SizedBox(width: 40),
                SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: AppTypography.heading,
                          fontFamily: AppTypography.displayFamily,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 44,
                        child: Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF8FA0B5),
                            fontSize: 16,
                            fontWeight: AppTypography.body,
                            fontFamily: AppTypography.family,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      frame,
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Future<void> render(
      WidgetTester tester, Size size, Widget child, String golden) async {
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(debugShowCheckedModeBanner: false, home: child),
    );
    await tester.pump();
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
  }

  testWidgets('günün tekrarı patikada', (tester) async {
    await render(
      tester,
      Size(40.0 + 3 * 470, 932 + 180),
      board([
        (
          'Vakti gelen var',
          'Günün ilk açılışında durak zıplar.\nDeste 3 de açık, bir dokunuşla oynanır.',
          phone(path(
            midUnit,
            stations(daily('15 kelime', open: true)),
            offset: 236,
          )),
        ),
        (
          'Bugünkü bitti',
          'Vakti gelenlerin hepsi tekrarlandı.\nBugün oynandığı için zıplama yok.',
          phone(path(
            midUnit,
            stations(daily('Bugünkü bitti', done: true)),
            offset: 236,
            played: true,
          )),
        ),
        (
          'Tekrar yok',
          'İlk gün: henüz vakti gelen kelime yok.',
          phone(path(
            firstDay,
            stations(daily('Bugün tekrar yok'), mistakes: false),
          )),
        ),
      ]),
      'goldens/daily_review_station.png',
    );
  }, skip: !capture);

  testWidgets('günün tekrarı simgesi', (tester) async {
    Widget tile((bool, bool) state, double width) {
      final (open, done) = state;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: width,
            height: width,
            decoration: BoxDecoration(
              color: open ? const Color(0xFF163258) : const Color(0xFF0C2244),
              borderRadius: BorderRadius.circular(width * 0.29),
            ),
            alignment: Alignment.center,
            child: Opacity(
              opacity: open ? 1 : 0.55,
              child: DailyReviewMark(size: width * 0.8, done: done),
            ),
          ),
        ],
      );
    }

    Widget row(double width) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final state in const [
              (true, false),
              (false, true),
              (false, false),
            ])
              tile(state, width),
          ],
        );

    await render(
      tester,
      const Size(900, 560),
      Material(
        color: const Color(0xFF041227),
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            children: [
              row(200),
              const SizedBox(height: 40),
              row(78),
            ],
          ),
        ),
      ),
      'goldens/daily_review_mark.png',
    );
  }, skip: !capture);

  testWidgets('günün tekrarı özeti', (tester) async {
    ImageProvider word(String name) => img(name);
    KartySessionSummary summary(int dueLeft) => KartySessionSummary(
          unit: KartyUnit(
            number: 1,
            title: 'Evde',
            state: KartyUnitState.current,
            wordCount: 24,
            consolidatedCount: 9,
            emblem: img('haus'),
          ),
          daily: true,
          dueLeft: dueLeft,
          consolidatedBefore: 9,
          newCount: 0,
          reviewCount: 15,
          points: 12,
          correct: 12,
          answered: 15,
          revenge: 3,
          words: [
            for (final (file, text, article) in const [
              ('apfel', 'Apfel', 'der'),
              ('banane', 'Banane', 'die'),
              ('brot', 'Brot', 'das'),
              ('buch', 'Buch', 'das'),
              ('katze', 'Katze', 'die'),
              ('lampe', 'Lampe', 'die'),
              ('schluessel', 'Schlüssel', 'der'),
              ('stuhl', 'Stuhl', 'der'),
              ('tasche', 'Tasche', 'die'),
              ('wolke', 'Wolke', 'die'),
            ])
              KartyWord(
                  word: text, article: article, image: word(file), box: 2),
          ],
        );

    Widget scene(KartySessionSummary summary) => ClipRRect(
          borderRadius: BorderRadius.circular(44),
          child: SizedBox(
            width: 430,
            height: 932,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(430, 932),
                padding: EdgeInsets.only(top: 47, bottom: 34),
                devicePixelRatio: 2,
              ),
              child: KartySessionSummaryScene(
                summary: summary,
                progress: 1,
                onContinue: () {},
                onPractice: () {},
              ),
            ),
          ),
        );

    await render(
      tester,
      Size(40.0 + 2 * 470, 932 + 180),
      board([
        (
          'Vakti gelen kaldı',
          'PRATİK YAP yok; BİR TUR DAHA\nyeni bir tekrar turu açar (biletsiz).',
          scene(summary(8)),
        ),
        (
          'Bugünkü bitti',
          'Yalnız patikaya dönülür.',
          scene(summary(0)),
        ),
      ]),
      'goldens/daily_review_summary.png',
    );
  }, skip: !capture);
}
