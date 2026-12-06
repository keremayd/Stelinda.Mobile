import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/Karty.dart';
import 'package:stelinda/models/karty_path.dart';
import 'package:stelinda/models/karty_session.dart';
import 'package:stelinda/models/responses/GetKartyByScoreResponse.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/models/responses/UpdateScoreResponse.dart';
import 'package:stelinda/providers/KartyProvider.dart';
import 'package:stelinda/providers/ProfileLearningStatsProvider.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/services/GameFeedbackService.dart';
import 'package:stelinda/services/KartyService.dart';
import 'package:stelinda/services/PronunciationService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/screens/karty_quiz_screen.dart';
import 'package:stelinda/ui/widgets/Buttons/app_icon_control_button.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/Buttons/secondary_action_button.dart';
import 'package:stelinda/ui/widgets/app_shape_style.dart';
import 'package:stelinda/ui/widgets/karty_control_glyphs.dart';
import 'package:stelinda/ui/widgets/no_top_border_painter.dart';
import 'package:stelinda/ui/widgets/points_star_icon.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';

import 'helpers/preview_fonts.dart';
import 'helpers/silent_game_feedback.dart';

/// Taslak (6 Ara 2026, kullanıcı: "duraklatma penceresi yerleşim ve tasarım
/// anlamında zayıf"). `lib/`e dokunmaz: gerçek oyun ekranı çizilir, öneri
/// üstüne konur (başlık şeridi gerçekte de pencerenin üstünde kalır).
///
///   CONCEPTS_CAPTURE=true flutter test --update-goldens
///     --dart-define=STELINDA_DEV_TOOLS=false test/pause_menu_concepts_preview_test.dart
final _capture = Platform.environment['CONCEPTS_CAPTURE'] == 'true';

const _phone = Size(402, 874);
const _safeTop = 62.0;
const _safeBottom = 34.0;
const _s = 402 / 750;

const _bg = Color(0xFF041227);
const _panel = Color(0xFF0B2143);
const _tile = Color(0xFF0C2244);
const _accent = Color(0xFF1CB1F5);
const _accentDepth = Color(0xFF1B84B5);
const _muted = Color(0xFF8FA0B5);

String _path(String word) => '${Directory.current.path}'
    '/test/fixtures/karty_words/$word.png';

class _FixtureFile implements File {
  _FixtureFile(this.path, this._bytes);

  @override
  final String path;
  final Uint8List _bytes;

  @override
  Future<int> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _FixtureFiles extends IOOverrides {
  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.contains('karty_words/')
        ? _FixtureFile(path, file.readAsBytesSync())
        : file;
  }
}

class _Cards extends KartyProvider {
  _Cards(this.card);
  final Karty card;
  @override
  bool get isLoaded => true;
  @override
  List<Karty> get cards => [card];
  @override
  void reset() {}
  @override
  Future<bool> loadKarty(BuildContext context,
          {bool reviewMode = false}) async =>
      true;
}

class _Audio extends Fake implements PronunciationService {
  @override
  final isMuted = ValueNotifier(false);
  @override
  final isSpeaking = ValueNotifier(false);
  @override
  Future<void> play(String? url) async {}
  @override
  Future<void> stop() async {}
}

class _Scores extends UserService {
  _Scores() : super(Dio());
  final _never = Completer<ApiResponse<UpdateScoreResponse>>();
  @override
  Future<ApiResponse<UpdateScoreResponse>> updateScoreById(int point,
          {int? kartyId, bool boostActive = false, bool reinforce = false}) =>
      _never.future;
}

final _card = Karty(
  kartyId: 1,
  kartyUrl: _path('stuhl'),
  correctText: 'Stuhl',
  article: 'der',
  audioUrl: 'ses',
  mode: KartyCardMode.pickImage,
  options: [
    for (final (i, word) in ['lampe', 'stuhl', 'koffer', 'tasche'].indexed)
      KartyOption(
        kartyId: word == 'stuhl' ? 1 : 10 + i,
        imagePath: _path(word),
      ),
  ],
);

/// Taslaktaki örnek oyun: Ünite 1'in 2. destesi, sekiz cevabın altısı doğru.
const _session = KartySessionArgs(
  unit: KartyUnit(
    number: 1,
    title: 'İlk kelimeler',
    state: KartyUnitState.current,
    wordCount: 24,
  ),
  deck: 2,
);
const _tagline = 'Ünite 1 · Deste 2';
const _title = 'Duraklatıldı';

Widget _titleText({TextAlign align = TextAlign.center, double size = 50}) =>
    Text(
      _title,
      textAlign: align,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * _s,
        fontWeight: AppTypography.heading,
        fontFamily: AppTypography.displayFamily,
        height: 1.05,
      ),
    );

Widget _taglineText({TextAlign align = TextAlign.center}) => Text(
      _tagline,
      textAlign: align,
      style: TextStyle(
        color: _accent,
        fontSize: 27 * _s,
        fontWeight: AppTypography.label,
        fontFamily: AppTypography.family,
        height: 1.2,
      ),
    );

/// Bu oyunun sayıları; oturum özetindeki satırın hücreleri.
Widget _cells() {
  Widget cell(Widget icon, String value, String label) => Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 48 * _s, child: Center(child: icon)),
            SizedBox(height: 12 * _s),
            Text(
              value,
              style: TextStyle(
                color: Colors.white,
                fontFamily: AppTypography.family,
                fontSize: 34 * _s,
                fontWeight: AppTypography.number,
                height: 1,
              ),
            ),
            SizedBox(height: 8 * _s),
            Text(
              label,
              style: TextStyle(
                color: _muted,
                fontFamily: AppTypography.family,
                fontSize: 18 * _s,
                fontWeight: AppTypography.caption,
                letterSpacing: 0.5 * _s,
                height: 1,
              ),
            ),
          ],
        ),
      );
  return Row(
    children: [
      cell(PointsStarIcon(size: 48 * _s), '+12', 'PUAN'),
      cell(QuestCheckMark(size: 46 * _s), '6/8', 'DOĞRU'),
      cell(QuestIcon(questKey: 'correct_five', size: 48 * _s), '4', 'ART ARDA'),
    ],
  );
}

/// İç panel (`0C2244`) üstünde hücreler: pencere ve alt pencere için.
Widget _statsTile() => Container(
      padding: EdgeInsets.symmetric(vertical: 22 * _s, horizontal: 10 * _s),
      decoration: BoxDecoration(
        color: _tile,
        borderRadius: BorderRadius.circular(AppShapeStyle.cardRadius(24 * _s)),
      ),
      child: _cells(),
    );

/// Oturum özetinin kartı (§2.3: üstsüz kontur + alt dudak).
Widget _statsCard() => Container(
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(AppShapeStyle.cardRadius(24 * _s)),
        boxShadow: [
          BoxShadow(
            color: _panel,
            offset: Offset(0, AppShapeStyle.cardDepth(6 * _s)),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding:
                EdgeInsets.symmetric(vertical: 22 * _s, horizontal: 10 * _s),
            child: _cells(),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: NoTopBorderPainter(
                  color: _panel,
                  strokeWidth: AppShapeStyle.outline(2 * _s),
                  radius: AppShapeStyle.cardRadius(24 * _s),
                ),
              ),
            ),
          ),
        ],
      ),
    );

Widget _continue(double width) => DepthPressableButton(
      text: 'DEVAM ET',
      width: width * _s,
      height: 110 * _s,
      radius: 30 * _s,
      shadowOffset: 10 * _s,
      backgroundColor: _accent,
      shadowColor: _accentDepth,
      fontSize: 32 * _s,
      onPressed: () {},
    );

Widget _exit(double width) => SecondaryActionButton(
      text: 'Oyundan çık',
      scale: _s,
      width: width * _s,
      onPressed: () {},
    );

Widget _scrim(Color color, {double blur = 5}) => Positioned.fill(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: ColoredBox(color: color),
        ),
      ),
    );

/// A. Uygulamanın öteki pencerelerinin dili (bilet penceresi): yüz sayfa
/// zemini, kontur ve alt dudak `0B2143`; içinde bu oyunun sayıları.
Widget _conceptWindow() => Stack(
      children: [
        _scrim(const Color(0xD9041227), blur: 8),
        Center(
          child: Container(
            width: 662 * _s,
            decoration: BoxDecoration(
              color: _panel,
              borderRadius:
                  BorderRadius.circular(AppShapeStyle.cardRadius(34 * _s)),
            ),
            padding: EdgeInsets.only(bottom: AppShapeStyle.cardDepth(8 * _s)),
            child: Container(
              decoration: BoxDecoration(
                color: _bg,
                borderRadius:
                    BorderRadius.circular(AppShapeStyle.cardRadius(34 * _s)),
                border: Border.all(
                    color: _panel, width: AppShapeStyle.outline(2 * _s)),
              ),
              padding: EdgeInsets.fromLTRB(34 * _s, 48 * _s, 34 * _s, 34 * _s),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _titleText(),
                  SizedBox(height: 8 * _s),
                  _taglineText(),
                  SizedBox(height: 38 * _s),
                  _statsTile(),
                  SizedBox(height: 42 * _s),
                  _continue(594),
                  SizedBox(height: 22 * _s),
                  _exit(594),
                ],
              ),
            ),
          ),
        ),
      ],
    );

/// B. Alttan açılan pencere (adım ve ayarlar pencerelerinin dili): oyun
/// üstte görünür kalır, düğmeler başparmağın altında.
Widget _conceptSheet() => Stack(
      children: [
        _scrim(const Color(0xB3041227), blur: 8),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: BoxDecoration(
              color: _panel,
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(56 * _s)),
            ),
            padding: EdgeInsets.only(top: 10 * _s),
            child: Container(
              decoration: BoxDecoration(
                color: _bg,
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(56 * _s)),
              ),
              padding: EdgeInsets.fromLTRB(
                  36 * _s, 48 * _s, 36 * _s, _safeBottom + 20 * _s),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _titleText(align: TextAlign.left, size: 52),
                  SizedBox(height: 6 * _s),
                  _taglineText(align: TextAlign.left),
                  SizedBox(height: 36 * _s),
                  _statsTile(),
                  SizedBox(height: 42 * _s),
                  _continue(678),
                  SizedBox(height: 22 * _s),
                  _exit(678),
                ],
              ),
            ),
          ),
        ),
      ],
    );

/// C. Tam ekran: oyun tamamen örtülür, oturum özetinin küçük kardeşi.
/// Sayılar özetteki kartla, düğmeler özetteki gibi altta.
Widget _conceptFull() => Stack(
      children: [
        _scrim(const Color(0xF2041227), blur: 8),
        Positioned.fill(
          child: Padding(
            padding:
                EdgeInsets.fromLTRB(40 * _s, 0, 40 * _s, _safeBottom + 24 * _s),
            child: Column(
              children: [
                const Spacer(flex: 2),
                _titleText(size: 60),
                SizedBox(height: 10 * _s),
                _taglineText(),
                SizedBox(height: 56 * _s),
                _statsCard(),
                const Spacer(flex: 3),
                _continue(670),
                SizedBox(height: 22 * _s),
                _exit(670),
              ],
            ),
          ),
        ),
      ],
    );

void main() {
  setUpAll(() async {
    await loadPreviewFonts();
    IOOverrides.global = _FixtureFiles();
  });
  tearDownAll(() => IOOverrides.global = null);

  final score = ScoreWithLivesProvider()
    ..setScoreWithLives(ScoreWithLivesResponse(
      score: 0,
      experience: 0,
      lives: 4,
      maxLives: 5,
      league: LeagueProgressResponse(
        leagueKey: 'merkur',
        leagueName: 'Merkür',
        rank: 1,
        points: 0,
        minPoints: 0,
        maxPoints: 25,
        pointsToNextLeague: 25,
        progressRatio: 0,
        seasonKey: 1,
        seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
        seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
        leaderboardRank: 1,
        leagueUserCount: 1,
      ),
    ));

  /// Başlık şeridinin altı: pencere gerçekte bu alanı örter, şerit üstte
  /// kalır (`KartyPlaySurface`).
  final headerBottom = [
        _safeTop,
        _phone.height * .0758 - 4.875 * _s,
      ].reduce((a, b) => a > b ? a : b) +
      ([44.0, 84.75 * _s].reduce((a, b) => a > b ? a : b) + 4.875 * _s);

  /// Önerili telefonlarda oyun duraklatılmaz (gerçek pencere açılırdı);
  /// sol üstteki düğme duraklatılmış hâliyle (▶) üstüne çizilir.
  Widget phone(Widget? concept, Offset? playAt) => ClipRRect(
        borderRadius: BorderRadius.circular(44),
        child: SizedBox(
          width: _phone.width,
          height: _phone.height,
          child: MediaQuery(
            data: const MediaQueryData(
              size: _phone,
              padding: EdgeInsets.only(top: _safeTop, bottom: _safeBottom),
              devicePixelRatio: 2,
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: MultiProvider(
                    providers: [
                      ChangeNotifierProvider<KartyProvider>(
                          create: (_) => _Cards(_card)),
                      ChangeNotifierProvider<ScoreWithLivesProvider>.value(
                          value: score),
                      ChangeNotifierProvider(
                          create: (_) => ProfileLearningStatsProvider()),
                      Provider(create: (_) => KartyService(Dio())),
                      Provider<UserService>(create: (_) => _Scores()),
                      Provider<PronunciationService>(create: (_) => _Audio()),
                      Provider<GameFeedbackService>.value(
                          value: SilentGameFeedback()),
                    ],
                    child: const KartyQuizScreen(session: _session),
                  ),
                ),
                if (concept != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: headerBottom,
                    bottom: 0,
                    child: concept,
                  ),
                if (playAt != null)
                  Positioned(
                    left: playAt.dx,
                    top: playAt.dy,
                    child: AppIconControlButton(
                      scale: _s,
                      label: 'Devam',
                      onPressed: () {},
                      child: KartyControlMark(
                        glyph: KartyControlGlyph.play,
                        size: 50.25 * _s,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget board(List<(String, String, Widget?)> frames,
          [List<Offset?> playAt = const []]) =>
      Material(
        color: const Color(0xFF020A18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 34, 40, 40),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, (title, subtitle, concept)) in frames.indexed) ...[
                if (i > 0) const SizedBox(width: 40),
                SizedBox(
                  width: _phone.width,
                  child: Column(
                    children: [
                      Text(
                        title,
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
                            color: _muted,
                            fontSize: 15,
                            fontWeight: AppTypography.body,
                            fontFamily: AppTypography.family,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      phone(concept, i < playAt.length ? playAt[i] : null),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  testWidgets('duraklatma penceresi: bugün ve üç öneri', (tester) async {
    final frames = <(String, String, Widget?)>[
      ('Uygulamadaki', 'Gerçek pencere (henüz cevap yok)', null),
      (
        'A · Pencere',
        'Bilet penceresinin dili; içinde bu oyunun sayıları',
        _conceptWindow(),
      ),
      (
        'B · Alt pencere',
        'Adım penceresinin dili; oyun üstte görünür,\ndüğmeler başparmağın altında',
        _conceptSheet(),
      ),
      (
        'C · Tam ekran',
        'Oyun örtülür; oturum özetinin küçük kardeşi',
        _conceptFull(),
      ),
    ];
    final size = Size(
      40 + frames.length * _phone.width + (frames.length - 1) * 40 + 40,
      34 + 112 + _phone.height + 40,
    );
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: board(frames),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final context = tester.element(find.byType(Row).first);
    await tester.runAsync(() async {
      for (final file in {
        _card.kartyUrl,
        for (final option in _card.options) option.imagePath,
      }) {
        // ignore: use_build_context_synchronously
        await precacheImage(FileImage(File(file)), context);
      }
    });
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 300));

    // Önerili telefonlarda duraklatma düğmesinin yeri (ses düğmesi ayrı
    // bileşen; telefon başına bir tane).
    final playAt = <Offset?>[
      null,
      for (var i = 1; i < frames.length; i++)
        tester.getTopLeft(find.byType(AppIconControlButton).at(i)) -
            tester.getTopLeft(find.byType(KartyQuizScreen).at(i)),
    ];
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: board(frames, playAt),
    ));
    await tester.pump();

    // Bugünkü pencere: ilk telefonda gerçek duraklatma düğmesine basılır.
    await tester.tap(find.byType(AppIconControlButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/pause_menu_concepts.png'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, skip: !_capture);
}
