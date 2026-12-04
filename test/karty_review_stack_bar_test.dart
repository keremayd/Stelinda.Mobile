import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/karty_review_stack_bar.dart';
import 'package:stelinda/ui/widgets/karty_top_bar.dart';

import 'helpers/preview_fonts.dart';

/// Rövanş'ın deney tüpü çubuğu (4 Ara 2026). Davranış testleri her koşuda;
/// önizleme:
///
///   REVIEW_BAR_CAPTURE=true flutter test --update-goldens \
///     test/karty_review_stack_bar_test.dart
final _capture = Platform.environment['REVIEW_BAR_CAPTURE'] == 'true';

// iPhone 17 genişliği (402) ve oyun ekranının ölçeği (750).
const _scale = 402 / 750;
const _barWidth = 380 * _scale;
const _barHeight = 28 * _scale;

KartyReviewTubePainter _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.descendant(
        of: find.byType(KartyReviewStackBar),
        matching: find.byType(CustomPaint)))
    .painter as KartyReviewTubePainter;

Widget _host(int done, int total) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: KartyReviewStackBar(
          width: _barWidth,
          height: _barHeight,
          completedStack: done,
          totalStack: total,
        ),
      ),
    );

void main() {
  testWidgets('dolgu bir sonraki kademeye kayarak ilerler', (tester) async {
    await tester.pumpWidget(_host(2, 6));
    expect(_painter(tester).progress, closeTo(2 / 6, 1e-9));
    expect(_painter(tester).segmentCount, 6);

    await tester.pumpWidget(_host(3, 6));
    await tester.pump(const Duration(milliseconds: 90));
    final midway = _painter(tester).progress;
    expect(midway, greaterThan(2 / 6));
    expect(midway, lessThan(3 / 6));

    await tester.pump(const Duration(milliseconds: 400));
    expect(_painter(tester).progress, closeTo(3 / 6, 1e-9));
  });

  testWidgets('12 kademeden çoğunda bölme çizilmez', (tester) async {
    await tester.pumpWidget(_host(4, 20));
    expect(_painter(tester).segmentCount, 0);
  });

  testWidgets('Rövanş çubuğu önizlemesi', (tester) async {
    if (!_capture) return;
    await loadPreviewFonts();
    const size = Size(402, 400);
    // Telefonun 3 katı çözünürlükte: altın görüntü mantıksal boyda alınıyor.
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Widget bar(double done, double zoom) => CustomPaint(
          size: Size(_barWidth * zoom, _barHeight * zoom),
          painter: KartyReviewTubePainter(progress: done / 6, segmentCount: 6),
        );

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF041227),
        body: SizedBox.expand(
          child: FittedBox(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: size,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Rövanş · 6 kademe',
                        style: TextStyle(
                            fontFamily: AppTypography.family,
                            fontWeight: AppTypography.label,
                            fontSize: 15,
                            color: Colors.white)),
                    const SizedBox(height: 10),
                    for (final done in const [0.0, 2.0, 2.6, 3.0, 5.0, 6.0])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: bar(done, 1),
                      ),
                    const SizedBox(height: 6),
                    for (final done in const [2.6, 3.0])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: bar(done, 1.8),
                      ),
                    const SizedBox(height: 14),
                    // Oyunun üst satırında, gerçek bileşenlerle
                    for (final done in const [2, 3])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _TopBar(done: done),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/karty_review_stack_bar.png'));
  });
}

/// Rövanş'ın üst satırı: duraklatma, çubuk, lig puanı, ses.
class _TopBar extends StatefulWidget {
  const _TopBar({required this.done});

  final int done;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  final scores = ScoreWithLivesProvider();
  final duration = ValueNotifier<int>(10);
  final reset = ValueNotifier<int>(0);
  final finished = ValueNotifier<bool>(false);
  final paused = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    scores.setScoreWithLives(ScoreWithLivesResponse(
        score: 107,
        experience: 107,
        lives: 5,
        maxLives: 5,
        league: LeagueProgressResponse(
            leagueKey: 'yildiz',
            leagueName: 'Yıldız',
            rank: 3,
            points: 142,
            minPoints: 100,
            maxPoints: 225,
            pointsToNextLeague: 83,
            progressRatio: .3,
            seasonKey: 1,
            seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
            seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
            leaderboardRank: 5,
            leagueUserCount: 30)));
  }

  @override
  void dispose() {
    for (final n in [duration, reset, finished, paused]) {
      n.dispose();
    }
    scores.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
        value: scores,
        child: KartyTopBar(
          scale: 370 / 750,
          duration: duration,
          timeBarResetNotifier: reset,
          isFinished: finished,
          isPaused: paused,
          isBoostActive: false,
          isIntroducing: false,
          reviewMode: true,
          reviewTotalStack: 6,
          reviewCompletedStack: widget.done,
          muted: false,
          onToggleSound: () {},
          onPause: () {},
        ),
      );
}
