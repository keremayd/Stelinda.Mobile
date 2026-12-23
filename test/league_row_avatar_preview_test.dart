import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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

import 'helpers/preview_fonts.dart';

/// Lig sıralaması avatarlarla, telefon boyunda (23 Ara 2026: satır boyu
/// aynı kalarak resimler büyüdü). Avatarlar yayındaki dosyalardan:
///
///   LEAGUE_CAPTURE=true AVATAR_DIR=<Stelinda-Avatarlar/yayin>
///   LEAGUE_OUT=<dosya.png> flutter test test/league_row_avatar_preview_test.dart
final _capture = Platform.environment['LEAGUE_CAPTURE'] == 'true';
final _avatarDir = Platform.environment['AVATAR_DIR'] ?? '';
final _out = Platform.environment['LEAGUE_OUT'] ?? '';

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

void main() {
  setUpAll(loadPreviewFonts);
  testWidgets('lig satırları avatarlarla', (tester) async {
    SignedImageCache.resetSession();
    SignedImageCache.http = Dio()..httpClientAdapter = _NotModified();
    final temp = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('lig');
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
    addTearDown(tester.view.reset);
    const root = ValueKey('root');
    // Avatarlar ekran çizilmeden belleğe: ekrandaki resim yüklemeye
    // başladıktan sonra önden yükleme sahte zamanda bekleyip kilitleniyor.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(() async {
      final context = tester.element(find.byType(SizedBox));
      for (final (_, file, _) in _rows) {
        await precacheImage(CachedSignedImage(_url(file)), context);
      }
      await SignedImageCache.whenRefreshed();
    });
    await tester.pumpWidget(RepaintBoundary(
      key: root,
      child: MultiProvider(
        providers: [
          Provider<UserService>(create: (_) => _Users()),
          Provider<LocalFileService>(create: (_) => LocalFileService()),
          ChangeNotifierProvider<UserProvider>(create: (_) => UserProvider()),
          ChangeNotifierProvider<ScoreWithLivesProvider>(
              create: (_) => ScoreWithLivesProvider()),
        ],
        child: const MaterialApp(
          debugShowCheckedModeBanner: false,
          home: LeagueScreen(),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await precachePreviewImages(tester);
    await tester.pump(const Duration(milliseconds: 600));
    // Sıralamayı ekrana getir.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -330));
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);

    final png = await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(root))
          .toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    });
    await tester.runAsync(() => File(_out).writeAsBytes(png!));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  }, skip: !_capture);
}
