import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/Karty.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/models/karty_session_summary.dart';
import 'package:stelinda/models/responses/GetKartyByScoreResponse.dart';
import 'package:stelinda/providers/KartyProvider.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/KartyService.dart';
import 'package:stelinda/ui/screens/karty_session_summary_screen.dart';

/// Günün tekrarı (4 Ara 2026, `docs/TEKRAR_ARASTIRMA.md`): biletsiz, yalnız
/// tekrar soran 15'erli tur. Özette PRATİK YAP yok (biletsiz turdan sınırsız
/// puan olurdu); vakti gelen kaldıysa BİR TUR DAHA yeni bir tekrar turu açar.
/// Patikadaki durağın hâlleri `home_screen_test.dart`'ta.

class _Server extends Fake implements KartyService {
  _Server(this.script);

  /// Sırayla dönecek kartlar: kimlik ve aşama.
  final List<(int, KartyCardStage)> script;
  final List<int?> reviewsSent = [];
  var _next = 0;

  @override
  Future<ApiResponse<GetKartyByScoreResponse>> random({
    int? unit,
    int? deck,
    int? reviews,
    bool reinforce = false,
  }) async {
    reviewsSent.add(reviews);
    final (id, stage) = script[_next++];
    return ApiResponse(
      data: GetKartyByScoreResponse(
        id,
        'W$id',
        'der',
        'u/$id.png',
        0,
        0,
        stage: stage,
      ),
    );
  }
}

class _Files extends Fake implements LocalFileService {
  @override
  Future<String> cacheKartyImage(String imageUrl) async => imageUrl;
}

KartySessionSummary _summary({required int dueLeft}) => KartySessionSummary(
      unit: const KartyUnit(
        number: 1,
        title: 'Evde',
        state: KartyUnitState.current,
        wordCount: 24,
        consolidatedCount: 5,
      ),
      daily: true,
      dueLeft: dueLeft,
      consolidatedBefore: 5,
      newCount: 0,
      reviewCount: 15,
      points: 12,
      correct: 12,
      answered: 15,
      revenge: 3,
      words: const [],
    );

void main() {
  group('özet', () {
    Future<KartySummaryChoice?> open(
      WidgetTester tester,
      KartySessionSummary summary, {
      String? tap,
    }) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      KartySummaryChoice? choice;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          // Giriş animasyonu atlanır: düğmeler hemen basılabilir.
          data: const MediaQueryData(
            size: Size(430, 932),
            disableAnimations: true,
          ),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => KartySessionSummaryScreen(summary: summary),
                  ),
                );
              },
              child: const Text('AÇ'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('AÇ'));
      await tester.pumpAndSettle();
      if (tap != null) {
        await tester.tap(find.text(tap));
        await tester.pumpAndSettle();
      }
      return choice;
    }

    testWidgets('vakti gelen kaldıysa BİR TUR DAHA yeni tekrar turu açar',
        (tester) async {
      await open(tester, _summary(dueLeft: 7));
      expect(find.text('Tekrar tamam!'), findsOneWidget);
      expect(find.text('Pratik turu'), findsNothing);
      expect(find.text('Bir tur daha'), findsOneWidget);
      expect(
        find.textContaining('Vakti gelen 7 kelime daha var.'),
        findsOneWidget,
      );
    });

    testWidgets('BİR TUR DAHA pratik değil tekrar turu ister', (tester) async {
      final choice = await open(
        tester,
        _summary(dueLeft: 7),
        tap: 'Bir tur daha',
      );
      expect(choice, KartySummaryChoice.nextReviews);
    });

    testWidgets('kalmadıysa yalnız patikaya döner', (tester) async {
      await open(tester, _summary(dueLeft: 0));
      expect(find.byKey(const Key('karty-summary-practice')), findsNothing);
      expect(find.text('Pratik turu'), findsNothing);
      expect(find.text('Bir tur daha'), findsNothing);
      expect(find.textContaining('Bugünkü tekrarlar bitti.'), findsOneWidget);
    });
  });

  testWidgets('yeni turda sayaç sıfırlanır, pay dolunca inen kart atılır',
      (tester) async {
    const r = KartyCardStage.review;
    const p = KartyCardStage.practice;
    final server = _Server([
      (1, r), (2, r), (3, p), // ilk deste: pay dolmuş, üçüncüsü pratik
      (4, r), // yeni turda önden çekilen
    ]);
    final provider = KartyProvider()..startSession(unit: 1);
    late BuildContext context;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<KartyService>.value(value: server),
          Provider<LocalFileService>.value(value: _Files()),
        ],
        child: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ),
    );

    await provider.loadKarty(context);
    await provider.whenQueueFilled();
    expect(provider.cards.map((Karty k) => k.kartyId), [1, 2, 3]);

    provider.recordAnswered(provider.cards.first);
    expect(provider.reviewsAnswered, 1);

    provider.startNextReviewRound();
    expect(provider.reviewsAnswered, 0);
    // Baştaki (cevaplanan) kart yerinde; pratik kartı atıldı, tekrar kaldı.
    expect(provider.cards.map((Karty k) => k.kartyId), [1, 2]);

    // Sunucuya bildirilen: yeni turda cevaplanan 0 + kuyruktaki tekrar 1.
    provider.prefetchNextKarty(context, reviewMode: false);
    await provider.whenPrefetched();
    expect(server.reviewsSent.last, 1);
    await provider.loadKarty(context);
    expect(provider.cards.map((Karty k) => k.kartyId), [2, 4]);
  });
}
