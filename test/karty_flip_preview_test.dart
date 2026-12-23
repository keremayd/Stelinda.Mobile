import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show timeDilation;
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/Karty.dart';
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
import 'package:stelinda/ui/screens/karty_quiz_screen.dart';
import 'package:stelinda/ui/widgets/karty_flip_card.dart';

import 'package:provider/provider.dart';

import 'helpers/preview_fonts.dart';
import 'helpers/silent_game_feedback.dart';

/// Tanışma kartının dönüşü, uygulamadaki gerçek oyun ekranıyla (23 Ara 2026):
/// kendiliğinden kalkan ipucu, dokununca çöküp dönme, arka yüz, yavaşlatılmış
/// dönüş (video kareleri) ve üç dilde arka yüzler.
///
///   FLIP_CAPTURE=true FLIP_OUT=<klasör> flutter test
///   --dart-define=STELINDA_DEV_TOOLS=false test/karty_flip_preview_test.dart
String _path(String word) => '${Directory.current.path}'
    '/test/fixtures/karty_words/$word.png';

/// `FileImage` gerçek dosyayı `ImmutableBuffer.fromFilePath` ile okuyor ve bu
/// çağrı test ortamında dönmüyor; sarmalayıcı onu `readAsBytes` yoluna sokar.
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

Karty _card(
  int id,
  KartyCardMode mode,
  String image,
  String word,
  String article, {
  List<String> options = const [],
  String? meaning,
}) =>
    Karty(
      kartyId: id,
      kartyUrl: _path(image),
      correctText: word,
      article: article,
      audioUrl: 'ses',
      meaning: meaning,
      mode: mode,
      options: [
        for (final (i, option) in options.indexed)
          KartyOption(
            // Doğru seçenek kartın kendisi; diğerleri aynı ekranda benzersiz.
            kartyId: option == image ? id : id * 10 + i,
            imagePath: _path(option),
          ),
      ],
    );

final _capture = Platform.environment['FLIP_CAPTURE'] == 'true';
final _out = Platform.environment['FLIP_OUT'] ?? '';

const _phone = Size(430, 932);

ScoreWithLivesProvider _score() => ScoreWithLivesProvider()
  ..setScoreWithLives(ScoreWithLivesResponse(
    score: 0,
    experience: 0,
    lives: 12,
    maxLives: 15,
    league: LeagueProgressResponse(
      leagueKey: 'yildiz',
      leagueName: 'Yıldız',
      rank: 3,
      points: 24,
      minPoints: 20,
      maxPoints: 30,
      pointsToNextLeague: 6,
      progressRatio: .4,
      seasonKey: 1,
      seasonStartsAtUtc: DateTime.utc(2026, 11, 1),
      seasonEndsAtUtc: DateTime.utc(2026, 12, 1),
      leaderboardRank: 5,
      leagueUserCount: 30,
    ),
  ));

Future<void> _pumpScreen(
    WidgetTester tester, GlobalKey root, Karty card, Locale locale) async {
  await tester.binding.setSurfaceSize(_phone);
  tester.view.physicalSize = _phone * 2;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: root,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: const MediaQueryData(
          size: _phone,
          padding: EdgeInsets.only(top: 59, bottom: 34),
          devicePixelRatio: 2,
        ),
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<KartyProvider>(create: (_) => _Cards(card)),
            ChangeNotifierProvider<ScoreWithLivesProvider>(
                create: (_) => _score()),
            ChangeNotifierProvider(
                create: (_) => ProfileLearningStatsProvider()),
            Provider(create: (_) => KartyService(Dio())),
            Provider<UserService>(create: (_) => _Scores()),
            Provider<PronunciationService>(create: (_) => _Audio()),
            Provider<GameFeedbackService>.value(value: SilentGameFeedback()),
          ],
          child: const KartyQuizScreen(),
        ),
      ),
    ),
  ));
  await tester.pump();
  final context = tester.element(find.byType(KartyQuizScreen));
  await tester.runAsync(() async {
    await precacheImage(FileImage(File(card.kartyUrl)), context);
  });
  await precachePreviewImages(tester);
}

Future<Uint8List> _shot(
    WidgetTester tester, GlobalKey root, double ratio) async {
  final data = await tester.runAsync(() async {
    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(root));
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!;
  });
  return data!.buffer.asUint8List();
}

void main() {
  setUpAll(() async {
    await loadPreviewFonts();
    IOOverrides.global = _FixtureFiles();
  });
  tearDownAll(() => IOOverrides.global = null);
  tearDown(() {
    debugKartyFlipHintOverride = true;
    timeDilation = 1;
  });

  testWidgets('tanışma kartı: ipucu, dönüş, arka yüz', (tester) async {
    debugKartyFlipHintOverride = false;
    final root = GlobalKey();
    final card = _card(1, KartyCardMode.introduce, 'koffer', 'Koffer', 'der',
        meaning: 'valiz');
    await _pumpScreen(tester, root, card, const Locale('tr'));
    expect(tester.takeException(), isNull);

    final dir = Directory(_out);
    final framesDir = Directory('${dir.path}/kareler');
    await tester.runAsync(() => framesDir.create(recursive: true));
    final frames = <Map<String, Object>>[];
    var index = 0;
    var caption = '';
    Future<void> frame() async {
      await tester.pump(const Duration(milliseconds: 40));
      final png = await _shot(tester, root, 540 / 430);
      final name = 'kare-${index.toString().padLeft(4, '0')}.png';
      await tester
          .runAsync(() => File('${framesDir.path}/$name').writeAsBytes(png));
      frames.add({'index': index, 'caption': caption});
      index += 1;
    }

    Future<void> hold(int ms) async {
      for (var i = 0; i < ms ~/ 40; i++) {
        await frame();
      }
    }

    Future<void> still(String name) async {
      final png = await _shot(tester, root, 2);
      await tester
          .runAsync(() => File('${dir.path}/$name.png').writeAsBytes(png));
    }

    double angle() =>
        tester.widget<KartyFlipSlab>(find.byType(KartyFlipSlab)).angle;

    Future<void> tap({required int pressMs}) async {
      final gesture = await tester
          .startGesture(tester.getCenter(find.byType(KartyFlipSlab)));
      await hold(pressMs);
      await gesture.up();
    }

    // İpucu kart ekrana gelince kendiliğinden (0,9 sn sonra) oynar.
    caption = 'İlk yeni kelimelerde kart bir kez kenarından kalkar';
    var peekStill = false;
    for (var i = 0; i < 50; i++) {
      await frame();
      if (!peekStill && angle() > .41) {
        await still('1-ipucu');
        peekStill = true;
      }
    }
    expect(peekStill, isTrue);
    caption = 'Dokununca öbür düğmeler gibi çöker, sonra döner';
    await tap(pressMs: 120);
    var midStill = false;
    for (var i = 0; i < 16; i++) {
      await frame();
      if (!midStill && angle() > 1.15) {
        await still('2-donerken');
        midStill = true;
      }
    }
    caption = 'Arkasında Türkçesi; Almanca yazmaz';
    await hold(1400);
    await still('3-arka');
    caption = 'Tekrar dokununca resme döner';
    await tap(pressMs: 120);
    await hold(1200);
    caption = 'Yavaşlatılmış: alt bant dönerken yan kenara geçer';
    timeDilation = 3.5;
    await tap(pressMs: 280);
    await hold(2000);
    timeDilation = 1;
    await hold(400);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => File('${framesDir.path}/kareler.json')
        .writeAsString(jsonEncode({'frameMs': 40, 'frames': frames})));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, skip: !_capture);

  for (final (word, image, locale, meaning) in [
    ('Koffer', 'koffer', 'tr', 'valiz'),
    ('Koffer', 'koffer', 'en', 'suitcase'),
    ('Koffer', 'koffer', 'sq', 'valixhe'),
    ('Staubsauger', 'staubsauger', 'tr', 'elektrikli süpürge'),
    ('Staubsauger', 'staubsauger', 'en', 'vacuum cleaner'),
    ('Staubsauger', 'staubsauger', 'sq', 'fshesë me korrent'),
  ]) {
    testWidgets('arka yüz: $word $locale', (tester) async {
      final root = GlobalKey();
      final card = _card(1, KartyCardMode.introduce, image, word, 'der',
          meaning: meaning);
      await _pumpScreen(tester, root, card, Locale(locale));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byType(KartyFlipSlab));
      await tester.pumpAndSettle();
      expect(find.text(meaning), findsOneWidget);
      expect(tester.takeException(), isNull);
      final dir = Directory('$_out/arka');
      await tester.runAsync(() => dir.create(recursive: true));
      final png = await _shot(tester, root, 2);
      await tester.runAsync(
          () => File('${dir.path}/$image-$locale.png').writeAsBytes(png));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    }, skip: !_capture);
  }
}
