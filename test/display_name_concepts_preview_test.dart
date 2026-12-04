import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/User.dart';
import 'package:stelinda/models/responses/DailyActivityResponse.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ProfileLearningStatsResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/providers/ProfileLearningStatsProvider.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/screens/SignUpScreen.dart';
import 'package:stelinda/ui/screens/league_screen.dart';
import 'package:stelinda/ui/screens/profile_screen.dart';
import 'package:stelinda/ui/widgets/Buttons/app_button_style.dart';
import 'package:stelinda/ui/widgets/Buttons/app_icon_control_button.dart';
import 'package:stelinda/ui/widgets/Buttons/auth_back_button.dart';
import 'package:stelinda/ui/widgets/Buttons/auth_social_button.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/ProfileCard.dart';
import 'package:stelinda/ui/widgets/ProfilePhoto.dart';
import 'package:stelinda/ui/widgets/app_shape_style.dart';
import 'package:stelinda/ui/widgets/no_top_border_painter.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';

import 'helpers/preview_fonts.dart';

/// Taslak (4 Ara 2026): ad + soyad yerine tek "görünen ad" ve ligde seri.
/// `lib/`e dokunmaz; gerçek ekran çizilir, değişen parça üstüne konur.
/// `CONCEPTS_CAPTURE=true flutter test --update-goldens
///   --dart-define=STELINDA_DEV_TOOLS=false <bu dosya>` (yayın görünümü,
/// debug düğmeleri yok).
final _capture = Platform.environment['CONCEPTS_CAPTURE'] == 'true';

const _phone = Size(402, 874);

const _bg = Color(0xFF041227);
const _muted = Color(0xFF8FA0B5);
const _inputFill = Color(0xFF0C2244);
const _inputBorder = Color(0xFF163258);

Future<void> _setPhone(WidgetTester tester) async {
  tester.view.physicalSize = _phone * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  final capture = _capture;
  setUpAll(loadPreviewFonts);

  // ---------------------------------------------------------------- Kayıt --

  testWidgets('kayıt: bugün', (tester) async {
    await _setPhone(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SignUpScreen(),
    ));
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 300));
    debugDefaultTargetPlatformOverride = null;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/display_name_signup_today.png'));
  }, skip: !capture);

  testWidgets('kayıt: öneri', (tester) async {
    await _setPhone(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: _SignUpConcept(),
    ));
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 300));
    debugDefaultTargetPlatformOverride = null;
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/display_name_signup_concept.png'));
  }, skip: !capture);

  // --------------------------------------------------------------- Profil --

  for (final (name, mode) in [
    ('today', _ProfileMode.today),
    ('concept', _ProfileMode.concept),
    ('sheet', _ProfileMode.sheet),
  ]) {
    testWidgets('profil: $name', (tester) async {
      await _setPhone(tester);
      final cardRect = ValueNotifier<Rect?>(null);
      await tester.pumpWidget(_profileApp(
        user: mode == _ProfileMode.today ? _today : _concept,
        overlay: mode == _ProfileMode.today
            ? null
            : (context) => ValueListenableBuilder<Rect?>(
                  valueListenable: cardRect,
                  builder: (context, rect, _) => rect == null
                      ? const SizedBox.shrink()
                      : Stack(children: [
                          Positioned.fromRect(
                            rect: rect,
                            child: const _ProfileCardConcept(),
                          ),
                          if (mode == _ProfileMode.sheet) ..._nameSheet(),
                        ]),
                ),
      ));
      await tester.pump();
      await precachePreviewImages(tester);
      await tester.pump(const Duration(milliseconds: 400));
      cardRect.value = tester.getRect(find.byType(ProfileCard));
      await tester.pump();
      await precachePreviewImages(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/display_name_profile_$name.png'));
    }, skip: !capture);
  }

  // ------------------------------------------------------------------ Lig --

  for (final concept in [false, true]) {
    testWidgets('lig: ${concept ? 'öneri' : 'bugün'}', (tester) async {
      await _setPhone(tester);
      final rows = ValueNotifier<List<Rect>>(const []);
      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<UserService>(create: (_) => _LeagueUserService()),
          Provider<LocalFileService>(create: (_) => LocalFileService()),
          ChangeNotifierProvider<UserProvider>(create: (_) => UserProvider()),
          ChangeNotifierProvider<ScoreWithLivesProvider>(
              create: (_) => ScoreWithLivesProvider()),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const LeagueScreen(),
          builder: (context, child) => Stack(children: [
            child!,
            if (concept)
              ValueListenableBuilder<List<Rect>>(
                valueListenable: rows,
                builder: (context, rects, _) => Material(
                  type: MaterialType.transparency,
                  child: Stack(children: [
                  for (final (i, rect) in rects.indexed)
                    if (i < _people.length)
                      Positioned.fromRect(
                        rect: rect,
                        child: _LeagueRowConcept(
                          scale: _phone.width / 750,
                          person: _people[i],
                        ),
                      ),
                  ]),
                ),
              ),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      await precachePreviewImages(tester);
      rows.value = find
          .byWidgetPredicate(
              (w) => w.runtimeType.toString() == '_LeaderboardRow')
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)))
          .toList();

      await tester.pump();
      expect(tester.takeException(), isNull);
      await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'goldens/display_name_league_${concept ? 'concept' : 'today'}.png'));
    }, skip: !capture);
  }
}

// ======================================================== Kayıt taslağı ====

/// Kayıt ekranı, ad ve soyadın yerine tek alanla. Ölçüler `SignUpScreen`'in
/// aynısı; not satırı kadar (50 birim) aşağısı kayar.
class _SignUpConcept extends StatelessWidget {
  const _SignUpConcept();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: LayoutBuilder(builder: (context, constraints) {
        final s = constraints.maxWidth / 750;
        const shift = 50.0;
        Widget field(String hint) =>
            _Field(scale: s, width: 686 * s, hint: hint);
        return Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            top: 140 * s,
            child: SizedBox(
              height: AppIconControlButton.outerHeightForScale(s),
              child: Stack(alignment: Alignment.center, children: [
                Positioned(
                  left: 20 * s,
                  child: AuthBackButton(scale: s, onPressed: () {}),
                ),
                Text(
                  context.l10n.authCreateProfile,
                  style: TextStyle(
                    color: const Color(0xFFE9EEF5),
                    fontSize: 45 * s,
                    fontWeight: AppTypography.heading,
                    fontFamily: AppTypography.displayFamily,
                  ),
                ),
              ]),
            ),
          ),
          Positioned(left: 32 * s, top: 300 * s, child: field('Adın')),
          Positioned(
            left: 44 * s,
            top: 428 * s,
            child: Text(
              'Ligde bu ad görünür, profilden değiştirilebilir.',
              style: TextStyle(
                color: _muted,
                fontSize: 24 * s,
                fontWeight: AppTypography.caption,
                fontFamily: AppTypography.family,
              ),
            ),
          ),
          Positioned(
              left: 32 * s,
              top: (430 + shift) * s,
              child: field(context.l10n.authEmailHint)),
          Positioned(
              left: 32 * s,
              top: (560 + shift) * s,
              child: field(context.l10n.authPasswordHint)),
          Positioned(
            left: 32 * s,
            top: (706 + shift) * s,
            child: DepthPressableButton(
              width: 686 * s,
              height: 96 * s,
              radius: 26 * s,
              shadowOffset: 10 * s,
              backgroundColor: const Color(0xFF98DE25),
              shadowColor: const Color(0xFF6EA51C),
              fontSize: 28 * s,
              onPressed: () {},
              child: Text(
                context.l10n.authSignUp,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28 * s,
                  fontWeight: AppTypography.action,
                  fontFamily: AppTypography.family,
                ),
              ),
            ),
          ),
          Positioned(
            left: 106 * s,
            top: (940 + shift) * s,
            child: SizedBox(
              width: 508 * s,
              child: Row(children: [
                Expanded(child: _line(s)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24 * s),
                  child: Text(
                    context.l10n.authOr,
                    style: TextStyle(
                      color: _muted,
                      fontSize: 26 * s,
                      fontWeight: AppTypography.caption,
                      fontFamily: AppTypography.family,
                    ),
                  ),
                ),
                Expanded(child: _line(s)),
              ]),
            ),
          ),
          for (final (i, provider) in shownSocialProviders.indexed)
            Positioned(
              left: 32 * s,
              top: (1030 + shift + i * kSocialButtonStep) * s,
              child: AuthSocialButton(
                provider: provider,
                label: provider == AuthSocialProvider.apple
                    ? context.l10n.authContinueApple
                    : context.l10n.authContinueGoogle,
                width: 686 * s,
                height: 96 * s,
                radius: 26 * s,
                depth: 10 * s,
                fontSize: kSocialButtonFont * s,
                enabled: true,
                isLoading: false,
                onPressed: () {},
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: 1460 * s,
            child: Text.rich(
              textAlign: TextAlign.center,
              TextSpan(
                text: context.l10n.authHaveAccount,
                style: TextStyle(
                  fontSize: 30 * s,
                  fontWeight: AppTypography.body,
                  color: _muted,
                  fontFamily: AppTypography.family,
                ),
                children: [
                  TextSpan(
                    text: context.l10n.authSignIn,
                    style: TextStyle(
                      fontSize: 30 * s,
                      fontWeight: AppTypography.action,
                      color: const Color(0xFF1CB1F5),
                      fontFamily: AppTypography.family,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _line(double s) => Container(
        height: 5 * s,
        decoration: BoxDecoration(
          color: const Color(0xFF0B2143),
          borderRadius: BorderRadius.circular(4 * s),
        ),
      );
}

/// Kayıt alanı (`_SignUpInput` görünüşü). [value] verilirse yazılmış hâl ve
/// imleç; [counter] sağda soluk.
class _Field extends StatelessWidget {
  const _Field({
    required this.scale,
    required this.width,
    required this.hint,
    this.value,
    this.counter,
  });

  final double scale;
  final double width;
  final String hint;
  final String? value;
  final String? counter;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final style = TextStyle(
      color: value == null ? _muted : Colors.white,
      fontSize: 30 * s,
      fontWeight: AppTypography.body,
      fontFamily: AppTypography.family,
    );
    return Container(
      width: width,
      height: 112 * s,
      decoration: BoxDecoration(
        color: _inputFill,
        borderRadius: BorderRadius.circular(26 * s),
        border: Border.all(
          color: value == null ? _inputBorder : const Color(0xFF1CB1F5),
          width: 3.5 * s,
        ),
      ),
      padding: EdgeInsets.symmetric(horizontal: 43 * s),
      child: Row(children: [
        Text(value ?? hint, style: style),
        if (value != null)
          Container(
            margin: EdgeInsets.only(left: 3 * s),
            width: 3.5 * s,
            height: 40 * s,
            color: const Color(0xFF1CB1F5),
          ),
        const Spacer(),
        if (counter != null)
          Text(
            counter!,
            style: TextStyle(
              color: _muted,
              fontSize: 24 * s,
              fontWeight: AppTypography.caption,
              fontFamily: AppTypography.family,
            ),
          ),
      ]),
    );
  }
}

// ======================================================= Profil taslağı ====

enum _ProfileMode { today, concept, sheet }

final _today = User(
  userId: 'preview',
  firstName: 'Deniz',
  lastName: 'Yılmaz',
  displayName: 'Deniz Yılmaz',
  profilePhotoUrl: null,
  userNickname: 'denizyilmaz48213',
  userName: 'preview',
  userRank: 3,
);

final _concept = User(
  userId: 'preview',
  firstName: 'Deniz',
  lastName: '',
  displayName: 'Deniz',
  profilePhotoUrl: null,
  userNickname: 'deniz48213',
  userName: 'preview',
  userRank: 3,
);

final _score = ScoreWithLivesResponse(
  score: 107,
  experience: 107,
  lives: 15,
  maxLives: 15,
);

class _ProfileUserService extends Fake implements UserService {
  @override
  Future<ApiResponse<DailyActivityResponse>?> recordDailyActivity() async =>
      null;
  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
          BuildContext context) async =>
      ApiResponse(data: _score);
}

class _Learning extends ProfileLearningStatsProvider {
  _Learning() {
    applyPreviewStats(ProfileLearningStatsResponse.fromJson({
      'encounteredWordCount': 24,
      'learnedWordCount': 20,
      'learnedArticleCount': 12,
      'reviewPendingCount': 6,
      'currentStreak': 7,
      'longestStreak': 7,
      'freezeCount': 1,
      'totalCorrectAnswers': 128,
      'totalArticleCorrectAnswers': 54,
      'week': List.generate(7, (i) => {
            'date': DateTime(2026, 11, 30 + i).toIso8601String(),
            'active': i < 4,
            'frozen': false,
          }),
    }));
  }
  @override
  Future<bool> load(BuildContext context) async => true;
}

Widget _profileApp({required User user, WidgetBuilder? overlay}) =>
    MultiProvider(
      providers: [
        Provider<UserService>(create: (_) => _ProfileUserService()),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        ChangeNotifierProvider(create: (_) => UserProvider()..setUser(user)),
        ChangeNotifierProvider(
            create: (_) => ScoreWithLivesProvider()..setScoreWithLives(_score)),
        ChangeNotifierProvider<ProfileLearningStatsProvider>(
            create: (_) => _Learning()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: const ProfileScreen(),
        builder: (context, child) => Stack(children: [
          child!,
          if (overlay != null)
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: Builder(builder: overlay),
              ),
            ),
        ]),
      ),
    );

/// `ProfileCard`'ın aynısı; adın yanında düzenleme düğmesi (fotoğraftaki
/// kamera düğmesinin malzemesi ve boyu).
class _ProfileCardConcept extends StatelessWidget {
  const _ProfileCardConcept();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    final scale = MediaQuery.sizeOf(context).width / 750;
    final radius = AppShapeStyle.cardRadius(38 * scale);
    final depth = AppShapeStyle.cardDepth(9 * scale);
    return Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: depth,
        bottom: 0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF0B2143),
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        bottom: depth,
        child: Container(
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Stack(alignment: Alignment.topCenter, children: [
            Positioned(
              top: 30 * scale,
              right: 38 * scale,
              child: AppIconControlButton(
                scale: scale,
                label: 'Ayarlar',
                onPressed: () {},
                child: Icon(Icons.settings,
                    color: Colors.white, size: 47 * scale),
              ),
            ),
            Positioned(
              top: 46 * scale,
              child: ProfilePhotoWidget(
                width: 157 * scale,
                height: 162 * scale,
                borderRadius: 28 * scale,
              ),
            ),
            Positioned(
              top: 237 * scale,
              left: 20 * scale,
              right: 20 * scale,
              child: Column(children: [
                Text(
                  '@${user?.userNickname ?? ''}',
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: AppTypography.family,
                    fontSize: 25 * scale,
                    fontWeight: AppTypography.caption,
                    height: 1.1,
                  ),
                ),
                SizedBox(height: 12 * scale),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  // Düğmenin eni kadar sol pay: ad kartın ortasında kalsın.
                  SizedBox(width: 62 * scale),
                  Text(
                    user?.displayName ?? '',
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: AppTypography.displayFamily,
                      fontSize: 38 * scale,
                      fontWeight: AppTypography.heading,
                      height: 1,
                    ),
                  ),
                  SizedBox(width: 14 * scale),
                  _EditChip(scale: scale),
                ]),
              ]),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: NoTopBorderPainter(
                    color: const Color(0xFF0B2143),
                    strokeWidth: AppShapeStyle.outline(2 * scale),
                    radius: radius,
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

/// Fotoğraftaki kamera düğmesinin kardeşi: accent mavi, beyaz kalem.
class _EditChip extends StatelessWidget {
  const _EditChip({required this.scale});

  final double scale;

  @override
  Widget build(BuildContext context) {
    final badge = 48 * scale;
    final depth = badge * 0.14;
    return DepthPressableButton(
      width: badge,
      height: badge - depth,
      radius: badge * 0.3,
      shadowOffset: depth,
      backgroundColor: const Color(0xFF1CB1F5),
      shadowColor: const Color(0xFF1B84B5),
      fontSize: badge * 0.4,
      onPressed: () {},
      child: Icon(Icons.edit_rounded, size: badge * 0.5, color: Colors.white),
    );
  }
}

/// Ad penceresi: ayarlar penceresinin kalıbı, klavyenin üstünde.
List<Widget> _nameSheet() => [
      Positioned.fill(
        child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Builder(builder: (context) {
          final s = MediaQuery.sizeOf(context).width / 750;
          final radius = Radius.circular(56 * s);
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0B2143),
                borderRadius: BorderRadius.vertical(top: radius),
              ),
              padding: EdgeInsets.only(top: 10 * s),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.vertical(top: radius),
                ),
                padding: EdgeInsets.fromLTRB(40 * s, 22 * s, 40 * s, 36 * s),
                child: Column(children: [
                  Container(
                    width: 96 * s,
                    height: 10 * s,
                    decoration: BoxDecoration(
                      color: const Color(0xFF163258),
                      borderRadius: BorderRadius.circular(5 * s),
                    ),
                  ),
                  SizedBox(height: 34 * s),
                  Text(
                    'Adın',
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: AppTypography.displayFamily,
                      fontSize: 46 * s,
                      fontWeight: AppTypography.heading,
                      height: 1,
                    ),
                  ),
                  SizedBox(height: 34 * s),
                  _Field(
                    scale: s,
                    width: 670 * s,
                    hint: 'Adın',
                    value: 'Deniz',
                    counter: '5/20',
                  ),
                  SizedBox(height: 16 * s),
                  Text(
                    'Ligde bu ad görünür.',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 24 * s,
                      fontWeight: AppTypography.caption,
                      fontFamily: AppTypography.family,
                    ),
                  ),
                  SizedBox(height: 32 * s),
                  DepthPressableButton(
                    width: 670 * s,
                    height: 96 * s,
                    radius: 26 * s,
                    shadowOffset: 10 * s,
                    backgroundColor: const Color(0xFF93D334),
                    shadowColor: const Color(0xFF628C22),
                    fontSize: 28 * s,
                    onPressed: () {},
                    child: Text(
                      'KAYDET',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28 * s,
                        fontWeight: AppTypography.action,
                        fontFamily: AppTypography.family,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            const _Keyboard(),
          ]);
        }),
      ),
    ];

/// iPhone klavyesinin yeri (291 + öneri şeridi + alt boşluk): pencere
/// gerçekte bunun üstünde durur.
class _Keyboard extends StatelessWidget {
  const _Keyboard();

  @override
  Widget build(BuildContext context) {
    const rows = ['qwertyuıopğü', 'asdfghjklşi', 'zxcvbnmöç'];
    return Container(
      height: 336,
      width: double.infinity,
      color: const Color(0xFF2B2E36),
      padding: const EdgeInsets.fromLTRB(3, 50, 3, 0),
      child: Column(children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final ch in row.split(''))
                  Container(
                    width: 27.5,
                    height: 42,
                    margin: const EdgeInsets.symmetric(horizontal: 2.2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF6B6E76),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(ch,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontFamily: AppTypography.family,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
        Container(
          width: 200,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFF6B6E76),
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      ]),
    );
  }
}

// ========================================================== Lig taslağı ====

class _Person {
  const _Person(this.today, this.name, this.points, this.streak,
      {this.me = false});

  final String today;
  final String name;
  final int points;
  final int? streak;
  final bool me;
}

const _people = [
  _Person('Şevval Tokluoğlu', 'Şevval', 1184, 34),
  _Person('Mert Demir', 'Mert', 1162, 12),
  _Person('Deniz Yılmaz', 'Deniz', 1140, 7, me: true),
  _Person('Ayşe Kaya', 'Ayşe K.', 1095, null),
  _Person('Can Öztürk', 'kuzgun', 1046, 128),
];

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
        progressRatio: 240 / 325,
        seasonKey: 202612,
        seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
        seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
        leaderboardRank: 3,
        leagueUserCount: _people.length,
        leaderboard: [
          for (final (i, p) in _people.indexed)
            LeagueLeaderboardEntry(
              rank: i + 1,
              userId: p.me ? 'me' : 'u$i',
              displayName: p.today,
              points: p.points,
              isCurrentUser: p.me,
            ),
        ],
      ),
    );
    Provider.of<ScoreWithLivesProvider>(context, listen: false)
        .setScoreWithLives(data);
    return ApiResponse(data: data);
  }
}

/// `_LeaderboardRow`'un aynısı; adın altında seri (yalnız süren seride).
class _LeagueRowConcept extends StatelessWidget {
  const _LeagueRowConcept({required this.scale, required this.person});

  final double scale;
  final _Person person;

  @override
  Widget build(BuildContext context) {
    final rank = _people.indexOf(person) + 1;
    final totalHeight = 131 * scale;
    final depth = AppShapeStyle.cardDepth(7 * scale);
    final legacyRadius = AppShapeStyle.cardRadius(26 * scale);
    final content = Padding(
      padding: EdgeInsets.only(left: 6 * scale, right: 36 * scale),
      child: Row(children: [
        SizedBox(
          width: 52 * scale,
          child: Text(
            '$rank',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: rank == 1 ? const Color(0xFFFFB020) : Colors.white,
              fontSize: 44 * scale,
              fontWeight: AppTypography.number,
              fontFamily: AppTypography.family,
            ),
          ),
        ),
        SizedBox(width: 22 * scale),
        _Avatar(scale: scale, name: person.name),
        SizedBox(width: 32 * scale),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 39 * scale,
                  fontWeight: AppTypography.label,
                  fontFamily: AppTypography.family,
                  height: 1.15,
                ),
              ),
              if (person.streak != null) ...[
                SizedBox(height: 4 * scale),
                Row(children: [
                  QuestIcon(questKey: 'streak_three', size: 30 * scale),
                  SizedBox(width: 6 * scale),
                  Text(
                    '${person.streak} gün',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 26 * scale,
                      fontWeight: AppTypography.caption,
                      fontFamily: AppTypography.family,
                      height: 1.15,
                    ),
                  ),
                ]),
              ],
            ],
          ),
        ),
        SizedBox(width: 12 * scale),
        Text(
          context.l10n.leagueEntryPoints(person.points),
          style: TextStyle(
            color: _muted,
            fontSize: 30 * scale,
            fontWeight: AppTypography.number,
            fontFamily: AppTypography.family,
          ),
        ),
      ]),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final geometry = AppButtonStyle.resolve(
        width: constraints.maxWidth,
        totalHeight: totalHeight,
        legacyRadius: legacyRadius,
        legacyDepth: depth,
        roundedDepthOverride: depth,
      );
      final radius = BorderRadius.circular(geometry.radius);
      final face = person.me ? const Color(0xFF163258) : const Color(0xFF0C2244);
      final base = person.me ? const Color(0xFF0B2143) : const Color(0xFF07182F);
      return Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: geometry.depth,
          height: geometry.faceHeight,
          child: DecoratedBox(
              decoration: BoxDecoration(color: base, borderRadius: radius)),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: geometry.faceHeight,
          child: Container(
            decoration: BoxDecoration(color: face, borderRadius: radius),
            foregroundDecoration: null,
            child: person.me
                ? CustomPaint(
                    foregroundPainter: NoTopBorderPainter(
                      color: const Color(0xFF0B2143),
                      strokeWidth: AppShapeStyle.outline(2 * scale),
                      radius: geometry.radius,
                    ),
                    child: content,
                  )
                : content,
          ),
        ),
      ]);
    });
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.scale, required this.name});

  final double scale;
  final String name;

  @override
  Widget build(BuildContext context) {
    final parts = name.split(' ').where((p) => p.isNotEmpty).take(2);
    return Container(
      width: 84 * scale,
      height: 84 * scale,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE3EAF1),
        borderRadius: BorderRadius.circular(20 * scale),
      ),
      child: Text(
        parts.map((p) => p[0].toUpperCase()).join(),
        style: TextStyle(
          color: const Color(0xFF35424E),
          fontSize: 28 * scale,
          fontWeight: AppTypography.label,
          fontFamily: AppTypography.family,
        ),
      ),
    );
  }
}
