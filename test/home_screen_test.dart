import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/models/ArticlePractice.dart';
import 'package:stelinda/ui/widgets/step_intro_sheet.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/karty_session.dart';
import 'package:stelinda/models/responses/DailyActivityResponse.dart';
import 'package:stelinda/models/responses/DailyQuestsResponse.dart';
import 'package:stelinda/models/responses/KartyPathResponse.dart';
import 'package:stelinda/models/responses/ProfileLearningStatsResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/models/responses/UpdateLivesResponse.dart';
import 'package:stelinda/providers/ArticlePracticeProvider.dart';
import 'package:stelinda/providers/KartyPathProvider.dart';
import 'package:stelinda/providers/KartyProvider.dart';
import 'package:stelinda/providers/ProfileLearningStatsProvider.dart';
import 'package:stelinda/providers/QuestsProvider.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/services/ArticlePracticeService.dart';
import 'package:stelinda/services/KartyService.dart';
import 'package:stelinda/services/QuestService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/ui/screens/home_screen.dart';
import 'package:stelinda/ui/screens/karty_path_screen.dart';
import 'package:stelinda/ui/screens/karty_unit_unlock_screen.dart';
import 'package:stelinda/ui/widgets/practice_station_marks.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';
import 'package:stelinda/ui/widgets/streak_day_card.dart';
import 'package:stelinda/ui/widgets/ticket_spend_scene.dart';
import 'package:provider/provider.dart';

import 'helpers/preview_fonts.dart';

/// Ana ekran Karty Yolu'nun kendisi: duraklar istatistikten beslenir, oyunlar
/// buradan tek dokunuşla açılır, dönüşte bekleyenler sırayla gösterilir.
ScoreWithLivesResponse _score({required bool played, int streak = 3}) =>
    ScoreWithLivesResponse(
      score: 0,
      experience: 40,
      lives: 12,
      maxLives: 15,
      streak: streak,
      longestStreak: 5,
      playedToday: played,
      streakWeek: [
        for (var i = 0; i < 7; i++)
          DailyActivityDay(
            date: DateTime(2026, 11, 1 + i),
            active: i < streak,
            frozen: false,
          ),
      ],
    );

ProfileLearningStatsResponse _stats({
  int learned = 20,
  int articles = 12,
  int reviews = 6,
}) =>
    ProfileLearningStatsResponse.fromJson({
      'learnedWordCount': learned,
      'learnedArticleCount': articles,
      'reviewPendingCount': reviews,
      'currentStreak': 3,
      'longestStreak': 5,
    });

/// Ünite 1: Deste 1 bitti, Artikel adımı (iki desteli ünitede Deste 1'den
/// sonra), Deste 2. [articleCurrent] ise Artikel şu anki adım (4/10),
/// değilse bitmiş ve Deste 2 şu anki. [due]: bütün ünitelerden vakti gelen
/// tekrar (Günün tekrarı).
KartyPathResponse _path({
  int? pendingUnlock,
  bool articleCurrent = false,
  int due = 0,
  bool reviewedToday = false,
}) =>
    KartyPathResponse.fromJson({
      'deckSize': 8,
      'pendingUnlockSequence': pendingUnlock,
      'dueReviewCount': due,
      'reviewedToday': reviewedToday,
      'units': [
        {
          'sequence': 1,
          'title': 'Evde',
          'state': 'current',
          'wordCount': 16,
          'consolidatedCount': 3,
          'unlockGoal': 0.8,
          'steps': [
            {
              'state': 'done',
              'deck': 1,
              'newCount': 8,
              'learnedCount': 8,
              'newGoal': 8,
              'reviewCount': 0,
              'dueCount': 0,
              'words': <dynamic>[],
              'upcomingImageUrls': <String>[],
            },
            {
              'state': articleCurrent ? 'current' : 'done',
              'article': true,
              'newCount': 0,
              'learnedCount': articleCurrent ? 4 : 10,
              'newGoal': 10,
              'reviewCount': 0,
              'dueCount': 0,
              'words': <dynamic>[],
              'upcomingImageUrls': <String>[],
            },
            {
              'state': articleCurrent ? 'upcoming' : 'current',
              'deck': 2,
              'newCount': articleCurrent ? 0 : 3,
              'learnedCount': articleCurrent ? 0 : 2,
              'newGoal': 8,
              'reviewCount': articleCurrent ? 0 : 5,
              'dueCount': 0,
              'words': <dynamic>[],
              'upcomingImageUrls': <String>[],
            },
          ],
        },
        {
          'sequence': 2,
          'title': 'Yolculuk',
          'state': pendingUnlock == null ? 'locked' : 'current',
          'wordCount': 8,
          'consolidatedCount': 0,
          'unlockGoal': 0.8,
          'steps': [
            {
              'state': pendingUnlock == null ? 'locked' : 'upcoming',
              'deck': 1,
              'newCount': 0,
              'newGoal': 8,
              'reviewCount': 0,
              'dueCount': 0,
              'words': <dynamic>[],
              'upcomingImageUrls': <String>[],
            },
          ],
        },
      ],
    });

class _User extends Fake implements UserService {
  _User(this.provider, this.score, this.stats);

  final ScoreWithLivesProvider provider;
  ScoreWithLivesResponse score;
  ProfileLearningStatsResponse stats;
  int spent = 0;
  String? spendError;
  int scoreFetches = 0;
  int statsFetches = 0;

  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
    BuildContext context,
  ) async {
    scoreFetches += 1;
    provider.setScoreWithLives(score);
    return ApiResponse(data: score);
  }

  @override
  Future<ApiResponse<UpdateLivesResponse>> updateLivesById() async {
    spent += 1;
    return ApiResponse(errorCode: spendError);
  }

  @override
  Future<ApiResponse<ProfileLearningStatsResponse>>
      profileLearningStatsById() async {
    statsFetches += 1;
    return ApiResponse(data: stats);
  }
}

/// Oyunun ilk kartlarının ne zaman hazırlandığını sayar.
class _Cards extends KartyProvider {
  int prepared = 0;
  int? unit;
  int? deck;
  bool? reinforce;
  int resets = 0;

  @override
  void prepareSession(BuildContext context,
      {int? unit, int? deck, bool reinforce = false}) {
    prepared += 1;
    this.unit = unit;
    this.deck = deck;
    this.reinforce = reinforce;
  }

  @override
  void reset() {
    resets += 1;
    super.reset();
  }
}

class _Articles extends ArticlePracticeProvider {
  _Articles() : super(_ArticleService());

  int prepared = 0;
  int? configuredUnit;

  @override
  void configure({int? unit}) {
    configuredUnit = unit;
    super.configure(unit: unit);
  }

  @override
  void prepareFirstTask() => prepared += 1;
}

class _ArticleService extends Fake implements ArticlePracticeService {}

class _Karty extends Fake implements KartyService {
  KartyPathResponse response = _path();
  int pathFetches = 0;

  @override
  Future<ApiResponse<KartyPathResponse>> path() async {
    pathFetches += 1;
    return ApiResponse(data: response);
  }
}

/// Görevler verisinin kaç kez istendiğini sayar.
class _QuestService extends Fake implements QuestService {
  int loads = 0;

  @override
  Future<ApiResponse<DailyQuestsResponse>> getDailyQuests() async {
    loads += 1;
    return ApiResponse(
      data: DailyQuestsResponse(
        dayKey: 20261112,
        resetAtUtc: DateTime.utc(2026, 11, 12, 21),
      ),
    );
  }
}

class _Home {
  _Home(this.user, this.karty);

  final _User user;
  final _Karty karty;
  final quests = _QuestService();
  String? openedRoute;
  Object? openedArguments;
  final cards = _Cards();
  final articles = _Articles();
  bool? openedThroughPortal;
}

/// Şu anki düğüm: erişilebilirlik etiketi yaptığı işi söylüyor.
Finder _currentNode() => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label?.endsWith('Devam et') ?? false),
    );

/// Ünite 1 hedefe ulaştı (desteleri ve Artikel adımı bitti, 16 kelimenin
/// [consolidated] kadarı pekişti); patika Ünite 2'nin ilk destesinde.
KartyPathResponse _pastUnitPath({required int consolidated}) {
  Map<String, dynamic> step(String state, {int? deck, bool article = false}) =>
      {
        'state': state,
        if (deck != null) 'deck': deck,
        if (article) 'article': true,
        'newCount': state == 'current' ? 3 : 8,
        'learnedCount': state == 'current' ? 2 : 8,
        'newGoal': 8,
        'reviewCount': 0,
        'dueCount': 0,
        'words': <dynamic>[],
        'upcomingImageUrls': <String>[],
      };
  return KartyPathResponse.fromJson({
    'deckSize': 8,
    'dueReviewCount': 0,
    'reviewedToday': false,
    'units': [
      {
        'sequence': 1,
        'title': 'Evde',
        'state': 'done',
        'wordCount': 16,
        'consolidatedCount': consolidated,
        'unlockGoal': 0.8,
        'steps': [
          step('done', deck: 1),
          step('done', article: true),
          step('done', deck: 2),
        ],
      },
      {
        'sequence': 2,
        'title': 'Yolculuk',
        'state': 'current',
        'wordCount': 8,
        'consolidatedCount': 0,
        'unlockGoal': 0.8,
        'steps': [step('current', deck: 1)],
      },
    ],
  });
}

/// Kapıların erişilebilirlik etiketleri (`pathGateDone`, `pathGateLocked`).
const _gateDone = 'Ünite sonu, hedefe ulaşıldı';
const _gateLocked = 'Ünite sonu, pekiştirme';

Finder _gate(String label) => find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == label,
    );

/// Karonun dokunuşa açık olup olmadığı ([IgnorePointer]).
bool _gateIgnored(WidgetTester tester, String label) => tester
    .widget<IgnorePointer>(find
        .descendant(
          of: _gate(label),
          matching: find.byType(IgnorePointer),
        )
        .first)
    .ignoring;

/// Patikayı başa kaydırır: Ünite 1 baştan sona, kapısı ekranda.
Future<void> _showFirstGate(WidgetTester tester) async {
  final scrollable = find.descendant(
    of: find.byType(SingleChildScrollView),
    matching: find.byType(Scrollable),
  );
  tester.state<ScrollableState>(scrollable.first).position.jumpTo(0);
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 24; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_Home> _pump(
  WidgetTester tester, {
  bool played = true,
  ProfileLearningStatsResponse? stats,
  KartyPathResponse? path,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final scoreProvider = ScoreWithLivesProvider();
  final user = _User(scoreProvider, _score(played: played), stats ?? _stats());
  final karty = _Karty();
  if (path != null) karty.response = path;
  final home = _Home(user, karty);

  Widget game(String route) => Builder(
        builder: (context) {
          home.openedRoute = route;
          home.openedArguments = ModalRoute.of(context)?.settings.arguments;
          home.openedThroughPortal = ModalRoute.of(context) is GamePortalRoute;
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('ÇIK'),
              ),
            ),
          );
        },
      );

  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider<UserService>.value(value: user),
      Provider<KartyService>.value(value: karty),
      ChangeNotifierProvider.value(value: scoreProvider),
      ChangeNotifierProvider(create: (_) => ProfileLearningStatsProvider()),
      ChangeNotifierProvider(create: (_) => KartyPathProvider(karty)),
      ChangeNotifierProvider<KartyProvider>.value(value: home.cards),
      ChangeNotifierProvider<ArticlePracticeProvider>.value(
        value: home.articles,
      ),
      ChangeNotifierProvider(create: (_) => QuestsProvider(home.quests)),
    ],
    child: MaterialApp(
      routes: {
        '/kartyquiz': (_) => game('/kartyquiz'),
        '/kartyreview': (_) => game('/kartyreview'),
        '/articlepractice': (_) => game('/articlepractice'),
      },
      home: const HomeScreen(),
    ),
  ));
  await _settle(tester);
  expect(tester.takeException(), isNull);
  return home;
}

Future<void> _closeGame(WidgetTester tester) async {
  await tester.tap(find.text('ÇIK'));
  await _settle(tester);
}

/// Üst şeritteki bilet sayacının resimleri: kalınlık bandı ve yüz
/// (`TicketBalance`).
const _counterTickets = 2;

void main() {
  setUpAll(loadPreviewFonts);

  testWidgets('yanda Günün tekrarı ve Rövanş; ikinci satırlar işini söyler',
      (tester) async {
    await _pump(tester);
    // Artikel yan durağı yok (24 Kas 2026): Artikel patikada kendi adımı.
    expect(find.byType(ArticleDragMark), findsNothing);
    expect(find.text('Artikel'), findsOneWidget);
    expect(find.text('der/die/das tekrarı'), findsOneWidget);
    expect(find.text('Günün tekrarı'), findsOneWidget);
    expect(find.text('Bugün tekrar yok'), findsOneWidget);
    expect(find.text('Rövanş'), findsOneWidget);
    expect(find.text('6 hatanı düzelt'), findsOneWidget);
    // Etiket tanışılanı (3) değil doğru bilineni (2) sayar: deste onunla biter.
    expect(find.text('2/8 yeni · 5 tekrar'), findsOneWidget);
  });

  testWidgets('kapalı Rövanş nedenini yazar ve açılmaz', (tester) async {
    final home = await _pump(
      tester,
      stats: _stats(learned: 1, articles: 0, reviews: 0),
    );
    expect(find.text('Hatan yok'), findsOneWidget);

    await tester.tap(find.byType(RevengeCardMark), warnIfMissed: false);
    await _settle(tester);
    expect(home.openedRoute, isNull);
    expect(home.user.spent, 0);
  });

  group('Günün tekrarı', () {
    testWidgets("vakti gelen varsa 15'erli tur, bilet harcamadan açılır",
        (tester) async {
      final home = await _pump(tester, path: _path(due: 23));
      expect(find.text('15 kelime'), findsOneWidget);

      await tester.tap(find.byType(DailyReviewMark));
      await tester.pump();
      // Bilet sahnesi yok: sayacın iki resmi yerinde, kart hazırlanmaz.
      expect(
        find.image(const AssetImage('assets/icons/ticket.png')),
        findsNWidgets(_counterTickets),
      );
      expect(home.cards.prepared, 0);
      await _settle(tester);

      expect(home.user.spent, 0);
      expect(home.openedRoute, '/kartyquiz');
      final session = home.openedArguments! as KartySessionArgs;
      expect(session.daily, isTrue);
      expect(session.deck, isNull);
      expect(session.reinforce, isFalse);
      expect(session.reviewCount, 15);
      expect(session.unit.number, 1);
      expect(session.hasWork, isTrue);
    });

    testWidgets("15'ten azsa hepsi", (tester) async {
      await _pump(tester, path: _path(due: 4));
      expect(find.text('4 kelime'), findsOneWidget);
    });

    testWidgets('bugünkü bittiyse söyler, açılmaz', (tester) async {
      final home = await _pump(tester, path: _path(reviewedToday: true));
      expect(find.text('Bugünkü bitti'), findsOneWidget);
      expect(
        tester.widget<DailyReviewMark>(find.byType(DailyReviewMark)).done,
        isTrue,
      );

      await tester.tap(find.byType(DailyReviewMark), warnIfMissed: false);
      await _settle(tester);
      expect(home.openedRoute, isNull);
    });

    testWidgets('vakti gelen yoksa söyler, açılmaz', (tester) async {
      final home = await _pump(tester);
      expect(find.text('Bugün tekrar yok'), findsOneWidget);
      expect(
        tester.widget<DailyReviewMark>(find.byType(DailyReviewMark)).done,
        isFalse,
      );
      await tester.tap(find.byType(DailyReviewMark), warnIfMissed: false);
      await _settle(tester);
      expect(home.openedRoute, isNull);
    });

    testWidgets('günün ilk açılışında durak zıplar, düğüm durur',
        (tester) async {
      await _pump(tester, played: false, path: _path(due: 5));
      final node = tester.getBottomLeft(_currentNode()).dy;
      final marks = <double>[];
      for (var i = 0; i < 95; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.getBottomLeft(_currentNode()).dy, node);
        marks.add(tester.getBottomLeft(find.byType(DailyReviewMark)).dy);
      }
      expect(marks.reduce(math.max) - marks.reduce(math.min), greaterThan(4));
    });

    testWidgets('oynandıysa durak da zıplamaz', (tester) async {
      await _pump(tester, path: _path(due: 5));
      final rest = tester.getBottomLeft(find.byType(DailyReviewMark)).dy;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.getBottomLeft(find.byType(DailyReviewMark)).dy, rest);
      }
    });

    testWidgets('ilk açılış açıklama kartıyla', (tester) async {
      debugStepIntroSeenOverride = false;
      addTearDown(() => debugStepIntroSeenOverride = true);
      final home = await _pump(tester, path: _path(due: 9));

      await tester.tap(find.byType(DailyReviewMark));
      await _settle(tester);
      expect(find.text('Vakti gelen kelimelerin tekrarı'), findsOneWidget);
      expect(find.text('Bilet harcanmaz'), findsOneWidget);
      expect(home.openedRoute, isNull);

      await tester.tap(find.text('BAŞLA'));
      await _settle(tester);
      expect(home.openedRoute, '/kartyquiz');
      expect(home.user.spent, 0);
    });
  });

  testWidgets('Artikel adımı şu anki düğümse ilerlemesini sayar',
      (tester) async {
    await _pump(tester, path: _path(articleCurrent: true));
    expect(find.byType(ArticleDragMark), findsOneWidget);
    expect(find.text('4/10 artikel'), findsOneWidget);
  });

  testWidgets('düğüme dokunmak bileti harcar, oyunu şu anki desteyle açar',
      (tester) async {
    final home = await _pump(tester);
    await tester.tap(_currentNode());
    await tester.pump();
    // Kartlar sahne sürerken inmeye başlar.
    expect(home.cards.prepared, 1);
    expect(home.cards.unit, 1);
    expect(home.cards.deck, 2);
    await _settle(tester);

    expect(home.user.spent, 1);
    expect(home.openedRoute, '/kartyquiz');
    final session = home.openedArguments! as KartySessionArgs;
    expect(session.unit.number, 1);
    expect(session.deck, 2);
    expect(session.reviewCount, 5);
  });

  // Geçmiş ünitenin kapısı (20 Ara 2026, kullanıcı): ünite hedefe ulaşıp
  // patika sonraki üniteye geçince kalan kelimeler yalnız pekiştirme
  // turunda pekişir; kapı o ünitenin turunu şu anki kapı gibi açar.
  group('geçmiş ünitenin kapısı', () {
    testWidgets('kalan kelime varsa o ünitenin turunu bir biletle açar',
        (tester) async {
      final home = await _pump(tester, path: _pastUnitPath(consolidated: 13));
      await _showFirstGate(tester);
      expect(find.text('13/16 kelime'), findsOneWidget);
      expect(_gateIgnored(tester, _gateDone), isFalse);

      await tester.tap(_gate(_gateDone));
      await tester.pump();
      // Kartlar sahne sürerken o ünitenin pekiştirmesinden inmeye başlar.
      expect(home.cards.prepared, 1);
      expect(home.cards.unit, 1);
      expect(home.cards.deck, isNull);
      expect(home.cards.reinforce, isTrue);
      await _settle(tester);

      expect(home.user.spent, 1);
      expect(home.openedRoute, '/kartyquiz');
      expect(home.openedThroughPortal, isTrue);
      final session = home.openedArguments! as KartySessionArgs;
      expect(session.unit.number, 1);
      expect(session.reinforce, isTrue);
      expect(session.deck, isNull);
    });

    testWidgets('bütün kelimeler pekişince basılmaz, bilet gitmez',
        (tester) async {
      final home = await _pump(tester, path: _pastUnitPath(consolidated: 16));
      await _showFirstGate(tester);
      expect(find.text('16/16 kelime'), findsOneWidget);
      expect(_gateIgnored(tester, _gateDone), isTrue);

      await tester.tap(_gate(_gateDone), warnIfMissed: false);
      await _settle(tester);
      expect(home.cards.prepared, 0);
      expect(home.user.spent, 0);
      expect(home.openedRoute, isNull);
    });

    testWidgets('desteleri bitmemiş ünitenin kapısı basılmaz', (tester) async {
      final home = await _pump(tester, path: _pastUnitPath(consolidated: 13));
      // Ünite 2'nin kapısı: şu anki destenin altında, kilitli.
      expect(_gateIgnored(tester, _gateLocked), isTrue);
      await tester.tap(_gate(_gateLocked), warnIfMissed: false);
      await _settle(tester);
      expect(home.cards.prepared, 0);
      expect(home.user.spent, 0);
      expect(home.openedRoute, isNull);
    });
  });

  testWidgets('dokununca sayaç düşer, oyun sahne bitmeden açılmaz',
      (tester) async {
    final home = await _pump(tester);
    expect(find.text('12'), findsOneWidget);

    await tester.tap(_currentNode());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 10));

    expect(find.text('11'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    expect(home.openedRoute, isNull);

    await _settle(tester);
    expect(home.openedRoute, '/kartyquiz');
  });

  testWidgets('giriş reddedilirse sayaç geri gelir, oyun açılmaz',
      (tester) async {
    final home = await _pump(tester);
    home.user.spendError = 'E9999';

    await tester.tap(_currentNode());
    await _settle(tester);

    expect(find.text('12'), findsOneWidget);
    expect(home.openedRoute, isNull);
    expect(home.cards.resets, 1);
    expect(
      find.image(const AssetImage('assets/icons/ticket.png')),
      findsNWidgets(_counterTickets),
    );
  });

  testWidgets('yolda bilet etiketi yok, balon yok', (tester) async {
    await _pump(tester);
    expect(
      find.image(const AssetImage('assets/icons/ticket-one.png')),
      findsNothing,
    );
    expect(find.text('DEVAM ET'), findsNothing);
  });

  testWidgets('etikete dokununca adım penceresi açılır, bilet gitmez',
      (tester) async {
    final home = await _pump(tester);
    await tester.tap(find.text('Deste 2'));
    await _settle(tester);

    expect(find.byType(KartyStepSheet), findsOneWidget);
    expect(home.user.spent, 0);
  });

  testWidgets('bugün henüz oynanmadıysa düğüm aralıklı zıplar', (tester) async {
    await _pump(tester, played: false);
    final bottoms = <double>[];
    // Bir tam döngü; alt kenar ezilişten etkilenmez, yalnız yüksekliği ölçer.
    for (var i = 0; i < 95; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      bottoms.add(tester.getBottomLeft(_currentNode()).dy);
    }
    final rest = bottoms.reduce(math.max);
    final peak = bottoms.reduce(math.min);

    expect(rest - peak, closeTo(12 * 430 / 750, 0.5));
    // Sıçrama döngünün ilk %30'unda, kalanında yerinde durur.
    expect(bottoms.where((y) => y == rest).length, greaterThan(60));
  });

  testWidgets('bugün oynandıysa düğüm zıplamaz', (tester) async {
    await _pump(tester);
    final rest = tester.getBottomLeft(_currentNode()).dy;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.getBottomLeft(_currentNode()).dy, rest);
    }
  });

  testWidgets('bilet sayaçtan kalkar, kesilir, düğüme girince oyun açılır',
      (tester) async {
    final home = await _pump(tester);
    final tickets = find.image(const AssetImage('assets/icons/ticket.png'));
    expect(tickets, findsNWidgets(_counterTickets));
    // Sayacın ikinci resmi biletin yüzü (ilki kalınlık bandı).
    final counter = tester.getCenter(tickets.at(1));

    await tester.tap(_currentNode());
    await tester.pump();
    // Sayaç + sahnedeki bilet (kalınlık bandı ve yüz).
    expect(tickets, findsNWidgets(_counterTickets + 2));
    expect((tester.getCenter(tickets.last) - counter).distance, lessThan(8));

    await tester.pump(const Duration(milliseconds: 600));
    // Yırtıldı: koçan ve gövde ayrı.
    expect(tickets, findsNWidgets(_counterTickets + 4));
    expect(home.openedRoute, isNull);

    await _settle(tester);
    expect(home.openedRoute, '/kartyquiz');
    expect(home.openedThroughPortal, isTrue);
  });

  testWidgets('sahne sürerken başka oyun açılmaz', (tester) async {
    final home = await _pump(tester);
    await tester.tap(_currentNode());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byType(RevengeCardMark), warnIfMissed: false);
    await _settle(tester);
    expect(home.openedRoute, '/kartyquiz');
  });

  testWidgets('azaltılmış harekette sahne oynamaz, oyun düz açılır',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final home = await _pump(tester);

    await tester.tap(_currentNode());
    await tester.pump();
    expect(
      find.image(const AssetImage('assets/icons/ticket.png')),
      findsNWidgets(_counterTickets),
    );

    await _settle(tester);
    expect(home.openedRoute, '/kartyquiz');
    expect(home.openedThroughPortal, isFalse);
  });

  testWidgets('Rövanş bedelsiz: bilet uçmaz', (tester) async {
    await _pump(tester);
    await tester.tap(find.byType(RevengeCardMark));
    await tester.pump();
    expect(
      find.image(const AssetImage('assets/icons/ticket.png')),
      findsNWidgets(_counterTickets),
    );
  });

  testWidgets('Artikel adımı bilet harcar, oyunu ünitesiyle açar',
      (tester) async {
    final home = await _pump(tester, path: _path(articleCurrent: true));
    await tester.tap(_currentNode());
    await tester.pump();
    expect(home.articles.prepared, 1);
    expect(home.articles.configuredUnit, 1);
    expect(home.cards.prepared, 0);
    await _settle(tester);
    expect(home.user.spent, 1);
    expect(home.openedRoute, '/articlepractice');
    expect((home.openedArguments as ArticleStepArgs?)?.unit, 1);
  });

  testWidgets('ilk Rövanş açıklama kartıyla açılır, kapatılırsa açılmaz',
      (tester) async {
    debugStepIntroSeenOverride = false;
    addTearDown(() => debugStepIntroSeenOverride = true);
    final home = await _pump(tester);

    await tester.tap(find.byType(RevengeCardMark));
    await _settle(tester);
    expect(find.text('Hataların tekrarı'), findsOneWidget);
    expect(find.text('Yanlış bilinen kartlar toplanır'), findsOneWidget);
    expect(home.openedRoute, isNull);

    // Kart kapatılırsa oyun açılmaz.
    await tester.tapAt(const Offset(215, 80));
    await _settle(tester);
    expect(find.text('Hataların tekrarı'), findsNothing);
    expect(home.openedRoute, isNull);

    await tester.tap(find.byType(RevengeCardMark));
    await _settle(tester);
    await tester.tap(find.text('BAŞLA'));
    await _settle(tester);
    expect(home.openedRoute, '/kartyreview');
  });

  testWidgets('Rövanş durağı bilet harcamaz', (tester) async {
    final home = await _pump(tester);
    await tester.tap(find.byType(RevengeCardMark));
    await _settle(tester);
    expect(home.user.spent, 0);
    expect(home.openedRoute, '/kartyreview');
  });

  testWidgets('dönüşte duraklar tazelenir', (tester) async {
    final home = await _pump(tester);
    await tester.tap(find.byType(RevengeCardMark));
    await _settle(tester);
    home.user.stats = _stats(reviews: 0);
    await _closeGame(tester);
    expect(find.text('Hatan yok'), findsOneWidget);
  });

  testWidgets('görevler ana ekranla iner, oyundan dönüşte tazelenir',
      (tester) async {
    final home = await _pump(tester);
    // Görevler sekmesi ilk girişte de beklemesin.
    expect(home.quests.loads, 1);

    await tester.tap(find.byType(RevengeCardMark));
    await _settle(tester);
    await _closeGame(tester);
    expect(home.quests.loads, 2);
  });

  group('öne gelince', () {
    /// Ana ekranın dört isteği: patika, puan ve bilet, istatistik, görevler.
    List<int> fetches(_Home home) => [
          home.karty.pathFetches,
          home.user.scoreFetches,
          home.user.statsFetches,
          home.quests.loads,
        ];

    void resume(WidgetTester tester) =>
        (tester.state(find.byType(HomeScreen)) as WidgetsBindingObserver)
            .didChangeAppLifecycleState(AppLifecycleState.resumed);

    testWidgets('arka arkaya iki haber her isteği bir kez atar',
        (tester) async {
      final home = await _pump(tester);
      final before = fetches(home);
      // iOS öne gelişi iki kez bildirebiliyor (canlı kayıt, 14 Ara 2026).
      resume(tester);
      resume(tester);
      await _settle(tester);
      expect(fetches(home), [for (final n in before) n + 1]);
    });

    testWidgets('tazeleme bitince sonraki öne geliş yine tazeler',
        (tester) async {
      final home = await _pump(tester);
      final before = fetches(home);
      resume(tester);
      await _settle(tester);
      resume(tester);
      await _settle(tester);
      expect(fetches(home), [for (final n in before) n + 2]);
    });
  });

  testWidgets('aleve dokununca seri penceresi açılır', (tester) async {
    await _pump(tester);
    expect(find.byType(StreakDayCard), findsNothing);
    await tester.tap(find.byWidgetPredicate(
      (widget) => widget is QuestIcon && widget.questKey == 'streak_three',
    ));
    await _settle(tester);
    expect(find.byType(StreakDayCard), findsOneWidget);
  });

  group('oyundan dönüşte seri penceresi', () {
    testWidgets('günün ilk oyunundan sonra açılır', (tester) async {
      final home = await _pump(tester, played: false);
      await tester.tap(find.byType(RevengeCardMark));
      await _settle(tester);
      home.user.score = _score(played: true, streak: 4);
      await _closeGame(tester);
      expect(find.byType(StreakDayCard), findsOneWidget);
    });

    testWidgets('sonraki oyunlarda açılmaz', (tester) async {
      await _pump(tester, played: true);
      await tester.tap(find.byType(RevengeCardMark));
      await _settle(tester);
      await _closeGame(tester);
      expect(find.byType(StreakDayCard), findsNothing);
    });

    testWidgets('hiç cevap vermeden çıkınca açılmaz', (tester) async {
      await _pump(tester, played: false);
      await tester.tap(find.byType(RevengeCardMark));
      await _settle(tester);
      await _closeGame(tester);
      expect(find.byType(StreakDayCard), findsNothing);
    });

    testWidgets('kapanınca sıradaki ünitenin kutlaması gelir', (tester) async {
      final home = await _pump(tester, played: false);
      await tester.tap(find.byType(RevengeCardMark));
      await _settle(tester);
      home.user.score = _score(played: true, streak: 4);
      home.karty.response = _path(pendingUnlock: 2);
      await _closeGame(tester);
      expect(find.byType(StreakDayCard), findsOneWidget);
      expect(find.byType(KartyUnitUnlockScreen), findsNothing);
      // Kutlamadan önce ünite pencerenin arkasında açılmış görünmez.
      expect(find.textContaining('pekişince açılır'), findsOneWidget);

      Navigator.of(tester.element(find.byType(StreakDayCard))).pop();
      await _settle(tester);
      expect(find.byType(KartyUnitUnlockScreen), findsOneWidget);
    });
  });
}
