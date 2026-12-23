import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/l10n/app_localizations.dart';
import 'package:stelinda/services/app_version_check.dart';
import 'package:stelinda/ui/screens/update_required_screen.dart';

/// Zorunlu güncelleme (23 Ara 2026): sürüm karşılaştırması, sunucuya
/// ulaşılamayınca engellememe ve kökteki kilit ekranı.
void main() {
  group('isOlder', () {
    test('küçük sürüm eski sayılır', () {
      expect(AppVersionCheck.isOlder('1.2.0', '1.3.0'), isTrue);
      expect(AppVersionCheck.isOlder('1.2.9', '1.3'), isTrue);
      expect(AppVersionCheck.isOlder('0.9.9', '1.0.0'), isTrue);
      expect(AppVersionCheck.isOlder('1.2', '1.2.1'), isTrue);
    });

    test('eşit ya da yeni sürüm eski değil', () {
      expect(AppVersionCheck.isOlder('1.3.0', '1.3.0'), isFalse);
      expect(AppVersionCheck.isOlder('1.3.0+9', '1.3.0'), isFalse);
      expect(AppVersionCheck.isOlder('1.10.0', '1.9.0'), isFalse);
      expect(AppVersionCheck.isOlder('2.0.0', '1.9.9'), isFalse);
    });

    test('okunamayan sürüm kimseyi engellemez', () {
      expect(AppVersionCheck.isOlder('1.2.0', 'yeni'), isFalse);
      expect(AppVersionCheck.isOlder('abc', '1.3.0'), isFalse);
      expect(AppVersionCheck.isOlder('1.2.0', ''), isFalse);
    });
  });

  group('check', () {
    AppVersionCheck make({
      required Future<String?> Function() minimum,
      String installed = '1.2.0',
      bool enabled = true,
    }) =>
        AppVersionCheck(
          baseUrl: 'http://localhost/',
          fetchMinimum: minimum,
          installedVersion: () async => installed,
          enabled: enabled,
        );

    test('eskiyse iki sürümü döner', () async {
      final result = await make(minimum: () async => '1.3.0').check();
      expect(result, (installed: '1.2.0', required: '1.3.0'));
    });

    test('sınır yoksa ya da güncelse null', () async {
      expect(await make(minimum: () async => null).check(), isNull);
      expect(await make(minimum: () async => '  ').check(), isNull);
      expect(await make(minimum: () async => '1.2.0').check(), isNull);
    });

    test('sunucuya ulaşılamazsa engellemez', () async {
      final result =
          await make(minimum: () async => throw Exception('ağ yok')).check();
      expect(result, isNull);
    });

    test('kapalıysa sunucuya hiç sormaz', () async {
      var asked = false;
      final result = await make(
        minimum: () async {
          asked = true;
          return '9.0.0';
        },
        enabled: false,
      ).check();
      expect(result, isNull);
      expect(asked, isFalse);
    });
  });

  group('AppUpdateGate', () {
    Widget app(AppVersionCheck check) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('tr'),
          builder: (context, child) =>
              AppUpdateGate(check: check, child: child!),
          home: const Scaffold(body: Text('ana sayfa')),
        );

    testWidgets('eski sürümde ekran gelir ve alttakini örter', (tester) async {
      await tester.pumpWidget(app(AppVersionCheck(
        baseUrl: 'http://localhost/',
        fetchMinimum: () async => '1.3.0',
        installedVersion: () async => '1.2.0',
        enabled: true,
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Yeni sürüm hazır'), findsOneWidget);
      expect(find.text('Güncelle'), findsOneWidget);
      expect(
        find.text('Yüklü sürüm 1.2.0 · Gerekli sürüm 1.3.0'),
        findsOneWidget,
      );
      // Alttaki uygulama dokunulmaz: dokunuş ekranda kalır.
      expect(find.text('ana sayfa').hitTestable(), findsNothing);
    });

    testWidgets('güncel sürümde ekran gelmez', (tester) async {
      await tester.pumpWidget(app(AppVersionCheck(
        baseUrl: 'http://localhost/',
        fetchMinimum: () async => '1.2.0',
        installedVersion: () async => '1.2.0',
        enabled: true,
      )));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Yeni sürüm hazır'), findsNothing);
      expect(find.text('ana sayfa').hitTestable(), findsOneWidget);
    });

    testWidgets('cevap gelene kadar uygulama kullanılır', (tester) async {
      final answer = Completer<String?>();
      await tester.pumpWidget(app(AppVersionCheck(
        baseUrl: 'http://localhost/',
        fetchMinimum: () => answer.future,
        installedVersion: () async => '1.2.0',
        enabled: true,
      )));
      await tester.pump();
      expect(find.text('ana sayfa').hitTestable(), findsOneWidget);
      answer.complete('1.3.0');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Yeni sürüm hazır'), findsOneWidget);
    });

    testWidgets('öne gelişte yeniden sorar, yarım saatten sık değil',
        (tester) async {
      var asked = 0;
      await tester.pumpWidget(app(AppVersionCheck(
        baseUrl: 'http://localhost/',
        fetchMinimum: () async {
          asked++;
          return null;
        },
        installedVersion: () async => '1.2.0',
        enabled: true,
      )));
      await tester.pump();
      expect(asked, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(asked, 1);
    });
  });
}
