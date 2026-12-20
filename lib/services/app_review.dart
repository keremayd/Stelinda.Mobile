import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:url_launcher/url_launcher.dart';

/// Puan isteme kuralı (20 Ara 2026, kullanıcı: "kısır döngü gibi sürekli
/// sormayalım, bir kullanıcıya tüm ömrü boyunca en fazla 2 kere").
///
/// Sorulur:
/// - yalnız olumlu bir anın hemen ardından: oyunda bir deste bitmiş ve
///   kullanıcı patikaya dönmüş, oyun sonrası pencereler kapanmış;
/// - en az [minDecks] deste bitmişse ve ilk destenin günü bugün değilse
///   (uygulama en az iki ayrı günde oynanmış);
/// - ömür boyu en çok [maxAsks] kez, iki istek arasında en az [minGap].
///
/// Apple'ın kendi sınırı (365 günde 3, puan vermişe yeni sürüm ve bir yıl)
/// bunun üstüne ayrıca işler; pencerenin gerçekten açılıp açılmadığını Apple
/// söylemez, bu yüzden her istek sayılır. Ayrıntı `docs/ASO_ARASTIRMA.md`
/// §3.1.
@immutable
class AppReviewRules {
  const AppReviewRules._();

  static const maxAsks = 2;
  static const minDecks = 7;
  static const minGap = Duration(days: 30);

  /// Saf karar: sayaçlar ve şu an verilir, sorulup sorulmayacağı döner.
  static bool shouldAsk({
    required int decksCompleted,
    required DateTime? firstDeckDay,
    required int asks,
    required DateTime? lastAsk,
    required DateTime now,
  }) {
    if (asks >= maxAsks) return false;
    if (decksCompleted < minDecks) return false;
    if (firstDeckDay == null || !_day(now).isAfter(_day(firstDeckDay))) {
      return false;
    }
    if (lastAsk != null && now.difference(lastAsk) < minGap) return false;
    return true;
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
}

/// Sayaçların tutulduğu yer. Uygulamada anahtarlık (iOS'ta uygulama silinip
/// yeniden kurulsa da kalır, "ömür boyu" sınırı bu yüzden tutar); testte
/// bellek.
abstract class AppReviewStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class _SecureAppReviewStore implements AppReviewStore {
  const _SecureAppReviewStore();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Uygulamanın puan isteme kapısı. Oyun ekranı biten desteyi bildirir
/// ([recordDeckCompleted]); ana ekran oyun dönüşünün başında anı alır
/// ([takeDeckMoment]), pencereler bitince sorar ([askIfDue]). Yalnız iOS'ta
/// çalışır: uygulama yalnız App
/// Store'da; web'de ve testlerde (Android gibi çalışır) hiçbir şey yapmaz,
/// anahtarlığa da dokunmaz.
class AppReview {
  AppReview({
    AppReviewStore? store,
    Future<bool> Function()? request,
    DateTime Function()? clock,
    bool? enabled,
  })  : _store = store ?? const _SecureAppReviewStore(),
        _request = request ?? _systemRequest,
        _clock = clock ?? DateTime.now,
        _enabled = enabled ??
            (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  static AppReview instance = AppReview();

  static const appStoreId = '6837642132';

  /// Mağazanın yorum yazma sayfası. Ayarlar'daki satır bunu açar: düğmeye
  /// sistem penceresi bağlanmaz (açılacağı garanti değil), mağaza açılır.
  static final writeReviewPage =
      Uri.parse('https://apps.apple.com/app/id$appStoreId?action=write-review');

  /// Ayarlar'daki "Uygulamayı değerlendir" satırı: App Store olan yerde
  /// (iPhone) ve iPhone'u taklit eden web önizlemesinde.
  static bool get storeLinkShown =>
      debugStoreLinkShownOverride ??
      (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS);

  @visibleForTesting
  static bool? debugStoreLinkShownOverride;

  static const _decksKey = 'appReview.decks';
  static const _firstDeckDayKey = 'appReview.firstDeckDay';
  static const _asksKey = 'appReview.asks';
  static const _lastAskKey = 'appReview.lastAsk';

  final AppReviewStore _store;
  final Future<bool> Function() _request;
  final DateTime Function() _clock;
  final bool _enabled;

  /// Son oyunda deste bitti mi; ana ekran oyun dönüşünde bir kez okur.
  bool _deckJustCompleted = false;

  /// Oyunda bir deste bitti ("Deste N tamam!" açılırken). Sayaç ve ilk
  /// destenin günü yazılır; olumlu an işaretlenir.
  Future<void> recordDeckCompleted() async {
    if (!_enabled) return;
    _deckJustCompleted = true;
    try {
      final decks = int.tryParse(await _store.read(_decksKey) ?? '') ?? 0;
      await _store.write(_decksKey, '${decks + 1}');
      if (await _store.read(_firstDeckDayKey) == null) {
        await _store.write(_firstDeckDayKey, _clock().toIso8601String());
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Puan sayacı yazılamadı: $error');
    }
  }

  /// Biten oyunda deste bitti mi; okununca silinir. Ana ekran oyun
  /// dönüşünün başında bir kez alır: an yalnız o dönüşe ait, sonra sorulmasa
  /// da (ünite gelişi oynuyor, ekran değişti) bir sonraki deste beklenir.
  bool takeDeckMoment() {
    final moment = _deckJustCompleted;
    _deckJustCompleted = false;
    return _enabled && moment;
  }

  /// Kural izin veriyorsa sistemin penceresini ister; yalnız
  /// [takeDeckMoment] `true` döndüğünde çağrılır. Sorulduysa `true`.
  Future<bool> askIfDue() async {
    if (!_enabled) return false;
    try {
      final now = _clock();
      final asks = int.tryParse(await _store.read(_asksKey) ?? '') ?? 0;
      final ask = AppReviewRules.shouldAsk(
        decksCompleted: int.tryParse(await _store.read(_decksKey) ?? '') ?? 0,
        firstDeckDay: _date(await _store.read(_firstDeckDayKey)),
        asks: asks,
        lastAsk: _date(await _store.read(_lastAskKey)),
        now: now,
      );
      if (!ask) return false;
      if (!await _request()) return false;
      await _store.write(_asksKey, '${asks + 1}');
      await _store.write(_lastAskKey, now.toIso8601String());
      return true;
    } catch (error) {
      if (kDebugMode) debugPrint('Puan istenemedi: $error');
      return false;
    }
  }

  /// Mağazanın yorum sayfasını açar; açılamazsa `false`.
  static Future<bool> openStorePage() async {
    try {
      return await launchUrl(writeReviewPage,
          mode: LaunchMode.externalApplication);
    } catch (error) {
      if (kDebugMode) debugPrint('App Store açılamadı: $error');
      return false;
    }
  }

  static DateTime? _date(String? raw) =>
      raw == null ? null : DateTime.tryParse(raw);

  /// Sistemin penceresi; kullanılamıyorsa istek sayılmaz.
  static Future<bool> _systemRequest() async {
    final review = InAppReview.instance;
    if (!await review.isAvailable()) return false;
    await review.requestReview();
    return true;
  }
}
