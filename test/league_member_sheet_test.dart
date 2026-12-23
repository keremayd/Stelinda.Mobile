import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/ui/widgets/league_member_sheet.dart';

import 'helpers/preview_fonts.dart';

/// Önizleme (23 Ara 2026, taslak A): `MEMBER_CAPTURE=true
/// AVATAR_DIR=<Stelinda-Avatarlar/yayin> flutter test --update-goldens
/// test/league_member_sheet_test.dart`.
final _capture = Platform.environment['MEMBER_CAPTURE'] == 'true';
final _avatarDir = Platform.environment['AVATAR_DIR'] ?? '';

/// İsteği saklar, verilen gövdeyle 200 döner.
class _Server implements HttpClientAdapter {
  _Server(this.body);

  final Object body;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

UserService _service(_Server server) => UserService(
    Dio(BaseOptions(baseUrl: 'http://localhost/api/', validateStatus: (_) => true))
      ..httpClientAdapter = server);

Future<List<LeagueMemberAction?>> _pumpPanel(WidgetTester tester,
    {int? rank, int? points, int streakDays = 0}) async {
  final done = <LeagueMemberAction?>[];
  // Telefon boyu: varsayılan 800 × 600 test ekranında pencere sığmıyor.
  tester.view.physicalSize = const Size(402, 874) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: LeagueMemberSheetPanel(
          name: 'Ali Veli',
          rank: rank,
          points: points,
          streakDays: streakDays,
          onDone: done.add,
        ),
      ),
    ),
  ));
  return done;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({'userId': 'u-1'}));

  testWidgets('Bildir: sebep seçilince o sebeple döner', (tester) async {
    final done = await _pumpPanel(tester);
    expect(find.text('Ali Veli'), findsOneWidget);

    await tester.tap(find.text('Bildir'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Neden bildiriyorsun?'), findsOneWidget);

    // Profil resmi yalnız avatar: fotoğraf sebebi yok (23 Ara 2026).
    expect(find.text('Uygunsuz fotoğraf'), findsNothing);

    await tester.tap(find.text('Uygunsuz ad'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(done.single, isA<LeagueMemberReport>());
    expect((done.single as LeagueMemberReport).reason, 'name');
  });

  testWidgets('Engelle: önce onay sorar, onaylanınca engel döner',
      (tester) async {
    final done = await _pumpPanel(tester);

    await tester.tap(find.text('Engelle'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Ali Veli engellensin mi?'), findsOneWidget);
    expect(done, isEmpty);

    await tester.tap(find.text('Engelle'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(done.single, isA<LeagueMemberBlock>());
  });

  testWidgets('Vazgeç hiçbir şey yapmaz', (tester) async {
    final done = await _pumpPanel(tester);
    await tester.tap(find.text('Vazgeç'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(done, [null]);
  });

  test('Engel ve bildirim oturumdaki kullanıcı adına gider', () async {
    final blockServer = _Server({
      'data': {'blocked': true}
    });
    expect(await _service(blockServer).blockUser('u-2'), isTrue);
    expect(blockServer.requests.single.path, 'users/u-1/blocks');
    expect(blockServer.requests.single.data, {'blockedUserId': 'u-2'});

    final reportServer = _Server({
      'data': {'reported': true}
    });
    expect(await _service(reportServer).reportUser('u-2', 'name'), isTrue);
    expect(reportServer.requests.single.path, 'users/u-1/reports');
    expect(reportServer.requests.single.data,
        {'reportedUserId': 'u-2', 'reason': 'name', 'context': 'league'});
  });

  testWidgets('Kişi: sıra, lig puanı ve süren seri görünür', (tester) async {
    await _pumpPanel(tester, rank: 3, points: 120, streakDays: 34);
    expect(find.text('Ali Veli'), findsOneWidget);
    // Resim yoksa (eski sunucu) karoda baş harfler.
    expect(find.text('AV'), findsOneWidget);
    expect(find.text('3. sıra · 120 puan'), findsOneWidget);
    expect(find.text('34 gün'), findsOneWidget);
  });

  testWidgets('Seri sürmüyorsa seri yazılmaz', (tester) async {
    await _pumpPanel(tester, rank: 1, points: 40);
    expect(find.text('1. sıra · 40 puan'), findsOneWidget);
    expect(find.textContaining('gün'), findsNothing);
  });

  testWidgets('Bildirim adımında kişi küçük karo ve adıyla kalır',
      (tester) async {
    await _pumpPanel(tester, rank: 3, points: 120);
    await tester.tap(find.text('Bildir'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Ali Veli'), findsOneWidget);
    expect(find.text('AV'), findsOneWidget);
    // Sıra satırı yalnız ilk adımda.
    expect(find.text('3. sıra · 120 puan'), findsNothing);
  });

  group('önizleme', () {
    setUpAll(loadPreviewFonts);

    Future<void> shot(WidgetTester tester, String golden,
        {String? tap}) async {
      tester.view.physicalSize = const Size(402, 874) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final avatar =
          MemoryImage(File('$_avatarDir/01-fuchs.webp').readAsBytesSync());
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('tr'),
        home: Scaffold(
          backgroundColor: const Color(0xFF041227),
          body: Stack(children: [
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: LeagueMemberSheetPanel(
                name: 'Deniz',
                avatar: avatar,
                rank: 3,
                points: 120,
                streakDays: 34,
                onDone: (_) {},
              ),
            ),
          ]),
        ),
      ));
      await tester.runAsync(() async {
        await precacheImage(avatar, tester.element(find.byType(Scaffold)));
      });
      if (tap != null) {
        await tester.tap(find.text(tap));
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
    }

    testWidgets('kişi', (tester) async {
      await shot(tester, 'goldens/league_member_sheet_1_kisi.png');
    }, skip: !_capture);

    testWidgets('bildir', (tester) async {
      await shot(tester, 'goldens/league_member_sheet_2_bildir.png',
          tap: 'Bildir');
    }, skip: !_capture);

    testWidgets('engelle', (tester) async {
      await shot(tester, 'goldens/league_member_sheet_3_engelle.png',
          tap: 'Engelle');
    }, skip: !_capture);
  });
}
