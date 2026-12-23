import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stelinda/services/cached_signed_image.dart';
import 'package:stelinda/services/web_media.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../providers/UserProvider.dart';

class LocalFileService {
  /// Önbellekteki profil fotoğrafının yolu; henüz inmemişse `null`.
  Future<String?> cachedProfilePhotoPath(String userId) async {
    if (kIsWeb) return null;
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$userId-profile.jpg';
    return await File(filePath).exists() ? filePath : null;
  }

  Future<String> cacheProfilePhoto(String imageUrl, String userId) async {
    if (kIsWeb) return webMediaUrl(imageUrl);
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$userId-profile.jpg';
    final file = File(filePath);

    // Eğer daha önce kaydedilmişse tekrar indirme
    if (await file.exists()) return filePath;

    final response = await Dio().get<List<int>>(
      imageUrl,
      options: Options(responseType: ResponseType.bytes),
    );

    await file.writeAsBytes(response.data!);

    return filePath;
  }

  /// [key] verilirse (yükleme ya da avatar seçimi) saklanır; ana ekran
  /// tazelenince [syncProfilePhoto] aynı resmi yeniden indirmez.
  Future<void> updateCachedProfilePhoto(
      String imageUrl, String userId, BuildContext context,
      {String? key}) async {
    final userProvider = Provider.of<UserProvider>(context, listen: false);
    await replaceProfilePhoto(imageUrl, userId, userProvider);
    if (key == null || key.isEmpty) return;
    if (kIsWeb) {
      _webPhotoKey = key;
      return;
    }
    await const FlutterSecureStorage()
        .write(key: 'profilePhotoKey_$userId', value: key);
  }

  static String? _webPhotoKey;

  /// Sunucudaki profil resmini cihazdakiyle eşitler (22 Ara 2026, avatarlar).
  /// Resmin nesne anahtarı saklanır; anahtar değişince (avatar seçildi,
  /// başka cihazda fotoğraf yüklendi, hesap avatarlardan önce açılmış ve
  /// cihazda resim yok) yeni resim iner. Aynıysa ağa çıkılmaz.
  Future<void> syncProfilePhoto({
    required String key,
    required String url,
    required String userId,
    required UserProvider userProvider,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    if (key.isEmpty || url.isEmpty || userProvider.user == null) return;
    if (kIsWeb) {
      if (_webPhotoKey == key) return;
      _webPhotoKey = key;
      return userProvider.setProfilePhoto(webMediaUrl(url));
    }
    final storageKey = 'profilePhotoKey_$userId';
    final savedKey = await storage.read(key: storageKey);
    final cached = await cachedProfilePhotoPath(userId);
    if (savedKey == key && cached != null) {
      // Oturum açılışta resmi bulamamış olabilir (ilk açılış): yolu ver.
      if (userProvider.user?.profilePhotoUrl != cached) {
        await userProvider.setProfilePhoto(cached);
      }
      return;
    }
    await replaceProfilePhoto(url, userId, userProvider);
    await storage.write(key: storageKey, value: key);
  }

  /// Profil resmini yeniden indirip cihazdaki kopyanın yerine koyar.
  Future<void> replaceProfilePhoto(
      String imageUrl, String userId, UserProvider userProvider) async {
    if (kIsWeb) return userProvider.setProfilePhoto(webMediaUrl(imageUrl));
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/$userId-profile.jpg';
    final cacheFile = File(filePath);

    if (await cacheFile.exists()) {
      // Evict old image from cache before deleting
      final oldImage = FileImage(File(filePath));
      await oldImage.evict(); // Force cache removal
      await cacheFile.delete();
    }

    final response = await Dio().get<List<int>>(
      imageUrl,
      options: Options(responseType: ResponseType.bytes),
    );

    await cacheFile.writeAsBytes(response.data!);

    // Evict any potential cache of new file
    final newImage = FileImage(File(filePath));
    await newImage.evict();

    await userProvider.setProfilePhoto(filePath);
  }

  /// Kart görselinin diskteki yolu. Patika, oyun ve Artikel aynı önbelleği
  /// kullanır ([SignedImageCache]); sunucuda değişen görsel sonraki açılışta
  /// yenilenir.
  Future<String> cacheKartyImage(String imageUrl) async {
    if (kIsWeb) return webMediaUrl(imageUrl);
    unawaited(_removeLegacyKartyImages());
    return (await SignedImageCache.fileFor(imageUrl)).path;
  }

  static bool _legacyRemoved = false;

  /// Eski önbellek `Documents/<kartyId>.png` idi: sunucuya hiç sormuyordu ve
  /// yedeklenen klasörde duruyordu. Artık kullanılmıyor, bir kez silinir.
  Future<void> _removeLegacyKartyImages() async {
    if (_legacyRemoved) return;
    _legacyRemoved = true;
    try {
      final directory = await getApplicationDocumentsDirectory();
      final legacy = RegExp(r'/\d+\.png$');
      await for (final entity in directory.list()) {
        if (entity is File && legacy.hasMatch(entity.path)) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Silinemeyen dosya yalnız yer kaplar; uygulamayı durdurmaz.
    }
  }
}
