import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/main.dart' show navigatorKey;
import 'package:stelinda/models/ApiResponse.dart';
import 'package:stelinda/models/User.dart';
import 'package:stelinda/models/responses/DailyActivityResponse.dart';
import 'package:stelinda/models/responses/DailyQuestsResponse.dart';
import 'package:stelinda/models/responses/KartyPathResponse.dart';
import 'package:stelinda/models/responses/ProfileLearningStatsResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/models/responses/UpdateLivesResponse.dart';
import 'package:stelinda/models/responses/UploadUserFileResponse.dart';
import 'package:stelinda/models/responses/avatar_list_response.dart';
import 'package:stelinda/providers/ArticlePracticeProvider.dart';
import 'package:stelinda/providers/KartyPathProvider.dart';
import 'package:stelinda/providers/KartyProvider.dart';
import 'package:stelinda/providers/ProfileLearningStatsProvider.dart';
import 'package:stelinda/providers/QuestsProvider.dart';
import 'package:stelinda/providers/ScoreWithLivesProvider.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/ArticlePracticeService.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/KartyService.dart';
import 'package:stelinda/services/QuestService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/cached_signed_image.dart';
import 'package:stelinda/services/premium_avatar_guide.dart';
import 'package:stelinda/services/premium_store.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/screens/premium_screen.dart';
import 'package:stelinda/ui/screens/profile_screen.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/NavbarWidget.dart';
import 'package:stelinda/ui/widgets/avatar_sheet.dart';

import 'helpers/preview_fonts.dart';

/// Premium alınınca avatar seçimine rehberli geçiş (23 Ara 2026): alt
/// menüde Profil'e basılmış gibi geçilir, kalem zıplayıp basılır, pencere
/// premium satırı görünür açılır. Bilet penceresinden alan kişide geçiş
/// oyundan dönüşte.
///
/// Davranış testleri her koşuda. Video kareleri (geliştirici düğmeleri
/// olmadan, yayındaki görünüş):
/// `GUIDE_CAPTURE=true GUIDE_OUT=<klasör> AVATAR_DIR=<Stelinda-Avatarlar/yayin>
///   flutter test --dart-define=STELINDA_DEV_TOOLS=false
///   test/premium_avatar_guide_test.dart`
/// (her senaryo `<klasör>/<ad>/` altına PNG kareler ve `kareler.json`).
final _capture = Platform.environment['GUIDE_CAPTURE'] == 'true';
final _out = Platform.environment['GUIDE_OUT'] ?? '';
final _avatarDir = Platform.environment['AVATAR_DIR'] ?? '';

const _phone = Size(402, 874);
const _ratio = 2.0;
const _frame = Duration(milliseconds: 40);

const _free = [
  ('fox', '01-fuchs'),
  ('owl', '02-eule'),
  ('frog', '03-frosch'),
  ('bear', '04-baer'),
  ('lion', '05-loewe'),
  ('penguin', '06-pinguin'),
  ('axolotl', '07-aksolotl'),
  ('dino', '08-dino'),
  ('panda', '09-panda'),
  ('cat', '10-katze'),
  ('rabbit', '11-hase'),
  ('raccoon', '12-waschbaer'),
];

const _premium = [
  ('tiger', 'P1-tiger'),
  ('koala', 'P2-koala'),
  ('dog', 'P3-dog'),
  ('polarbear', 'P4-polarbear'),
];

String _key(String name) => 'avatars/v1/$name.webp';
String _url(String name) => 'https://avatars.test/avatars/v1/$name.webp';

/// Resim yoksa (davranış testi) düz lacivert kare; `_pump` üretir.
late Uint8List _blank;

Future<Uint8List> _plainPng() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF0C2244), BlendMode.src);
  final image = await recorder.endRecording().toImage(8, 8);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Uint8List _bytes(String file) {
  final path = '$_avatarDir/$file.webp';
  return _avatarDir.isNotEmpty && File(path).existsSync()
      ? File(path).readAsBytesSync()
      : _blank;
}

ScoreWithLivesResponse _score({required int lives}) => ScoreWithLivesResponse(
      score: 0,
      experience: 140,
      lives: lives,
      maxLives: 5,
      streak: 4,
      longestStreak: 6,
      playedToday: true,
      streakWeek: [
        for (var i = 0; i < 7; i++)
          DailyActivityDay(
            date: DateTime(2026, 12, 17 + i),
            active: i >= 3,
            frozen: false,
          ),
      ],
    );

KartyPathResponse _path() {
  Map<String, dynamic> step(String state, {int? deck, bool article = false}) =>
      {
        'state': state,
        if (deck != null) 'deck': deck,
        if (article) 'article': true,
        'newCount': state == 'current' ? 3 : (state == 'done' ? 8 : 0),
        'learnedCount': state == 'current' ? 2 : (state == 'done' ? 8 : 0),
        'newGoal': 8,
        'reviewCount': 0,
        'dueCount': 0,
        'words': <dynamic>[],
        'upcomingImageUrls': <String>[],
      };
  return KartyPathResponse.fromJson({
    'deckSize': 8,
    'dueReviewCount': 0,
    'reviewedToday': true,
    'units': [
      {
        'sequence': 1,
        'title': 'Evde',
        'state': 'current',
        'wordCount': 24,
        'consolidatedCount': 6,
        'unlockGoal': 0.8,
        'steps': [
          step('done', deck: 1),
          step('done', deck: 2),
          step('done', article: true),
          step('current', deck: 3),
        ],
      },
    ],
  });
}

class _User extends Fake implements UserService {
  _User(this.provider, this.score);

  final ScoreWithLivesProvider provider;
  ScoreWithLivesResponse score;

  /// Satın alma sunucuda doğrulandı mı (avatar listesi buna göre).
  bool premium = false;
  String current = _key('fox');

  @override
  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
    BuildContext context,
  ) async {
    provider.setScoreWithLives(score);
    return ApiResponse(data: score);
  }

  @override
  Future<ApiResponse<DailyActivityResponse>?> recordDailyActivity() async =>
      null;

  @override
  Future<ApiResponse<UpdateLivesResponse>> updateLivesById() async =>
      score.lives > 0 || score.isPremium
          ? ApiResponse()
          : ApiResponse(errorCode: 'E4116');

  @override
  Future<ApiResponse<ProfileLearningStatsResponse>>
      profileLearningStatsById() async => ApiResponse(
            data: ProfileLearningStatsResponse.fromJson({
              'encounteredWordCount': 28,
              'learnedWordCount': 24,
              'learnedArticleCount': 14,
              'reviewPendingCount': 3,
              'currentStreak': 4,
              'longestStreak': 6,
              'freezeCount': 1,
              'totalCorrectAnswers': 160,
              'totalArticleCorrectAnswers': 60,
            }),
          );

  @override
  Future<AvatarListResponse> avatars() async => AvatarListResponse(
        currentKey: current,
        isPremiumUser: premium,
        items: [
          for (final (name, _) in _free)
            AvatarListItem(key: _key(name), url: _url(name)),
          for (final (name, _) in _premium)
            AvatarListItem(key: _key(name), url: _url(name), premium: true),
        ],
      );

  @override
  Future<UploadUserFileResponse> setAvatar(String key) async {
    current = key;
    return UploadUserFileResponse(id: 'preview', signedUrl: '', profilePhoto: key);
  }
}

/// Mağaza: satın alma, App Store penceresinin süresi kadar sonra başarılı.
class _Store extends PremiumStore {
  _Store(this.onSuccess) : super(verify: (_) async => true);

  final VoidCallback onSuccess;
  final _results = StreamController<PremiumPurchaseResult>.broadcast();
  int purchases = 0;

  static const appStoreSheet = Duration(milliseconds: 1400);

  @override
  Stream<PremiumPurchaseResult> get results => _results.stream;

  @override
  Future<PremiumOffer?> loadOffer() async => PremiumScreen.placeholderOffer;

  @override
  Future<bool> buy(PremiumPlan plan) async {
    purchases += 1;
    Future<void>.delayed(appStoreSheet, () {
      onSuccess();
      _results.add(PremiumPurchaseResult.success);
    });
    return true;
  }
}

class _Karty extends Fake implements KartyService {
  @override
  Future<ApiResponse<KartyPathResponse>> path() async =>
      ApiResponse(data: _path());
}

class _Quests extends Fake implements QuestService {
  @override
  Future<ApiResponse<DailyQuestsResponse>> getDailyQuests() async =>
      ApiResponse(
        data: DailyQuestsResponse(
          dayKey: 20261223,
          resetAtUtc: DateTime.utc(2026, 12, 23, 21),
        ),
      );
}

class _Cards extends KartyProvider {
  @override
  void prepareSession(BuildContext context,
      {int? unit, int? deck, bool reinforce = false}) {}
}

class _Articles extends ArticlePracticeProvider {
  _Articles() : super(_ArticleService());

  @override
  void prepareFirstTask() {}
}

class _ArticleService extends Fake implements ArticlePracticeService {}

/// İmzalı adres hep aynı: diskteki kopya geçerli (304).
class _NotModified implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future? cancelFuture) async =>
      ResponseBody.fromBytes(const [], 304);

  @override
  void close({bool force = false}) {}
}

/// Kareleri yazar; capture kapalıyken yalnız zamanı ilerletir.
class _Film {
  _Film(this.tester, this.name);

  final WidgetTester tester;
  final String name;
  final _captions = <Map<String, Object>>[];
  var _index = 0;
  String _caption = '';

  Directory get _dir => Directory('$_out/$name');

  void caption(String text) => _caption = text;

  /// [duration] boyunca kare kare.
  Future<void> roll(Duration duration) async {
    var left = duration;
    while (left > Duration.zero) {
      final step = left < _frame ? left : _frame;
      await tester.pump(step);
      left -= step;
      await _shoot();
    }
  }

  Future<void> _shoot() async {
    if (!_capture) return;
    // Yeni açılan ekranların resimleri gerçek zamanda çözülür.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate().toList()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump(Duration.zero);
    final image = await tester.runAsync(() async {
      final shot = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(_root))
          .toImage(pixelRatio: _ratio);
      final png = await shot.toByteData(format: ui.ImageByteFormat.png);
      shot.dispose();
      return png!;
    });
    await tester.runAsync(() async {
      await _dir.create(recursive: true);
      final file = 'kare-${_index.toString().padLeft(4, '0')}.png';
      await File('${_dir.path}/$file')
          .writeAsBytes(image!.buffer.asUint8List());
    });
    _captions.add({'index': _index, 'caption': _caption});
    _index += 1;
  }

  /// Parmak basılı kalır, kalkar: dokunuş videoda görünsün.
  Future<void> tap(Finder finder) async {
    final gesture = await tester.startGesture(tester.getCenter(finder.first));
    await roll(const Duration(milliseconds: 120));
    await gesture.up();
    await roll(const Duration(milliseconds: 80));
  }

  Future<void> close() async {
    if (!_capture) return;
    await tester.runAsync(() => File('${_dir.path}/kareler.json')
        .writeAsString(jsonEncode({'frameMs': _frame.inMilliseconds, 'frames': _captions})));
  }
}

const _root = ValueKey('video-root');

class _App {
  _App(this.user, this.store);

  final _User user;
  final _Store store;
}

Future<_App> _pump(WidgetTester tester, {required int lives}) async {
  tester.view.physicalSize = _phone * _ratio;
  tester.view.devicePixelRatio = _ratio;
  tester.view.padding = const FakeViewPadding(top: 62 * _ratio, bottom: 34 * _ratio);
  addTearDown(tester.view.reset);
  PremiumAvatarGuide.reset();
  SignedImageCache.resetSession();
  SignedImageCache.http = Dio()..httpClientAdapter = _NotModified();

  // Avatarlar diskteki önbellekte: pencere açılınca beklemeden görünür.
  final temp = await tester.runAsync(() async {
    _blank = await _plainPng();
    final dir = await Directory.systemTemp.createTemp('rehber');
    final cache = Directory('${dir.path}/signed_images')..createSync();
    for (final (name, file) in [..._free, ..._premium]) {
      final key = SignedImageCache.objectKeyOf(_url(name))
          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      File('${cache.path}/$key').writeAsBytesSync(_bytes(file));
    }
    File('${dir.path}/fox.webp').writeAsBytesSync(_bytes('01-fuchs'));
    return dir;
  });
  SignedImageCache.directory = temp!;
  addTearDown(() => temp.deleteSync(recursive: true));

  final scoreProvider = ScoreWithLivesProvider()
    ..setScoreWithLives(_score(lives: lives));
  final user = _User(scoreProvider, _score(lives: lives));
  final store = _Store(() {
    user.premium = true;
    user.score = _score(lives: lives)..isPremium = true;
    scoreProvider.setScoreWithLives(user.score);
  });

  Widget game() => Builder(
        builder: (context) => Scaffold(
          backgroundColor: const Color(0xFF041227),
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ÇIK'),
            ),
          ),
        ),
      );

  await tester.pumpWidget(RepaintBoundary(
    key: _root,
    child: MultiProvider(
      providers: [
        Provider<UserService>.value(value: user),
        Provider<KartyService>.value(value: _Karty()),
        Provider<LocalFileService>(create: (_) => LocalFileService()),
        Provider<PremiumStore>.value(value: store),
        ChangeNotifierProvider.value(value: scoreProvider),
        ChangeNotifierProvider(
          create: (_) => UserProvider()
            ..setUser(User(
              userId: 'preview',
              firstName: 'Deniz',
              lastName: '',
              displayName: 'Deniz',
              profilePhotoUrl: '${temp.path}/fox.webp',
              userNickname: 'deniz',
              userName: 'preview',
              userRank: 3,
            )),
        ),
        ChangeNotifierProvider(create: (_) => ProfileLearningStatsProvider()),
        ChangeNotifierProvider(create: (_) => KartyPathProvider(_Karty())),
        ChangeNotifierProvider<KartyProvider>(create: (_) => _Cards()),
        ChangeNotifierProvider<ArticlePracticeProvider>(
          create: (_) => _Articles(),
        ),
        ChangeNotifierProvider(create: (_) => QuestsProvider(_Quests())),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('tr'),
        // Uygulamanın teması (`main.dart`): mesaj şeridinin yazısı Rubik.
        theme: ThemeData(
          fontFamily: AppTypography.family,
          textTheme: AppTypography.textTheme,
        ),
        routes: {
          '/kartyquiz': (_) => game(),
          '/kartyreview': (_) => game(),
          '/articlepractice': (_) => game(),
        },
        home: NavbarWidget(),
      ),
    ),
  ));
  // Avatarlar ve profil resmi bellekte: pencere ve profil beklemeden çizer.
  await tester.runAsync(() async {
    final context = tester.element(find.byType(NavbarWidget));
    for (final (name, _) in [..._free, ..._premium]) {
      await precacheImage(CachedSignedImage(_url(name)), context);
    }
    await precacheImage(FileImage(File('${temp.path}/fox.webp')), context);
    await SignedImageCache.whenRefreshed();
  });
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);
  return _App(user, store);
}

Finder _navItem(String label) => find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == label);

Finder _currentNode() => find.byWidgetPredicate((widget) =>
    widget is Semantics &&
    (widget.properties.label?.endsWith('DEVAM ET') ?? false));

/// Profil resminin köşesindeki kalem (adın yanındaki kalem değil).
Finder _photoButton() => find.descendant(
    of: find.byWidgetPredicate((widget) =>
        widget is Semantics &&
        widget.properties.label == 'Profil resmini değiştir'),
    matching: find.byType(DepthPressableButton));

bool _saveEnabled(WidgetTester tester) => tester
    .widget<DepthPressableButton>(find.byKey(const ValueKey('avatar-save')))
    .enabled;

/// Satın alma yalnız iPhone'da: sayfa geçişleri ve mağaza adı oradaki gibi.
final _iPhone = TargetPlatformVariant.only(TargetPlatform.iOS);

void main() {
  setUpAll(loadPreviewFonts);

  testWidgets('Premium sekmesinden alınınca profile geçilir, pencere açılır',
      (tester) async {
    final app = await _pump(tester, lives: 3);
    final film = _Film(tester, '1-premium-sekmesi');

    film.caption('Ana sayfa');
    await film.roll(const Duration(milliseconds: 900));
    film.caption('Alt menüde Premium');
    await film.tap(_navItem('Premium'));
    await film.roll(const Duration(milliseconds: 1500));
    film.caption('DEVAM ET');
    await film.tap(find.text('DEVAM ET'));
    await film.roll(const Duration(milliseconds: 1200));
    film.caption('Satın al');
    await film.tap(find.text('7 GÜN ÜCRETSİZ DENE'));
    film.caption('Burada App Store onay penceresi açılır (videoda yok)');
    await film.roll(_Store.appStoreSheet);
    expect(app.store.purchases, 1);

    film.caption('Premium ekranı kapanır, hoş geldin mesajı');
    await film.roll(PremiumAvatarGuide.settle);
    film.caption('Alt menüde Profil\'e basılır');
    await film.roll(const Duration(milliseconds: 870));
    expect(find.byType(ProfileScreen), findsOneWidget);
    film.caption('Profil resminin kalemi zıplar ve basılır');
    await film.roll(const Duration(milliseconds: 920));
    film.caption('Profil resmi penceresi: premium avatarlar açık');
    await film.roll(const Duration(milliseconds: 2600));

    expect(find.byType(AvatarSheet), findsOneWidget);
    // Kullanıcı henüz seçmedi: şu anki resim seçili, KAYDET kapalı.
    expect(_saveEnabled(tester), isFalse);
    await film.close();
    expect(tester.takeException(), isNull);
  }, variant: _iPhone);

  testWidgets('premium avatara dokunup alınınca o avatar seçili gelir',
      (tester) async {
    final app = await _pump(tester, lives: 3);
    final film = _Film(tester, '2-premium-avatar');

    film.caption('Profil');
    await film.tap(_navItem('Profil'));
    await film.roll(const Duration(milliseconds: 700));
    film.caption('Profil resmine dokunulur');
    await film.tap(_photoButton());
    await film.roll(const Duration(milliseconds: 1200));
    film.caption('Kilitli premium avatar: kaplan');
    await film.tap(find.byKey(ValueKey('avatar-${_key('tiger')}')));
    await film.roll(const Duration(milliseconds: 1400));
    film.caption('Satın al');
    await film.tap(find.text('DEVAM ET'));
    await film.roll(const Duration(milliseconds: 900));
    await film.tap(find.text('7 GÜN ÜCRETSİZ DENE'));
    film.caption('Burada App Store onay penceresi açılır (videoda yok)');
    await film.roll(_Store.appStoreSheet);
    expect(app.store.purchases, 1);

    film.caption('Premium ekranı kapanır, hoş geldin mesajı');
    await film.roll(PremiumAvatarGuide.settle);
    film.caption('Profil resminin kalemi zıplar ve basılır');
    await film.roll(const Duration(milliseconds: 1370));
    film.caption('Pencere: kaplan seçili, KAYDET açık');
    await film.roll(const Duration(milliseconds: 2600));

    expect(find.byType(AvatarSheet), findsOneWidget);
    expect(_saveEnabled(tester), isTrue);
    // Kendiliğinden kaydedilmez: kararı kullanıcı verir.
    expect(app.user.current, _key('fox'));
    await film.close();
    expect(tester.takeException(), isNull);
  }, variant: _iPhone);

  testWidgets('bilet bitince alınırsa geçiş oyundan dönüşte', (tester) async {
    final app = await _pump(tester, lives: 0);
    final film = _Film(tester, '3-bilet-bitti');

    film.caption('Bilet yok, desteye dokunulur');
    await film.roll(const Duration(milliseconds: 600));
    await film.tap(_currentNode());
    await film.roll(const Duration(milliseconds: 1200));
    film.caption('Bilet penceresinden Premium');
    await film.tap(find.text('BİLETİN HİÇ BİTMESİN'));
    await film.roll(const Duration(milliseconds: 1400));
    await film.tap(find.text('DEVAM ET'));
    await film.roll(const Duration(milliseconds: 900));
    await film.tap(find.text('7 GÜN ÜCRETSİZ DENE'));
    film.caption('Burada App Store onay penceresi açılır (videoda yok)');
    await film.roll(_Store.appStoreSheet);
    expect(app.store.purchases, 1);

    film.caption('Ana sayfada kalınır: kullanıcı oynamak istiyordu');
    await film.roll(const Duration(milliseconds: 1600));
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(AvatarSheet), findsNothing);

    film.caption('Desteye dokunulur, oyun açılır');
    await film.tap(_currentNode());
    await film.roll(const Duration(milliseconds: 1500));
    expect(find.text('ÇIK'), findsOneWidget);
    film.caption('Oyun (videoda temsilî ekran)');
    await film.roll(const Duration(milliseconds: 600));
    film.caption('Oyundan çıkılır');
    await film.tap(find.text('ÇIK'));
    await film.roll(const Duration(milliseconds: 1500));
    film.caption('Alt menüde Profil\'e basılır');
    await film.roll(const Duration(milliseconds: 870));
    film.caption('Profil resminin kalemi zıplar ve basılır');
    await film.roll(const Duration(milliseconds: 920));
    film.caption('Profil resmi penceresi: premium avatarlar açık');
    await film.roll(const Duration(milliseconds: 2600));

    expect(find.byType(AvatarSheet), findsOneWidget);
    await film.close();
    expect(tester.takeException(), isNull);
  }, variant: _iPhone);

  testWidgets('pencereyi kendisi açan kişide oyundan dönüşte geçiş olmaz',
      (tester) async {
    await _pump(tester, lives: 0);
    PremiumAvatarGuide.deferUntilAfterGame();
    await tester.tap(_navItem('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(_photoButton());
    await tester.pumpAndSettle();
    expect(find.byType(AvatarSheet), findsOneWidget);
    expect(PremiumAvatarGuide.startDeferred(), isFalse);
  });

  testWidgets('azaltılmış harekette pencere beklemeden açılır',
      (tester) async {
    await _pump(tester, lives: 3);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    PremiumAvatarGuide.start();
    await tester.pump(PremiumAvatarGuide.settle);
    await tester.pump(PremiumAvatarGuide.tabLight);
    await tester.pump(PremiumAvatarGuide.tabPress);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(AvatarSheet), findsOneWidget);
  });
}
