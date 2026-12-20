import 'package:flutter_test/flutter_test.dart';
import 'package:stelinda/services/app_review.dart';

/// Puan isteme kuralı (`AppReview`, 20 Ara 2026): yalnız deste bitince,
/// en az yedi deste ve iki ayrı gün, ömür boyu en çok iki kez, aralarında
/// en az 30 gün.
class _MemoryStore implements AppReviewStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Kapalıyken depoya dokunulursa test düşsün.
class _ForbiddenStore implements AppReviewStore {
  @override
  Future<String?> read(String key) => throw StateError('okundu: $key');

  @override
  Future<void> write(String key, String value) =>
      throw StateError('yazıldı: $key');
}

void main() {
  late DateTime now;
  late int requests;
  late bool systemAvailable;
  late AppReview review;

  setUp(() {
    now = DateTime(2026, 12, 20, 18);
    requests = 0;
    systemAvailable = true;
    review = AppReview(
      store: _MemoryStore(),
      request: () async {
        if (!systemAvailable) return false;
        requests++;
        return true;
      },
      clock: () => now,
      enabled: true,
    );
  });

  /// Oyunda deste biter, kullanıcı patikaya döner, ana ekran sorar.
  Future<bool> finishDeckAndReturn() async {
    await review.recordDeckCompleted();
    expect(review.takeDeckMoment(), isTrue);
    return review.askIfDue();
  }

  /// İlk gün [count] deste biter; hiçbirinde sorulmaz.
  Future<void> firstDay(int count) async {
    for (var i = 0; i < count; i++) {
      expect(await finishDeckAndReturn(), isFalse, reason: 'ilk gün');
    }
  }

  test('ilk gün kaç deste biterse bitsin sorulmaz', () async {
    for (var i = 0; i < 12; i++) {
      now = now.add(const Duration(minutes: 20));
      expect(await finishDeckAndReturn(), isFalse);
    }
    expect(requests, 0);
  });

  test('yedinci deste başka bir günde bitince sorulur', () async {
    await firstDay(6);
    now = now.add(const Duration(days: 1));
    expect(await finishDeckAndReturn(), isTrue);
    expect(requests, 1);
  });

  test('altı desteyle, günler geçse de sorulmaz', () async {
    for (var i = 0; i < 6; i++) {
      now = now.add(const Duration(days: 1));
      expect(await finishDeckAndReturn(), isFalse, reason: '${i + 1}. deste');
    }
    expect(requests, 0);
    now = now.add(const Duration(days: 1));
    expect(await finishDeckAndReturn(), isTrue, reason: '7. deste');
  });

  test('deste bitmeyen oyundan dönüşte sorulmaz; an tek dönüşe ait',
      () async {
    await review.recordDeckCompleted();
    now = now.add(const Duration(days: 1));
    await review.recordDeckCompleted();
    expect(review.takeDeckMoment(), isTrue);
    // Ünite gelişi oynuyordu, sorulmadı; sonraki dönüş (Rövanş) an değil.
    expect(review.takeDeckMoment(), isFalse);
    expect(requests, 0);
  });

  test('ömür boyu en çok iki kez, ikincisi en az 30 gün sonra', () async {
    await firstDay(6);
    now = now.add(const Duration(days: 1));
    expect(await finishDeckAndReturn(), isTrue);

    now = now.add(const Duration(days: 29));
    expect(await finishDeckAndReturn(), isFalse, reason: '29 gün');
    now = now.add(const Duration(days: 1));
    expect(await finishDeckAndReturn(), isTrue, reason: '30 gün');

    for (final days in [30, 365, 800]) {
      now = now.add(Duration(days: days));
      expect(await finishDeckAndReturn(), isFalse, reason: '+$days gün');
    }
    expect(requests, 2);
  });

  test('sistem penceresi kullanılamıyorsa istek sayılmaz', () async {
    await firstDay(6);
    now = now.add(const Duration(days: 1));
    systemAvailable = false;
    expect(await finishDeckAndReturn(), isFalse);
    systemAvailable = true;
    expect(await finishDeckAndReturn(), isTrue);
    now = now.add(const Duration(days: 30));
    expect(await finishDeckAndReturn(), isTrue);
    expect(requests, 2);
  });

  test('kapalıyken (Android, web, testler) hiçbir şey yapmaz', () async {
    final off = AppReview(
      store: _ForbiddenStore(),
      request: () => throw StateError('istendi'),
      enabled: false,
    );
    await off.recordDeckCompleted();
    expect(off.takeDeckMoment(), isFalse);
    expect(await off.askIfDue(), isFalse);
  });

  test('uygulamadaki örnek testlerde kapalı', () {
    expect(AppReview.instance.takeDeckMoment(), isFalse);
  });

  test('mağaza sayfası yorum yazma ekranını açar', () {
    expect(AppReview.writeReviewPage.toString(),
        'https://apps.apple.com/app/id6837642132?action=write-review');
  });
}
