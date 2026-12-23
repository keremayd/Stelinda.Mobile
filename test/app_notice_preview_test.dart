import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/cached_signed_image.dart';
import 'package:stelinda/ui/screens/league_screen.dart';
import 'package:stelinda/Utils/AppNotifier.dart';
import 'package:stelinda/main.dart' show navigatorKey;
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/app_bottom_nav_bar.dart';
import 'package:stelinda/ui/widgets/app_notice.dart';

import 'helpers/preview_fonts.dart';

/// Bildirim kartı gerçek lig ekranının üstünde (23 Ara 2026; seçilen taslak
/// A): türlerin durağan hâlleri ve geçişlerin video kareleri.
///
///   NOTICE_CAPTURE=true AVATAR_DIR=<Stelinda-Avatarlar/yayin>
///   NOTICE_OUT=<klasör> flutter test test/app_notice_preview_test.dart
final _capture = Platform.environment['NOTICE_CAPTURE'] == 'true';
final _avatarDir = Platform.environment['AVATAR_DIR'] ?? '';
final _out = Platform.environment['NOTICE_OUT'] ?? '';

const _phone = Size(402, 874);

String _url(String file) => 'https://avatars.test/avatars/v1/$file.webp';

const _rows = [
  ('Deniz', '01-fuchs', 34),
  ('Elif Kaya', 'P1-tiger', 12),
  ('sefa', '09-panda', 5),
  ('Mehmet Can Yıldırım', 'P2-koala', 0),
  ('Ayşe', '02-eule', 3),
  ('Burak', '05-loewe', 0),
];

LeagueProgressResponse _league() => LeagueProgressResponse(
      leagueKey: 'nebula',
      leagueName: 'Nebula',
      rank: 8,
      points: 79,
      minPoints: 70,
      maxPoints: 80,
      pointsToNextLeague: 1,
      progressRatio: 0.9,
      seasonKey: 202612,
      seasonStartsAtUtc: DateTime.utc(2026, 12, 1),
      seasonEndsAtUtc: DateTime.utc(2027, 1, 1),
      leaderboardRank: 3,
      leagueUserCount: _rows.length,
      leaderboard: [
        for (final (i, (name, file, streak)) in _rows.indexed)
          LeagueLeaderboardEntry(
            rank: i + 1,
            userId: 'u$i',
            displayName: name,
            points: 120 - i * 9,
            isCurrentUser: i == 2,
            profilePhotoUrl: _url(file),
            streakDays: streak,
          ),
      ],
    );

class _Users extends UserService {
  _Users() : super(Dio());

  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
      BuildContext context) async {
    final data = ScoreWithLivesResponse(
      score: 79,
      experience: 79,
      lives: 4,
      maxLives: 15,
      league: _league(),
    );
    Provider.of<ScoreWithLivesProvider>(context, listen: false)
        .setScoreWithLives(data);
    return ApiResponse(data: data);
  }
}

class _NotModified implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future? cancelFuture) async =>
      ResponseBody.fromBytes(const [], 304);

  @override
  void close({bool force = false}) {}
}

const _root = ValueKey('root');

Future<void> _pumpLeague(WidgetTester tester) async {
  SignedImageCache.resetSession();
  SignedImageCache.http = Dio()..httpClientAdapter = _NotModified();
  final temp = await tester.runAsync(() async {
    final dir = await Directory.systemTemp.createTemp('bildirim');
    final cache = Directory('${dir.path}/signed_images')..createSync();
    for (final (_, file, _) in _rows) {
      final key = SignedImageCache.objectKeyOf(_url(file))
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      File('${cache.path}/$key')
          .writeAsBytesSync(File('$_avatarDir/$file.webp').readAsBytesSync());
    }
    return dir;
  });
  SignedImageCache.directory = temp!;
  addTearDown(() => temp.deleteSync(recursive: true));

  await tester.binding.setSurfaceSize(_phone);
  tester.view.physicalSize = _phone * 2;
  tester.view.devicePixelRatio = 2;
  tester.view.padding = const FakeViewPadding(top: 62 * 2, bottom: 34 * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  await tester.runAsync(() async {
    final context = tester.element(find.byType(SizedBox));
    for (final (_, file, _) in _rows) {
      await precacheImage(CachedSignedImage(_url(file)), context);
    }
    for (final asset in [
      'assets/icons/ticket.png',
    ]) {
      await precacheImage(AssetImage(asset), context);
    }
    await SignedImageCache.whenRefreshed();
  });

  await tester.pumpWidget(RepaintBoundary(
    key: _root,
    child: MultiProvider(
      providers: [
        Provider<UserService>(create: (_) => _Users()),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        ChangeNotifierProvider<UserProvider>(create: (_) => UserProvider()),
        ChangeNotifierProvider<ScoreWithLivesProvider>(
            create: (_) => ScoreWithLivesProvider()),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: AppTypography.family,
          textTheme: AppTypography.textTheme,
        ),
        home: Scaffold(
          backgroundColor: const Color(0xFF041227),
          body: const SafeArea(bottom: false, child: LeagueScreen()),
          bottomNavigationBar: AppBottomNavBar(selectedIndex: 2, onTap: (_) {}),
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await precachePreviewImages(tester);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<Uint8List> _shot(WidgetTester tester, double ratio) async {
  final png = await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(_root))
        .toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  return png!;
}

Future<void> _gone(WidgetTester tester) async {
  AppNotice.debugDismiss();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 7));
}

void main() {
  setUpAll(loadPreviewFonts);
  tearDown(() => timeDilation = 1);

  final kinds = <String, void Function()>{
    '1-premium': () => AppNotifier.success(
        "Premium'a hoş geldin! Biletlerin artık sınırsız.",
        icon: NoticeIcon.premium),
    '2-cikis': () =>
        AppNotifier.success('Çıkış yapıldı. Tekrar görüşmek üzere!'),
    '3-hata': () => AppNotifier.error(
        'Gönderilemedi. Bağlantını kontrol edip tekrar dene.'),
    '4-bilet': () => AppNotifier.info(
        'Biletler dolu. Görev ödülü, bir bilet harcandıktan sonra alınabilir.',
        icon: NoticeIcon.ticket),
    '5-koruma': () =>
        AppNotifier.success('Seri koruması alındı.', icon: NoticeIcon.freeze),
    '6-bekliyor': () => AppNotifier.info(
        'Satın alma onay bekliyor; onaylanınca Premium açılır.',
        icon: NoticeIcon.clock),
    '7-ses': () => AppNotifier.info(
        'Ses kapalı. Telaffuz, ses açıldığında dinlenebilir.',
        icon: NoticeIcon.sound,
        actionLabel: 'Sesi aç',
        onAction: () {}),
    '8-tekrar': () => AppNotifier.error('Diğer kelimeler yüklenemedi.',
        actionLabel: 'Tekrar dene', onAction: () {}),
  };

  for (final MapEntry(key: name, value: show) in kinds.entries) {
    testWidgets('bildirim $name', (tester) async {
      await _pumpLeague(tester);
      show();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);
      final png = await _shot(tester, 2);
      await tester.runAsync(() async {
        await Directory(_out).create(recursive: true);
        await File('$_out/$name.png').writeAsBytes(png);
      });
      await _gone(tester);
    }, skip: !_capture);
  }

  testWidgets('bildirim geçişleri (video)', (tester) async {
    await _pumpLeague(tester);
    final framesDir = Directory('$_out/kareler');
    await tester.runAsync(() => framesDir.create(recursive: true));
    final frames = <Map<String, Object>>[];
    var index = 0;
    var caption = '';
    const frameMs = 20;
    Future<void> frame() async {
      await tester.pump(const Duration(milliseconds: frameMs));
      final png = await _shot(tester, 540 / 402);
      final name = 'kare-${index.toString().padLeft(4, '0')}.png';
      await tester
          .runAsync(() => File('${framesDir.path}/$name').writeAsBytes(png));
      frames.add({'index': index, 'caption': caption});
      index += 1;
    }

    Future<void> hold(int ms) async {
      for (var i = 0; i < ms ~/ frameMs; i++) {
        await frame();
      }
    }

    caption = 'Premium alınınca: süzülerek iner';
    await hold(300);
    AppNotifier.success("Premium'a hoş geldin! Biletlerin artık sınırsız.",
        icon: NoticeIcon.premium);
    await hold(1500);
    caption = 'Yeni mesaj: kart kalkmaz, içerik yumuşakça değişir';
    AppNotifier.success('Seri koruması alındı.', icon: NoticeIcon.freeze);
    await hold(1600);
    caption = 'Süresi dolunca yavaşça kalkar ve solar';
    AppNotice.debugDismiss();
    await hold(900);
    caption = 'Hata: aynı kart, kırmızı ünlem';
    AppNotifier.error('Gönderilemedi. Bağlantını kontrol edip tekrar dene.');
    await hold(1500);
    caption = 'Yukarı itince parmağın hızıyla kalkar';
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(NoticeCard)));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -9));
      await frame();
    }
    await gesture.up();
    await hold(700);
    caption = 'Yavaşlatılmış (×3): iniş';
    timeDilation = 3;
    AppNotifier.info(
        'Biletler dolu. Görev ödülü, bir bilet harcandıktan sonra alınabilir.',
        icon: NoticeIcon.ticket);
    await hold(1700);
    caption = 'Yavaşlatılmış (×3): kalkış';
    AppNotice.debugDismiss();
    await hold(1400);
    timeDilation = 1;
    await hold(300);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => File('${framesDir.path}/kareler.json')
        .writeAsString(jsonEncode({'frameMs': frameMs, 'frames': frames})));
    await _gone(tester);
  }, skip: !_capture);
}
