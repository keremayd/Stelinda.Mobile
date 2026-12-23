import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/ui/screens/league_screen.dart';

// Lig ekranı açılınca rozet şeridi kullanıcının kendi ligini ortalar;
// veri ekran açıldıktan sonra gelse de (kullanıcı, 16 Ara 2026: "hangi ligte
// olursa olsun en baştaki ligi öne getiriyor").

ScoreWithLivesResponse _score(int rank, String key, String name) =>
    ScoreWithLivesResponse(
      score: 0,
      experience: 0,
      lives: 5,
      maxLives: 5,
      league: LeagueProgressResponse(
        leagueKey: key,
        leagueName: name,
        rank: rank,
        points: 700,
        minPoints: 625,
        maxPoints: 900,
        pointsToNextLeague: 200,
        progressRatio: 0.3,
        seasonKey: 202612,
        seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
        seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
        leaderboardRank: 1,
        leagueUserCount: 1,
        leaderboard: [
          LeagueLeaderboardEntry(
              rank: 1,
              userId: 'me',
              displayName: 'Deneme',
              points: 700,
              isCurrentUser: true),
        ],
      ),
    );

/// Sunucu cevabı gecikmeli gelir: ekran önce verisiz (ya da eldeki veriyle)
/// çizilir, tazeleme sürerken yeniden kurulur.
class _SlowUserService extends UserService {
  _SlowUserService(this.response) : super(Dio());

  final ScoreWithLivesResponse response;

  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
      BuildContext context) async {
    final provider =
        Provider.of<ScoreWithLivesProvider>(context, listen: false);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    provider.setScoreWithLives(response);
    return ApiResponse(data: response);
  }
}

Future<void> _pumpLeague(
  WidgetTester tester, {
  required ScoreWithLivesResponse response,
  ScoreWithLivesResponse? cached,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 932));
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final scores = ScoreWithLivesProvider();
  if (cached != null) scores.setScoreWithLives(cached);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<UserService>(create: (_) => _SlowUserService(response)),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        ChangeNotifierProvider<UserProvider>(create: (_) => UserProvider()),
        ChangeNotifierProvider<ScoreWithLivesProvider>.value(value: scores),
      ],
      child: const MaterialApp(home: LeagueScreen()),
    ),
  );
  await tester.pumpAndSettle();
  // Sunucu cevabı (bekleyen zamanlayıcı kare istemediği için pumpAndSettle
  // onu beklemez).
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
}

double _centeredPage(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

void main() {
  testWidgets('veri eldeyse kendi ligi ortada açılır', (tester) async {
    final uranus = _score(6, 'uranus', 'Uranüs');
    await _pumpLeague(tester, response: uranus, cached: uranus);

    expect(_centeredPage(tester), 5);
    expect(find.text('Uranüs Ligi'), findsOneWidget);
  });

  testWidgets('veri ekran açıldıktan sonra gelirse kendi ligine geçer',
      (tester) async {
    await _pumpLeague(tester, response: _score(6, 'uranus', 'Uranüs'));

    expect(_centeredPage(tester), 5);
    expect(find.text('Uranüs Ligi'), findsOneWidget);
  });

  testWidgets('lig atlanınca şerit yeni lige geçer', (tester) async {
    await _pumpLeague(
      tester,
      cached: _score(5, 'mars', 'Mars'),
      response: _score(6, 'uranus', 'Uranüs'),
    );

    expect(_centeredPage(tester), 5);
    expect(find.text('Uranüs Ligi'), findsOneWidget);
  });

  testWidgets('aynı ligle gelen tazeleme gezilen ligi bozmaz', (tester) async {
    final uranus = _score(6, 'uranus', 'Uranüs');
    await _pumpLeague(tester, response: uranus, cached: uranus);

    // Bir lig sağa gez (Satürn).
    await tester.drag(find.byType(PageView), const Offset(-90, 0));
    await tester.pumpAndSettle();
    expect(_centeredPage(tester), 6);

    // Uygulama öne gelince ekran tazelenir; lig aynı.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(_centeredPage(tester), 6);
    expect(find.text('Satürn Ligi'), findsOneWidget);
  });
}
