import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Yüklü sürüm sunucudaki en düşük sürümden eskiyse güncelleme zorunlu.
typedef UpdateRequirement = ({String installed, String required});

/// Zorunlu güncelleme (23 Ara 2026, kullanıcı: "eski sürümü kullanan
/// kullanıcı kalmasın"). Apple'da zorunlu güncelleme diye bir ayar yok;
/// uygulama sunucuya en düşük sürümü sorar (`GET app/version`, backend
/// `AppVersionOptions`), yüklü sürüm eskiyse "Yeni sürüm hazır" ekranı açılır.
///
/// Yalnız iPhone'da: uygulama Google Play'de yok, web önizlemesinde mağaza
/// yok. Sunucuya ulaşılamazsa engellenmez: bağlantı sorunu kullanıcıyı
/// kilitlememeli.
class AppVersionCheck {
  AppVersionCheck({
    required String baseUrl,
    Future<String?> Function()? fetchMinimum,
    Future<String> Function()? installedVersion,
    bool? enabled,
  })  : _fetchMinimum = fetchMinimum ?? (() => _fetchIosMinimum(baseUrl)),
        _installedVersion = installedVersion ?? _packageVersion,
        enabled =
            enabled ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  final Future<String?> Function() _fetchMinimum;
  final Future<String> Function() _installedVersion;
  final bool enabled;

  /// Güncelleme gerekiyorsa sürümler, gerekmiyorsa ya da öğrenilemediyse null.
  Future<UpdateRequirement?> check() async {
    if (!enabled) return null;
    try {
      final minimum = await _fetchMinimum();
      if (minimum == null || minimum.trim().isEmpty) return null;
      final installed = await _installedVersion();
      if (!isOlder(installed, minimum)) return null;
      return (installed: installed, required: minimum.trim());
    } catch (error) {
      if (kDebugMode) debugPrint('Sürüm kontrolü yapılamadı: $error');
      return null;
    }
  }

  /// "1.2.0" < "1.3.0". Derleme eki ("+8") ve eksik parçalar (0) sayılmaz;
  /// okunamayan sürüm eski sayılmaz.
  static bool isOlder(String installed, String minimum) {
    final a = _parts(installed);
    final b = _parts(minimum);
    if (a == null || b == null) return false;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }

  static List<int>? _parts(String version) {
    final core = version.trim().split('+').first.split('-').first;
    final pieces = core.split('.');
    if (pieces.isEmpty || pieces.length > 3) return null;
    final numbers = <int>[];
    for (final piece in pieces) {
      final n = int.tryParse(piece);
      if (n == null || n < 0) return null;
      numbers.add(n);
    }
    while (numbers.length < 3) {
      numbers.add(0);
    }
    return numbers;
  }

  static Future<String> _packageVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  /// Oturum anahtarı gerekmez; ayrı ve kısa süreli istemci (oturum
  /// yenileme akışına girmesin, açılışı bekletmesin).
  static Future<String?> _fetchIosMinimum(String baseUrl) async {
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: 6000,
      receiveTimeout: 6000,
    ));
    try {
      final response = await dio.get<Map<String, dynamic>>('app/version');
      final data = response.data?['data'];
      return data is Map ? data['iosMinimum'] as String? : null;
    } finally {
      dio.close();
    }
  }
}
