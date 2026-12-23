import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/avatar_sheet.dart';

import 'helpers/preview_fonts.dart';

/// Profil resmi penceresi (22 Ara 2026). Önizleme:
/// `AVATAR_CAPTURE=true AVATAR_DIR=<Stelinda-Avatarlar/yayin>
///   flutter test --update-goldens test/avatar_sheet_preview_test.dart`.
/// Davranış testleri her koşuda, resimsiz çalışır.
final _capture = Platform.environment['AVATAR_CAPTURE'] == 'true';
final _dir = Platform.environment['AVATAR_DIR'] ?? '';

const _phone = Size(402, 874);

const _files = [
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

/// Premium avatarlar (23 Ara 2026); zemin resmin içinde.
const _premiumFiles = [
  ('tiger', 'P1-tiger'),
  ('koala', 'P2-koala'),
  ('dog', 'P3-dog'),
  ('polarbear', 'P4-polarbear'),
];

String _key(String name) => 'avatars/v1/$name.webp';

/// Resimsiz davranış testleri için 1 × 1 saydam PNG.
final _blank = MemoryImage(Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]));

List<AvatarChoice> _choices({bool real = false, bool premium = false}) => [
      for (final (name, file) in _files)
        AvatarChoice(
          key: _key(name),
          image: real
              ? MemoryImage(File('$_dir/$file.webp').readAsBytesSync())
              : _blank,
        ),
      if (premium)
        for (final (name, file) in _premiumFiles)
          AvatarChoice(
            key: _key(name),
            premium: true,
            image: real
                ? MemoryImage(File('$_dir/$file.webp').readAsBytesSync())
                : _blank,
          ),
    ];

Future<void> _capturePreview(WidgetTester tester,
    {required String current,
    required bool premiumUser,
    required String golden,
    String? select}) async {
  await _setPhone(tester);
  final choices = _choices(real: true, premium: true);
  await tester.pumpWidget(_host(AvatarSheet(
    choices: choices,
    currentKey: _key(current),
    choose: (_) async {},
    isPremiumUser: premiumUser,
    openPremium: (_) {},
  )));
  await tester.runAsync(() async {
    for (final c in choices) {
      await precacheImage(c.image, tester.element(find.byType(AvatarSheet)));
    }
  });
  if (select != null) {
    final tile = find.byKey(ValueKey('avatar-${_key(select)}'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    // KAYDET'in açılması 180 ms'lik bir geçiş: ilk kare başlatır.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  await tester.pump(const Duration(milliseconds: 100));
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
}

Widget _host(Widget sheet) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('tr'),
      home: Scaffold(
        backgroundColor: const Color(0xFF041227),
        body: Stack(
          children: [
            // Pencerenin arkasındaki karartma.
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            ),
            Align(alignment: Alignment.bottomCenter, child: sheet),
          ],
        ),
      ),
    );

Future<void> _setPhone(WidgetTester tester) async {
  tester.view.physicalSize = _phone * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(loadPreviewFonts);

  testWidgets('önizleme: tilki seçili', (tester) async {
    await _setPhone(tester);
    final choices = _choices(real: true);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: choices,
      currentKey: _key('fox'),
      choose: (_) async {},
    )));
    await tester.runAsync(() async {
      for (final c in choices) {
        await precacheImage(c.image, tester.element(find.byType(AvatarSheet)));
      }
    });
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/avatar_sheet_preview.png'));
  }, skip: !_capture);

  testWidgets('önizleme: premium üye, kaplan seçili', (tester) async {
    await _capturePreview(tester,
        current: 'tiger',
        premiumUser: true,
        golden: 'goldens/avatar_sheet_premium_member.png');
  }, skip: !_capture);

  testWidgets('önizleme: ücretsiz kullanıcı, premium satırı', (tester) async {
    await _capturePreview(tester,
        current: 'fox',
        premiumUser: false,
        golden: 'goldens/avatar_sheet_premium_free_user.png');
  }, skip: !_capture);

  testWidgets('önizleme: premium üye koalayı seçti (KAYDET açık)', (tester) async {
    await _capturePreview(tester,
        current: 'tiger',
        premiumUser: true,
        select: 'koala',
        golden: 'goldens/avatar_sheet_premium_member_changed.png');
  }, skip: !_capture);

  testWidgets('önizleme: liste iniyor', (tester) async {
    await _setPhone(tester);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: null,
      currentKey: null,
      choose: (_) async {},
    )));
    await tester.pump(const Duration(seconds: 1));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/avatar_sheet_loading.png'));
  }, skip: !_capture);

  testWidgets('avatara dokununca kaydedilir ve pencere kapanır', (tester) async {
    await _setPhone(tester);
    String? saved;
    Object? popped;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('tr'),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                popped = await showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AvatarSheet(
                    choices: _choices(),
                    currentKey: _key('fox'),
                    choose: (key) async => saved = key,
                                ),
                );
              },
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('avatar-${_key('panda')}')));
    await tester.pumpAndSettle();
    // Dokunmak yalnız seçer; kayıt KAYDET'le.
    expect(saved, isNull);
    expect(find.byType(AvatarSheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('avatar-save')));
    await tester.pumpAndSettle();
    expect(saved, _key('panda'));
    expect(popped, true);
    expect(find.byType(AvatarSheet), findsNothing);
  });

  testWidgets('seçim değişmeden KAYDET kapalı; değişince açılır', (tester) async {
    await _setPhone(tester);
    var calls = 0;
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(),
      currentKey: _key('fox'),
      choose: (_) async => calls++,
    )));
    bool saveEnabled() => tester
        .widget<DepthPressableButton>(find.byKey(const ValueKey('avatar-save')))
        .enabled;

    // Açılışta seçili olan şu anki resim: kaydedilecek bir şey yok.
    expect(saveEnabled(), isFalse);
    await tester.tap(find.byKey(const ValueKey('avatar-save')),
        warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(AvatarSheet), findsOneWidget);

    // Başka bir avatar seçilince açılır.
    await tester.tap(find.byKey(ValueKey('avatar-${_key('panda')}')));
    await tester.pump();
    expect(saveEnabled(), isTrue);

    // Şu anki resme geri dönülünce yine kapanır.
    await tester.tap(find.byKey(ValueKey('avatar-${_key('fox')}')));
    await tester.pump();
    expect(saveEnabled(), isFalse);
  });

  testWidgets('liste inerken KAYDET kapalı', (tester) async {
    await _setPhone(tester);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: null,
      currentKey: null,
      choose: (_) async {},
    )));
    await tester.pump(const Duration(seconds: 1));
    expect(
        tester
            .widget<DepthPressableButton>(
                find.byKey(const ValueKey('avatar-save')))
            .enabled,
        isFalse);
  });

  testWidgets('ücretsiz kullanıcı premium avatara dokununca premium ekranı açılır',
      (tester) async {
    await _setPhone(tester);
    var opened = 0;
    String? tapped;
    String? saved;
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(premium: true),
      currentKey: _key('fox'),
      choose: (key) async => saved = key,
      isPremiumUser: false,
      openPremium: (key) {
        opened++;
        tapped = key;
      },
    )));
    await tester.ensureVisible(find.byKey(ValueKey('avatar-${_key('tiger')}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('avatar-${_key('tiger')}')));
    await tester.pumpAndSettle();
    expect(opened, 1);
    // Premium alınınca bu avatar seçili gelsin diye dokunulan bildirilir.
    expect(tapped, _key('tiger'));
    // Seçim değişmedi: KAYDET kapalı, kaydedilmez.
    expect(
        tester
            .widget<DepthPressableButton>(
                find.byKey(const ValueKey('avatar-save')))
            .enabled,
        isFalse);
    expect(saved, isNull);
  });

  testWidgets('premium üye premium avatarı seçip kaydedebilir', (tester) async {
    await _setPhone(tester);
    var opened = 0;
    String? saved;
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(premium: true),
      currentKey: _key('fox'),
      choose: (key) async => saved = key,
      isPremiumUser: true,
      openPremium: (_) => opened++,
    )));
    await tester.ensureVisible(find.byKey(ValueKey('avatar-${_key('koala')}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('avatar-${_key('koala')}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('avatar-save')));
    await tester.pumpAndSettle();
    expect(opened, 0);
    expect(saved, _key('koala'));
  });

  group('premium alınınca (rehberli geçiş)', () {
    testWidgets('dokunulan premium avatar seçili gelir, KAYDET açık',
        (tester) async {
      await _setPhone(tester);
      String? saved;
      await tester.pumpWidget(_host(AvatarSheet(
        choices: _choices(premium: true),
        currentKey: _key('fox'),
        initialKey: _key('koala'),
        revealPremium: true,
        isPremiumUser: true,
        choose: (key) async => saved = key,
      )));
      await tester.pumpAndSettle();
      final save = tester.widget<DepthPressableButton>(
          find.byKey(const ValueKey('avatar-save')));
      expect(save.enabled, isTrue);
      // Kendiliğinden kaydedilmez: kararı kullanıcı verir.
      expect(saved, isNull);
      await tester.tap(find.byKey(const ValueKey('avatar-save')));
      await tester.pumpAndSettle();
      expect(saved, _key('koala'));
    });

    testWidgets('liste sonradan inince de seçili gelir', (tester) async {
      await _setPhone(tester);
      final choices = ValueNotifier<List<AvatarChoice>?>(null);
      await tester.pumpWidget(_host(ValueListenableBuilder<List<AvatarChoice>?>(
        valueListenable: choices,
        builder: (context, value, _) => AvatarSheet(
          choices: value,
          currentKey: value == null ? null : _key('fox'),
          initialKey: _key('tiger'),
          revealPremium: true,
          isPremiumUser: value != null,
          choose: (_) async {},
        ),
      )));
      await tester.pump();
      choices.value = _choices(premium: true);
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<DepthPressableButton>(
                  find.byKey(const ValueKey('avatar-save')))
              .enabled,
          isTrue);
    });

    testWidgets('liste sığmazsa premium satırı görünür kaydırılır',
        (tester) async {
      // Bugünkü 16 avatar telefonlarda sığıyor; liste büyür ya da ekran
      // kısa kalırsa (yatay pencere, büyük yazı) premium satırı KAYDET'in
      // altında kalmasın.
      await _setPhone(tester);
      tester.view.physicalSize = const Size(402, 470) * 3;
      await tester.pumpWidget(_host(AvatarSheet(
        choices: _choices(premium: true),
        currentKey: _key('fox'),
        revealPremium: true,
        isPremiumUser: true,
        choose: (_) async {},
      )));
      await tester.pumpAndSettle();
      final tiger = tester.getRect(find.byKey(ValueKey('avatar-${_key('tiger')}')));
      final save = tester.getRect(find.byKey(const ValueKey('avatar-save')));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(tiger.top, greaterThanOrEqualTo(0));
      // Premium karoları KAYDET'in üstünde, ekranın içinde.
      expect(tiger.bottom, lessThanOrEqualTo(save.top));
      expect(tiger.bottom, lessThanOrEqualTo(screen.height));
    });

    testWidgets('premium değilse dokunulan premium avatar seçilmez',
        (tester) async {
      await _setPhone(tester);
      await tester.pumpWidget(_host(AvatarSheet(
        choices: _choices(premium: true),
        currentKey: _key('fox'),
        initialKey: _key('koala'),
        isPremiumUser: false,
        choose: (_) async {},
      )));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<DepthPressableButton>(
                  find.byKey(const ValueKey('avatar-save')))
              .enabled,
          isFalse);
    });
  });

  testWidgets('fotoğraf yükleme düğmesi yok (yalnız avatar)', (tester) async {
    await _setPhone(tester);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(premium: true),
      currentKey: _key('fox'),
      choose: (_) async {},
    )));
    expect(find.byKey(const ValueKey('avatar-upload-photo')), findsNothing);
    expect(find.byIcon(Icons.photo_camera_rounded), findsNothing);
  });

  testWidgets('karonun yüzü kare: resim alttan kesilmez', (tester) async {
    // 23 Ara 2026: dudak yüzün içinden ayrılınca resmin alt %14'ü kesiliyordu
    // (premium avatarın kıyafeti görünmüyordu).
    await _setPhone(tester);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(premium: true),
      currentKey: _key('fox'),
      choose: (_) async {},
    )));
    for (final name in ['fox', 'tiger']) {
      final tile = find.byKey(ValueKey('avatar-${_key(name)}'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      final image = tester.getSize(
          find.descendant(of: tile, matching: find.byType(Image)));
      expect(image.width, closeTo(image.height, 0.01), reason: name);
      // Dudak yüzün altında: karonun boyu yüzden uzun.
      expect(tester.getSize(tile).height, greaterThan(image.height + 5));
    }
  });

  testWidgets('kaydedilemezse pencere açık kalır, uyarı çıkar', (tester) async {
    await _setPhone(tester);
    await tester.pumpWidget(_host(AvatarSheet(
      choices: _choices(),
      currentKey: _key('fox'),
      choose: (_) async => throw Exception('ağ yok'),
    )));
    await tester.tap(find.byKey(ValueKey('avatar-${_key('cat')}')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('avatar-save')));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarSheet), findsOneWidget);
    expect(find.text('Profil resmi kaydedilemedi. Tekrar dene.'), findsOneWidget);
  });
}
