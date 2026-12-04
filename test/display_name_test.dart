import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/User.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/display_name_rules.dart';
import 'package:stelinda/ui/screens/league_screen.dart';
import 'package:stelinda/ui/widgets/ProfileCard.dart';
import 'package:stelinda/ui/widgets/display_name_sheet.dart';

import 'helpers/preview_fonts.dart';

/// Görünen ad (4 Ara 2026): tek alan, profildeki kalemle değişir; ligde
/// yalnız bu ad ve süren seri görünür.
void main() {
  // Gerçek yazı tipi: test yazı tipinde (her harf kare) satırlar taşıyor.
  setUpAll(loadPreviewFonts);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('kural sunucudakiyle aynı: 2–20 karakter, harf/rakam/boşluk',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));

    String? problem(String name) => DisplayNameRules.problem(context, name);
    expect(problem('Deniz'), isNull);
    expect(problem('Şevval'), isNull);
    expect(problem('Ayşe K.'), isNull);
    expect(problem('kuzgun_42'), isNull);
    expect(problem('Arbën'), isNull);
    expect(problem('   '), 'Adını yazmalısın.');
    expect(problem('D'), 'Adın en az 2 karakter olmalı.');
    expect(problem('Ali😀'), 'Adında yalnız harf, rakam ve boşluk olabilir.');
    expect(problem('--'), 'Adında yalnız harf, rakam ve boşluk olabilir.');
    expect(problem('a' * 21), 'Adında yalnız harf, rakam ve boşluk olabilir.');
    expect(DisplayNameRules.clean('  Ada   Su '), 'Ada Su');
  });

  Future<List<String>> openSheet(WidgetTester tester,
      {String initial = 'Deniz',
      Future<void> Function(String)? save}) async {
    final saved = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => DisplayNameSheet(
                initial: initial,
                save: save ??
                    (name) async {
                      saved.add(name);
                    },
              ),
            ),
            child: const Text('aç'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('pencere adla açılır, sadeleşmiş adı kaydeder ve kapanır',
      (tester) async {
    final saved = await openSheet(tester);
    expect(find.text('Adın'), findsWidgets, reason: 'başlık (ve alanın ipucu)');
    expect(find.text('5/20'), findsOneWidget);
    expect(find.text('Ad, ligde yazıldığı şekliyle görünür.'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('display-name-field')), '  Deniz   Su ');
    await tester.tap(find.text('KAYDET'));
    await tester.pumpAndSettle();
    expect(saved, ['Deniz Su']);
    expect(find.text('KAYDET'), findsNothing, reason: 'pencere kapandı');
  });

  testWidgets('kurala uymayan ad gönderilmez, uyarı notun yerine çıkar',
      (tester) async {
    final saved = await openSheet(tester);
    await tester.enterText(
        find.byKey(const ValueKey('display-name-field')), 'D');
    await tester.tap(find.text('KAYDET'));
    await tester.pump();
    expect(saved, isEmpty);
    expect(find.text('Adın en az 2 karakter olmalı.'), findsOneWidget);
    expect(find.text('Ad, ligde yazıldığı şekliyle görünür.'), findsNothing);

    // Yazınca uyarı kalkar.
    await tester.enterText(
        find.byKey(const ValueKey('display-name-field')), 'De');
    await tester.pump();
    expect(find.text('Ad, ligde yazıldığı şekliyle görünür.'), findsOneWidget);
  });

  testWidgets('ad değişmediyse istek gitmez, pencere kapanır', (tester) async {
    final saved = await openSheet(tester);
    await tester.tap(find.text('KAYDET'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.text('KAYDET'), findsNothing);
  });

  testWidgets('sunucu reddederse ya da ulaşılamazsa pencere açık kalır',
      (tester) async {
    Object failure = const DisplayNameRejected();
    await openSheet(tester, save: (_) async => throw failure);
    final field = find.byKey(const ValueKey('display-name-field'));

    await tester.enterText(field, 'Mert');
    await tester.tap(find.text('KAYDET'));
    await tester.pumpAndSettle();
    expect(find.text('Adında yalnız harf, rakam ve boşluk olabilir.'),
        findsOneWidget);

    failure = DioError(requestOptions: RequestOptions(path: 'x'));
    await tester.enterText(field, 'Mert K');
    await tester.tap(find.text('KAYDET'));
    await tester.pumpAndSettle();
    expect(find.text('Ad kaydedilemedi. Tekrar dene.'), findsOneWidget);
    expect(find.text('KAYDET'), findsOneWidget);
  });

  testWidgets('profildeki kalem pencereyi açar; kaydedilen ad kartta görünür',
      (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final users = _NameUserService();
    final userProvider = UserProvider()
      ..setUser(User(
        userId: 'me',
        firstName: 'Deniz',
        lastName: 'Yılmaz',
        displayName: 'Deniz Yılmaz',
        profilePhotoUrl: null,
        userNickname: 'deniz48213',
        userName: 'me',
        userRank: 1,
      ));
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<UserService>.value(value: users),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        ChangeNotifierProvider.value(value: userProvider),
        ChangeNotifierProvider(create: (_) => ScoreWithLivesProvider()),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ProfileCard(color: Color(0xFF041227)),
          ),
        ),
      ),
    ));
    expect(find.text('Deniz Yılmaz'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('profile-name-edit')));
    await tester.pumpAndSettle();
    expect(find.text('12/20'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('display-name-field')), 'Deniz');
    await tester.tap(find.text('KAYDET'));
    await tester.pumpAndSettle();

    expect(users.updates, ['Deniz']);
    expect(userProvider.user!.displayName, 'Deniz');
    expect(userProvider.user!.lastName, '', reason: 'soyad tutulmaz');
    expect(find.text('Deniz'), findsOneWidget);
    expect(find.text('KAYDET'), findsNothing);
  });

  testWidgets('ligde yalnız süren seri adın altında yazar', (tester) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<UserService>(create: (_) => _LeagueUserService()),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
        ChangeNotifierProvider(create: (_) => ScoreWithLivesProvider()),
      ],
      child: const MaterialApp(home: LeagueScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('league-streak-u1')), findsOneWidget);
    expect(find.text('34 gün'), findsOneWidget);
    expect(find.byKey(const ValueKey('league-streak-u2')), findsNothing,
        reason: 'serisi sürmeyen kişide seri satırı yok');
    expect(find.text('Ayşe K.'), findsOneWidget);
  });
}

class _NameUserService extends UserService {
  _NameUserService() : super(Dio());

  final updates = <String>[];

  @override
  Future<String> updateDisplayName(String name) async {
    updates.add(name);
    return name;
  }
}

class _LeagueUserService extends UserService {
  _LeagueUserService() : super(Dio());

  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
      BuildContext context) async {
    final data = ScoreWithLivesResponse(
      score: 1140,
      experience: 1140,
      lives: 4,
      maxLives: 5,
      league: LeagueProgressResponse(
        leagueKey: 'saturn',
        leagueName: 'Satürn',
        rank: 7,
        points: 1140,
        minPoints: 900,
        maxPoints: 1225,
        pointsToNextLeague: 85,
        progressRatio: .7,
        seasonKey: 202612,
        seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
        seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
        leaderboardRank: 3,
        leagueUserCount: 3,
        leaderboard: [
          LeagueLeaderboardEntry(
              rank: 1,
              userId: 'u1',
              displayName: 'Şevval',
              points: 1184,
              isCurrentUser: false,
              streakDays: 34),
          LeagueLeaderboardEntry(
              rank: 2,
              userId: 'u2',
              displayName: 'Ayşe K.',
              points: 1162,
              isCurrentUser: false),
          LeagueLeaderboardEntry(
              rank: 3,
              userId: 'me',
              displayName: 'Deniz',
              points: 1140,
              isCurrentUser: true,
              streakDays: 7),
        ],
      ),
    );
    Provider.of<ScoreWithLivesProvider>(context, listen: false)
        .setScoreWithLives(data);
    return ApiResponse(data: data);
  }
}
