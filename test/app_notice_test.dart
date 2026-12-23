import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/Utils/AppNotifier.dart';
import 'package:stelinda/main.dart' show navigatorKey;
import 'package:stelinda/ui/widgets/app_notice.dart';

/// Bildirim kartı (23 Ara 2026). Kullanıcı: "pat diye ekrana düşüp pat diye
/// ekrandan kaybolmasın". Geçişlerin her karesi ölçülür: kart sıçramaz,
/// yolunu kare kare alır.
Widget _app({bool calm = false}) => MaterialApp(
      navigatorKey: navigatorKey,
      builder: calm
          ? (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              )
          : null,
      home: const Scaffold(body: SizedBox.expand()),
    );

final _card = find.byType(NoticeCard);

/// iPhone 17 boyu (402 × 874 pt).
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(402, 874) * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

double _top(WidgetTester tester) => tester.getTopLeft(_card).dy;

double _opacity(WidgetTester tester) => tester
    .widget<Opacity>(
        find.ancestor(of: _card, matching: find.byType(Opacity)).first)
    .opacity;

/// Kareleri 16 ms'de bir örnekler: kartın tepesi ve saydamlığı.
Future<List<(double, double)>> _frames(WidgetTester tester, int count) async {
  final out = <(double, double)>[];
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (_card.evaluate().isEmpty) break;
    out.add((_top(tester), _opacity(tester)));
  }
  return out;
}

Future<void> _settleAway(WidgetTester tester) async {
  AppNotice.debugDismiss();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('Yukarıdan süzülerek iner: sıçramaz, belirerek gelir',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Çıkış yapıldı. Tekrar görüşmek üzere!');
    await tester.pump();
    final start = (_top(tester), _opacity(tester));
    expect(start.$2, lessThan(0.05), reason: 'ilk karede görünmez');

    final frames = await _frames(tester, 34);
    final all = [start, ...frames];
    for (var i = 1; i < all.length; i++) {
      final step = all[i].$1 - all[i - 1].$1;
      expect(step, greaterThanOrEqualTo(-0.01), reason: 'yalnız aşağı iner');
      expect(step, lessThan(8), reason: 'karede 8 px\'ten fazla atlamaz');
      expect(all[i].$2, greaterThanOrEqualTo(all[i - 1].$2 - 1e-6));
    }
    expect(all.last.$2, 1);
    // Yolun sonunda yavaşlar (ani duruş yok).
    final firstStep = all[1].$1 - all[0].$1;
    final lastStep = all.last.$1 - all[all.length - 2].$1;
    expect(lastStep, lessThan(firstStep));
    await _settleAway(tester);
  });

  testWidgets(
      'Metin uygulamanın stilinde: sayfaların dışında da hata çizgisi yok',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Hesabın silindi.');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final text = tester.element(find.text('Hesabın silindi.'));
    // Material'sız katmanda Flutter metni sarı çift çizgiyle çizer.
    expect(DefaultTextStyle.of(text).style.decoration,
        isNot(TextDecoration.underline));
    expect(
        find.ancestor(
            of: find.text('Hesabın silindi.'), matching: find.byType(Material)),
        findsWidgets);
    expect(
        find.ancestor(of: _card, matching: find.byType(Scaffold)), findsNothing,
        reason: 'kart sayfanın değil, üst katmanın');
    await _settleAway(tester);
  });

  testWidgets('Süresi dolunca yavaşça kalkar ve solar, sonra yok olur',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Hesabın silindi.');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final rest = _top(tester);
    final hold = const Notice('Hesabın silindi.').holdDuration;
    await tester.pump(hold - const Duration(milliseconds: 150));
    expect(_top(tester), rest, reason: 'süre dolmadan kıpırdamaz');
    await tester.pump(const Duration(milliseconds: 150));

    final frames = await _frames(tester, 40);
    expect(frames, isNotEmpty);
    for (var i = 1; i < frames.length; i++) {
      final step = frames[i].$1 - frames[i - 1].$1;
      expect(step, lessThanOrEqualTo(0.01), reason: 'yalnız yukarı kalkar');
      expect(step, greaterThan(-10), reason: 'karede 10 px\'ten fazla atlamaz');
      expect(frames[i].$2, lessThanOrEqualTo(frames[i - 1].$2 + 1e-6));
    }
    // Sakin başlar: ilk kareler sondan yavaş.
    expect((frames[1].$1 - frames[0].$1).abs(),
        lessThan((frames.last.$1 - frames[frames.length - 2].$1).abs() + 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_card, findsNothing);
    expect(find.text('Hesabın silindi.'), findsNothing);
  });

  testWidgets('Yeni mesaj gelince kart kalkmaz, içerik yumuşakça değişir',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.error('Gönderilemedi. Bağlantını kontrol edip tekrar dene.');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final rest = _top(tester);

    AppNotifier.success('Bildirimin alındı, incelenecek.');
    await tester.pump();
    const old = 'Gönderilemedi. Bağlantını kontrol edip tekrar dene.';
    const next = 'Bildirimin alındı, incelenecek.';
    double textOpacity(String text) {
      if (find.text(text).evaluate().isEmpty) return 0;
      var o = 1.0;
      for (final e in find
          .ancestor(of: find.text(text), matching: find.byType(FadeTransition))
          .evaluate()) {
        o *= (e.widget as FadeTransition).opacity.value;
      }
      return o;
    }

    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(_top(tester), rest);
      expect(_opacity(tester), 1);
      // İki yazı aynı karede birlikte görünmez.
      expect(math.min(textOpacity(old), textOpacity(next)), lessThan(0.02));
    }
    expect(find.text('Bildirimin alındı, incelenecek.'), findsOneWidget);
    expect(find.text('Gönderilemedi. Bağlantını kontrol edip tekrar dene.'),
        findsNothing);
    expect(find.byType(NoticeAlertMark), findsNothing);
    await _settleAway(tester);
  });

  // Kullanıcı (23 Ara 2026): ikinci bildirim gelince kart kısalıyor gibi.
  // Kısalma bilerek (kart yazısının boyunda); ama ilk sürümde yazı tek
  // karede ~9,5 pt sıçrıyor, kart ancak sonra ayrı bir hareketle kısalıyordu.
  for (final (first, second, label) in [
    (
      "Premium'a hoş geldin! Biletlerin artık sınırsız.",
      'Seri koruması alındı.',
      'iki satırdan bire'
    ),
    (
      'Seri koruması alındı.',
      'Gönderilemedi. Bağlantını kontrol edip tekrar dene.',
      'bir satırdan ikiye'
    ),
  ]) {
    testWidgets(
        'Boyu değişen mesajda kart süzülerek uyar, yazı sıçramaz '
        '($label)', (tester) async {
      _phone(tester);
      await tester.pumpWidget(_app());
      AppNotifier.success(first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      final startHeight = tester.getSize(_card).height;

      double textOpacity(String text) {
        if (find.text(text).evaluate().isEmpty) return 0;
        var o = 1.0;
        for (final e in find
            .ancestor(
                of: find.text(text), matching: find.byType(FadeTransition))
            .evaluate()) {
          o *= (e.widget as FadeTransition).opacity.value;
        }
        return o;
      }

      AppNotifier.success(second);
      await tester.pump();
      var height = startHeight;
      final lastTop = <String, double>{};
      var resizedAt = -1;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final h = tester.getSize(_card).height;
        expect((h - height).abs(), lessThan(3.5),
            reason: 'kart karede 3,5 pt\'ten fazla değişmez (${i * 16} ms)');
        if (resizedAt < 0 && (h - startHeight).abs() > 0.05) {
          resizedAt = i;
          expect(textOpacity(first), lessThan(0.02),
              reason: 'boy, eski yazı sönmeden değişmez');
        }
        height = h;
        for (final text in [first, second]) {
          if (textOpacity(text) < 0.02) {
            lastTop.remove(text);
            continue;
          }
          final top = tester.getTopLeft(find.text(text)).dy;
          final prev = lastTop[text];
          if (prev != null) {
            expect((top - prev).abs(), lessThan(2.5),
                reason:
                    '"$text" karede 2,5 pt\'ten fazla kaymaz (${i * 16} ms)');
          }
          lastTop[text] = top;
        }
      }
      expect(resizedAt, greaterThanOrEqualTo(0));
      expect(resizedAt * 16, lessThan(220), reason: 'boy geç kalmaz');
      final endHeight = tester.getSize(_card).height;
      expect((endHeight - startHeight).abs(), greaterThan(10));
      expect(textOpacity(second), 1);
      await _settleAway(tester);
    });
  }

  testWidgets('Kalkarken yeni mesaj gelirse bulunduğu yerden geri iner',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Profil resmi güncellendi.');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final rest = _top(tester);
    AppNotice.debugDismiss();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final mid = _top(tester);
    expect(mid, lessThan(rest));

    AppNotifier.info('Biletler dolu.', icon: NoticeIcon.ticket);
    await tester.pump();
    var last = _top(tester);
    expect((last - mid).abs(), lessThan(8), reason: 'yer değiştirmez');
    final frames = await _frames(tester, 30);
    for (final (top, _) in frames) {
      expect(top - last, lessThan(8));
      expect(top, greaterThanOrEqualTo(last - 0.01));
      last = top;
    }
    expect(_top(tester), closeTo(rest, 0.01));
    await _settleAway(tester);
  });

  testWidgets('Yukarı fırlatılınca parmağın hızıyla kalkar', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Seri koruması alındı.', icon: NoticeIcon.freeze);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.fling(_card, const Offset(0, -60), 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_card, findsNothing);
  });

  testWidgets('Kısa itince yerine süzülerek döner, süresi yeniden başlar',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Seri koruması alındı.', icon: NoticeIcon.freeze);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final rest = _top(tester);
    final gesture = await tester.startGesture(tester.getCenter(_card));
    // Dokunma payını (18 px) aşan ama kartın üçte birine varmayan itiş.
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -5));
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(_top(tester), lessThan(rest - 5));
    await gesture.up();
    await tester.pump();
    final frames = await _frames(tester, 20);
    var prev = frames.first.$1;
    for (final (top, opacity) in frames.skip(1)) {
      expect(top, greaterThanOrEqualTo(prev - 0.01));
      expect(opacity, 1);
      prev = top;
    }
    expect(_top(tester), closeTo(rest, 0.01));
    await _settleAway(tester);
  });

  testWidgets('Dokununca kalkar', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Bildirimin alındı, incelenecek.');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Bildirimin alındı, incelenecek.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_card, findsNothing);
  });

  testWidgets('Düğmeli bildirim: düğme işini yapar, kart kalkar',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    var retried = 0;
    AppNotifier.error('Diğer kelimeler yüklenemedi.',
        actionLabel: 'Tekrar dene', onAction: () => retried++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Tekrar dene'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(retried, 1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_card, findsNothing);
  });

  testWidgets('Düğmeli bildirim daha uzun kalır', (tester) async {
    expect(const Notice('Kısa.').holdDuration.inMilliseconds,
        inInclusiveRange(2500, 3200));
    expect(
        const Notice('Uzun bir mesaj, iki satıra yayılan ve okunması zaman '
                'isteyen bir bildirim metni.')
            .holdDuration
            .inMilliseconds,
        inInclusiveRange(4000, 5000));
    expect(
        Notice('Kısa.', actionLabel: 'Tekrar dene', onAction: () {})
            .holdDuration,
        const Duration(seconds: 6));
  });

  testWidgets('Hareket azaltılmışsa kart anında görünür ve anında kalkar',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(calm: true));
    AppNotifier.success('Hesabın silindi.');
    await tester.pump();
    await tester.pump();
    expect(_opacity(tester), 1);
    final rest = _top(tester);
    await tester.pump(const Duration(milliseconds: 16));
    expect(_top(tester), rest);
    AppNotice.debugDismiss();
    await tester.pump();
    await tester.pump();
    expect(_card, findsNothing);
  });

  testWidgets('Sonra açılan sayfanın ve pencerenin üstünde kalır',
      (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app());
    AppNotifier.success('Çıkış yapıldı. Tekrar görüşmek üzere!');
    await tester.pump();
    navigatorKey.currentState!.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
            backgroundColor: Colors.black, body: SizedBox.expand())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Çıkış yapıldı. Tekrar görüşmek üzere!').hitTestable(),
        findsOneWidget);
    await _settleAway(tester);
  });
}
