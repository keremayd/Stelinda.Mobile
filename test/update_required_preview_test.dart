import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/ui/screens/update_required_screen.dart';

import 'helpers/preview_fonts.dart';

/// "Yeni sürüm hazır" ekranı gerçek boyutta, üç dilde (23 Ara 2026).
///
///   UPDATE_CAPTURE=true UPDATE_OUT=<klasör>
///   flutter test test/update_required_preview_test.dart
final _capture = Platform.environment['UPDATE_CAPTURE'] == 'true';
final _out = Platform.environment['UPDATE_OUT'] ?? '';

void main() {
  setUpAll(loadPreviewFonts);

  for (final lang in ['tr', 'en', 'sq']) {
    testWidgets('güncelleme ekranı $lang', (tester) async {
      const phone = Size(402, 874);
      await tester.binding.setSurfaceSize(phone);
      tester.view.physicalSize = phone * 2;
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 62 * 2, bottom: 34 * 2);
      addTearDown(tester.view.reset);
      const root = ValueKey('root');
      await tester.pumpWidget(RepaintBoundary(
        key: root,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale(lang),
          home: const UpdateRequiredScreen(
            requirement: (installed: '1.2.0', required: '1.3.0'),
          ),
        ),
      ));
      await tester.pump();
      await precachePreviewImages(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      final png = await tester.runAsync(() async {
        final image = await tester
            .renderObject<RenderRepaintBoundary>(find.byKey(root))
            .toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      await tester.runAsync(() async {
        await Directory(_out).create(recursive: true);
        await File('$_out/guncelleme-$lang.png').writeAsBytes(png!);
      });
    }, skip: !_capture);
  }
}
