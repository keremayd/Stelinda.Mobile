import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/app_button_style.dart';
import 'package:stelinda/ui/widgets/Buttons/secondary_action_button.dart';
import 'package:stelinda/ui/widgets/league_badge_mark.dart';
import 'package:stelinda/ui/widgets/league_member_sheet.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';

import 'helpers/preview_fonts.dart';

/// Ligde başka birine dokununca açılan pencerenin yerleşim taslakları
/// (23 Ara 2026, kullanıcı: "profil resmi, isim de görünür olmalı").
/// Uygulamaya dokunmaz; yalnız çizim.
///
/// `CONCEPTS_CAPTURE=true AVATAR_DIR=<Stelinda-Avatarlar/yayin>
///   flutter test --update-goldens test/league_member_concepts_preview_test.dart`
final _capture = Platform.environment['CONCEPTS_CAPTURE'] == 'true';
final _dir = Platform.environment['AVATAR_DIR'] ?? '';

const _phone = Size(402, 874);

const _bg = Color(0xFF041227);
const _lip = Color(0xFF0B2143);
const _handle = Color(0xFF163258);
const _muted = Color(0xFF8FA0B5);
const _panel = Color(0xFF0C2244);
const _tileFace = Color(0xFF163258);
const _tileBase = Color(0xFF0B2143);

// Örnek kişi (gerçek hesap değil).
const _name = 'Deniz';
const _rank = 3;
const _points = 120;
const _streak = 34;
const _league = 'mars';

late ImageProvider _avatar;

/// Pencerenin kabuğu: üstte dudak, tutamak, kaydırılabilir içerik.
Widget _sheet(double s, List<Widget> children) => Material(
      type: MaterialType.transparency,
      child: Container(
        decoration: BoxDecoration(
          color: _lip,
          borderRadius: BorderRadius.vertical(top: Radius.circular(56 * s)),
        ),
        padding: EdgeInsets.only(top: 10 * s),
        child: Container(
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(56 * s)),
          ),
          padding: EdgeInsets.fromLTRB(40 * s, 22 * s, 40 * s, 40 * s),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96 * s,
                height: 10 * s,
                decoration: BoxDecoration(
                  color: _handle,
                  borderRadius: BorderRadius.circular(5 * s),
                ),
              ),
              SizedBox(height: 34 * s),
              ...children,
            ],
          ),
        ),
      ),
    );

/// Avatar penceresindeki karonun aynısı, basılmaz (durağan).
Widget _avatarTile(double tile) {
  final depth = AppButtonStyle.resolve(
    width: tile,
    totalHeight: tile,
    legacyRadius: tile * 28 / 157,
    legacyDepth: tile * 8 / 151,
  ).depth;
  final face = AppButtonStyle.resolve(
    width: tile,
    totalHeight: tile + depth,
    legacyRadius: tile * 28 / 157,
    legacyDepth: depth,
    roundedDepthOverride: depth,
  );
  final radius = BorderRadius.circular(face.radius);
  return SizedBox(
    width: tile,
    height: tile + depth,
    child: Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: depth,
        height: face.faceHeight,
        child: DecoratedBox(
            decoration: BoxDecoration(color: _tileBase, borderRadius: radius)),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: face.faceHeight,
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: _tileFace,
            child: Image(image: _avatar, fit: BoxFit.cover),
          ),
        ),
      ),
    ]),
  );
}

Widget _name46(double s, {TextAlign align = TextAlign.center}) => Text(
      _name,
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontFamily: AppTypography.displayFamily,
        fontSize: 46 * s,
        fontWeight: AppTypography.heading,
        height: 1.1,
      ),
    );

TextStyle _mutedStyle(double s, [double size = 26]) => TextStyle(
      color: _muted,
      fontFamily: AppTypography.family,
      fontSize: size * s,
      fontWeight: AppTypography.caption,
      height: 1.15,
    );

Widget _streakLine(double s) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        QuestIcon(questKey: 'streak_three', size: 32 * s),
        SizedBox(width: 6 * s),
        Text('$_streak gün', style: _mutedStyle(s)),
      ],
    );

Widget _rankLine(double s) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TrophyIcon(size: 30 * s),
        SizedBox(width: 8 * s),
        Text('$_rank. sıra · $_points puan', style: _mutedStyle(s)),
      ],
    );

Widget _cancel(double s) => SizedBox(
      width: 670 * s,
      height: 80 * s,
      child: Center(
        child: Text(
          'Vazgeç',
          style: TextStyle(
            color: _muted,
            fontFamily: AppTypography.family,
            fontSize: 28 * s,
            fontWeight: AppTypography.action,
          ),
        ),
      ),
    );

Widget _sideBySide(double s) {
  final half = (670 - 22) / 2 * s;
  return Padding(
    padding: EdgeInsets.only(bottom: 18 * s),
    child: Row(children: [
      SecondaryActionButton(
          text: 'Bildir', scale: s, width: half, onPressed: () {}),
      SizedBox(width: 22 * s),
      SecondaryActionButton(
          text: 'Engelle', scale: s, width: half, onPressed: () {}),
    ]),
  );
}

List<Widget> _stacked(double s) => [
      for (final text in ['Bildir', 'Engelle'])
        Padding(
          padding: EdgeInsets.only(bottom: 18 * s),
          child: SecondaryActionButton(
              text: text, scale: s, width: 670 * s, onPressed: () {}),
        ),
    ];

/// A: ortada büyük karo, ad, altında seri ve lig satırı; eylemler yan yana.
Widget _optionA(double s) => _sheet(s, [
      _avatarTile(236 * s),
      SizedBox(height: 26 * s),
      _name46(s),
      SizedBox(height: 14 * s),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _rankLine(s),
          SizedBox(width: 26 * s),
          _streakLine(s),
        ],
      ),
      SizedBox(height: 44 * s),
      _sideBySide(s),
      _cancel(s),
    ]);

/// B: lig satırının büyütülmüşü; karo solda, ad ve bilgiler sağda;
/// eylemler alt alta.
Widget _optionB(double s) => _sheet(s, [
      Row(
        children: [
          _avatarTile(170 * s),
          SizedBox(width: 32 * s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _name46(s, align: TextAlign.start),
                SizedBox(height: 12 * s),
                _rankLine(s),
                SizedBox(height: 8 * s),
                _streakLine(s),
              ],
            ),
          ),
        ],
      ),
      SizedBox(height: 40 * s),
      ..._stacked(s),
      _cancel(s),
    ]);

/// C: ortada karo ve ad, altında duraklatma penceresinin sayı paneli
/// (sıra, lig puanı, seri); eylemler yan yana.
Widget _optionC(double s) {
  Widget cell(Widget icon, String value, String label) => Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 48 * s, child: Center(child: icon)),
          SizedBox(height: 12 * s),
          Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: Colors.white,
              fontFamily: AppTypography.family,
              fontSize: 34 * s,
              fontWeight: AppTypography.number,
              height: 1,
            ),
          ),
          SizedBox(height: 8 * s),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: _muted,
              fontFamily: AppTypography.family,
              fontSize: 18 * s,
              fontWeight: AppTypography.caption,
              letterSpacing: 0.5 * s,
              height: 1,
            ),
          ),
        ]),
      );
  return _sheet(s, [
    _avatarTile(204 * s),
    SizedBox(height: 24 * s),
    _name46(s),
    SizedBox(height: 32 * s),
    Container(
      width: 670 * s,
      padding: EdgeInsets.symmetric(vertical: 22 * s, horizontal: 10 * s),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(30 * s),
      ),
      child: Row(children: [
        cell(TrophyIcon(size: 46 * s), '$_rank.', 'SIRA'),
        cell(LeagueBadgeMark(leagueKey: _league, size: 48 * s), '$_points',
            'LİG PUANI'),
        cell(QuestIcon(questKey: 'streak_three', size: 48 * s), '$_streak',
            'GÜNLÜK SERİ'),
      ]),
    ),
    SizedBox(height: 40 * s),
    _sideBySide(s),
    _cancel(s),
  ]);
}

Widget _host(Widget Function(double s) sheet) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('tr'),
      home: Scaffold(
        backgroundColor: _bg,
        body: Builder(builder: (context) {
          final s = MediaQuery.sizeOf(context).width / 750;
          return Stack(children: [
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
            ),
            Align(alignment: Alignment.bottomCenter, child: sheet(s)),
          ]);
        }),
      ),
    );

Future<void> _shot(WidgetTester tester, Widget Function(double s) sheet,
    String golden) async {
  tester.view.physicalSize = _phone * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_host(sheet));
  await tester.runAsync(() async {
    await precacheImage(_avatar, tester.element(find.byType(Scaffold)));
  });
  await tester.pump(const Duration(milliseconds: 100));
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
}

void main() {
  setUpAll(() async {
    await loadPreviewFonts();
    if (_capture) {
      _avatar = MemoryImage(File('$_dir/01-fuchs.webp').readAsBytesSync());
    }
  });

  testWidgets('bugün', (tester) async {
    await _shot(
      tester,
      (_) => LeagueMemberSheetPanel(name: _name, onDone: (_) {}),
      'goldens/league_member_concept_0_bugun.png',
    );
  }, skip: !_capture);

  testWidgets('A', (tester) async {
    await _shot(tester, _optionA, 'goldens/league_member_concept_a.png');
  }, skip: !_capture);

  testWidgets('B', (tester) async {
    await _shot(tester, _optionB, 'goldens/league_member_concept_b.png');
  }, skip: !_capture);

  testWidgets('C', (tester) async {
    await _shot(tester, _optionC, 'goldens/league_member_concept_c.png');
  }, skip: !_capture);
}
