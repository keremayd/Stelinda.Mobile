import 'package:flutter/foundation.dart';

/// Rehberli geçişin isteği: kullanıcının dokunduğu premium avatar varsa o
/// (pencerede seçili gelir).
@immutable
class PremiumAvatarGuideRequest {
  const PremiumAvatarGuideRequest({this.avatarKey});

  final String? avatarKey;
}

/// Premium alınınca kullanıcıyı profil resmi seçimine götüren rehberli geçiş
/// (23 Ara 2026, kullanıcı). Pencere "pat diye" açılmaz: alt menüde Profil
/// sekmesine basılmış gibi geçilir, profil resminin kalemi zıplayıp basılır
/// ve pencere öyle açılır; kullanıcı avatarı nereden değiştireceğini de
/// görmüş olur.
///
/// İki aşama: [requests] (alt menü Profil'e geçer; `NavbarWidget` dinler) ve
/// [sheetRequest] (profil kartındaki resim pencereyi açar;
/// `ProfilePhotoWidget` dinler). Bilet penceresinden satın alan kişi o an
/// oynamak istiyordu: geçiş oyundan dönüşte yapılır ([deferUntilAfterGame],
/// [startDeferred]).
abstract final class PremiumAvatarGuide {
  /// Premium ekranı kapanıp "hoş geldin" mesajı görülsün diye bekleme.
  static const settle = Duration(milliseconds: 550);

  /// Alt menüde Profil karosunun seçili renge dönüp basılmadan önce
  /// görünmesi: kullanıcının gözü o an ekranın ortasında, karo dikkat çeksin.
  static const tabLight = Duration(milliseconds: 260);

  /// Alt menüde Profil'in basılı görünmesi; sekme bundan sonra değişir.
  static const tabPress = Duration(milliseconds: 160);

  /// Profil açıldıktan sonra kullanıcının nerede olduğunu görmesi için.
  static const look = Duration(milliseconds: 450);

  /// Kalemin bir zıplaması (`HopMotion` döngüsünün zıplama ve eziliş kısmı).
  static const hop = Duration(milliseconds: 760);

  /// Kalemin basılı görünmesi; pencere bundan sonra açılır.
  static const pencilPress = Duration(milliseconds: 160);

  /// Geçişi başlatır (alt menü dinler).
  static final ValueNotifier<PremiumAvatarGuideRequest?> requests =
      ValueNotifier(null);

  /// Profil açıkken pencereyi açtırır (profil kartındaki resim dinler).
  /// Resim henüz kurulmadıysa kurulunca okur.
  static final ValueNotifier<PremiumAvatarGuideRequest?> sheetRequest =
      ValueNotifier(null);

  static PremiumAvatarGuideRequest? _deferred;

  /// Geçişi başlatır. Her istek yeni nesne: aynı avatar ikinci kez de
  /// dinleyicileri tetikler.
  static void start({String? avatarKey}) {
    requests.value = PremiumAvatarGuideRequest(avatarKey: avatarKey);
  }

  /// Bilet penceresinden satın alındı: oyun bitip ana sayfaya dönülünce.
  static void deferUntilAfterGame({String? avatarKey}) {
    _deferred = PremiumAvatarGuideRequest(avatarKey: avatarKey);
  }

  /// Oyundan dönüşte bekleyen geçiş varsa başlatır.
  static bool startDeferred() {
    final request = _deferred;
    if (request == null) return false;
    _deferred = null;
    requests.value = request;
    return true;
  }

  /// Kullanıcı pencereyi kendisi açtı: oyundan dönüşte bekleyen geçiş
  /// gereksiz.
  static void cancelDeferred() => _deferred = null;

  /// Profil kartındaki resim isteği aldı.
  static PremiumAvatarGuideRequest? takeSheetRequest() {
    final request = sheetRequest.value;
    sheetRequest.value = null;
    return request;
  }

  @visibleForTesting
  static void reset() {
    requests.value = null;
    sheetRequest.value = null;
    _deferred = null;
  }
}
