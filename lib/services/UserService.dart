import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stelinda/models/responses/ProfileLearningStatsResponse.dart';
import 'package:stelinda/models/responses/avatar_list_response.dart';
import 'package:stelinda/models/responses/word_collection_response.dart';
import 'package:stelinda/models/responses/DailyActivityResponse.dart';
import 'package:stelinda/models/responses/ScoreWithLivesResponse.dart';
import 'package:stelinda/models/responses/UpdateLivesResponse.dart';
import 'package:stelinda/models/responses/UpdateScoreResponse.dart';
import 'package:stelinda/models/responses/AcknowledgeLeaguePromotionResponse.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/account_deletion.dart';
import 'package:provider/provider.dart';

import '../models/ApiResponse.dart';
import '../models/responses/UploadUserFileResponse.dart';
import '../providers/ScoreWithLivesProvider.dart';
import '../providers/UserProvider.dart';

class UserService {
  final Dio _dio;
  final _storage = const FlutterSecureStorage();

  UserService(this._dio);

  /// Ana dili sunucuya kaydeder (`user_settings`; hangi dilden kaç
  /// kullanıcı geldiği oradan sayılıyor). İçeriğin dilini bu kayıt değil her
  /// istekteki `Accept-Language` belirler. Dil değişmedikçe bir kez gider.
  Future<void> syncNativeLanguage(String code) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) return;

    final cacheKey = 'nativeLanguageSynced_$userId';
    if (await _storage.read(key: cacheKey) == code) return;

    final response = await _dio.put(
      'users/$userId/language',
      data: {'nativeLanguage': code},
    );
    if (response.statusCode == 200) {
      await _storage.write(key: cacheKey, value: code);
    }
  }

  Future<ApiResponse<DailyActivityResponse>?> recordDailyActivity() async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) {
      return null;
    }

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final cacheKey = 'lastDailyActivityCheckInDate_$userId';
    final lastCheckInDate = await _storage.read(key: cacheKey);

    if (lastCheckInDate == today) {
      return null;
    }

    final response = await _dio.post('users/$userId/daily-activity');

    var apiResponse = ApiResponse<DailyActivityResponse>.fromJson(
      response.data,
      (data) => DailyActivityResponse.fromJson(data as Map<String, dynamic>),
    );

    // Önbellek "bugünün girişi kapandı" demektir. Seri risk altındaysa
    // kapanmamıştır: kullanıcı korumayı kullanıp kullanmayacağına henüz karar
    // vermedi. Burada yazsaydık uygulama kapanıp açıldığında soru bir daha
    // sorulamaz, seri belirsiz durumda asılı kalırdı.
    final settled = apiResponse.errorCode == null &&
        !(apiResponse.data?.streakAtRisk ?? false);

    if (settled) {
      await _storage.write(
        key: cacheKey,
        value: today,
      );
    }

    return apiResponse;
  }

  /// Seri koruma kararını backend'e bildirir.
  ///
  /// [useFreeze] true ise kaçırılan gün sayısı kadar koruma harcanır ve seri
  /// devam eder; false ise seri 1'e döner ama korumalar **yanmaz** — kullanıcı
  /// bilinçli olarak "bu seri için harcamaya değmez" demiştir.
  Future<ApiResponse<DailyActivityResponse>?> resolveStreakFreeze(
    bool useFreeze,
  ) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) {
      return null;
    }

    final response = await _dio.post(
      'users/$userId/streak/resolve-freeze',
      queryParameters: {'useFreeze': useFreeze},
    );

    final apiResponse = ApiResponse<DailyActivityResponse>.fromJson(
      response.data,
      (data) => DailyActivityResponse.fromJson(data as Map<String, dynamic>),
    );

    // Karar verildi; bugünün girişi artık kapandı.
    if (apiResponse.errorCode == null) {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      await _storage.write(
        key: 'lastDailyActivityCheckInDate_$userId',
        value: today,
      );
    }

    return apiResponse;
  }

  Future<ApiResponse<ScoreWithLivesResponse>> scoreWithLivesById(
      BuildContext context) async {
    final scoreWithLivesProvider =
        Provider.of<ScoreWithLivesProvider>(context, listen: false);
    final userId = await _storage.read(key: 'userId');
    final response = await _dio.get('users/$userId/score-with-lives');

    var apiResponse = ApiResponse<ScoreWithLivesResponse>.fromJson(
      response.data,
      (data) => ScoreWithLivesResponse.fromJson(data as Map<String, dynamic>),
    );

    scoreWithLivesProvider.setScoreWithLives(apiResponse.data!);

    // Görünen ad başka cihazda değişmiş ya da eski oturumda "Ad Soyad"
    // kalmış olabilir: cihazdaki kopya sunucudakiyle eşitlenir.
    final displayName = apiResponse.data!.displayName;
    if (displayName != null && context.mounted) {
      unawaited(Provider.of<UserProvider>(context, listen: false)
          .syncDisplayName(displayName));
    }

    // Profil resmi de (avatar ya da fotoğraf): anahtar değiştiyse iner.
    final photoKey = apiResponse.data!.profilePhotoKey;
    final photoUrl = apiResponse.data!.profilePhotoUrl;
    if (photoKey != null && photoUrl != null && userId != null && context.mounted) {
      try {
        final files = Provider.of<LocalFileService>(context, listen: false);
        final userProvider = Provider.of<UserProvider>(context, listen: false);
        unawaited(files
            .syncProfilePhoto(
              key: photoKey,
              url: photoUrl,
              userId: userId,
              userProvider: userProvider,
            )
            .catchError((_) {}));
      } on ProviderNotFoundException {
        // Önizleme ve testlerde dosya servisi yok; resim eşitlenmez.
      }
    }

    return apiResponse;
  }

  Future<ApiResponse<ProfileLearningStatsResponse>>
      profileLearningStatsById() async {
    final userId = await _storage.read(key: 'userId');
    final response = await _dio.get('users/$userId/learning-stats');

    var apiResponse = ApiResponse<ProfileLearningStatsResponse>.fromJson(
      response.data,
      (data) => ProfileLearningStatsResponse.fromJson(
        data as Map<String, dynamic>,
      ),
    );

    return apiResponse;
  }

  Future<ApiResponse<WordCollectionResponse>> wordCollection({
    String category = 'all',
    int page = 1,
  }) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) {
      throw StateError('Kullanıcı oturumu bulunamadı.');
    }
    final response = await _dio.get(
      'users/$userId/word-collection',
      queryParameters: {'category': category, 'page': page},
    );
    return ApiResponse<WordCollectionResponse>.fromJson(
      response.data,
      (data) => WordCollectionResponse.fromJson(data as Map<String, dynamic>),
    );
  }

  /// Apple ile bağlı hesap silinirken sunucunun Apple onayı istemesi.
  static const appleConsentRequiredErrorCode = 'E4130';

  /// Sunucu adı kurala uymadığı için reddetti (`DisplayNameRules`).
  static const displayNameInvalidErrorCode = 'E4134';

  /// Görünen adı kaydeder (4 Ara 2026). Sunucunun kaydettiği adı döner
  /// (fazla boşluklar atılmış); ad kurala uymazsa
  /// [DisplayNameRejected], başka bir hatada [DioError] atar.
  Future<String> updateDisplayName(String name) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) {
      throw StateError('Kullanıcı oturumu bulunamadı.');
    }
    final response = await _dio.put(
      'users/$userId/display-name',
      data: {'displayName': name},
    );
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : null;
    if (response.statusCode == 200 && data is Map<String, dynamic>) {
      return data['displayName'] as String? ?? name;
    }
    if (body is Map<String, dynamic> &&
        body['errorCode'] == displayNameInvalidErrorCode) {
      throw const DisplayNameRejected();
    }
    throw DioError(
      requestOptions: response.requestOptions,
      response: response,
      type: DioErrorType.response,
    );
  }

  /// Hesabı ve bütün verisini sunucuda kalıcı olarak siler; bağlantı yoksa
  /// hata fırlatır. Apple ile bağlı hesapta sunucu önce Apple'ın yetki
  /// kodunu ister ([AccountDeletionResult.appleConsentRequired]); kod
  /// [appleAuthorizationCode] ile gider. Akış `deleteAccountWithAppleConsent`.
  /// App Store işlemini (StoreKit 2 JWS) sunucuya doğrulatır; premium
  /// etkinse true.
  Future<bool> verifyApplePurchase(String signedTransaction) async {
    final response = await _dio.post(
      'premium/apple',
      data: {'signedTransaction': signedTransaction},
    );
    final data = response.data is Map ? response.data['data'] : null;
    return response.statusCode == 200 &&
        data is Map &&
        data['isPremium'] == true;
  }

  /// Sıralamadaki birini engeller (App Store 1.2). Sunucu engeli iki yönlü
  /// uygular: ikisi de birbirini sıralamada görmez.
  Future<bool> blockUser(String blockedUserId) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) return false;
    final response = await _dio.post(
      'users/$userId/blocks',
      data: {'blockedUserId': blockedUserId},
    );
    final data = response.data is Map ? response.data['data'] : null;
    return response.statusCode == 200 && data is Map && data['blocked'] == true;
  }

  /// Sıralamadaki birini bildirir; sebep name, photo ya da other.
  Future<bool> reportUser(String reportedUserId, String reason) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) return false;
    final response = await _dio.post(
      'users/$userId/reports',
      data: {
        'reportedUserId': reportedUserId,
        'reason': reason,
        'context': 'league',
      },
    );
    final data = response.data is Map ? response.data['data'] : null;
    return response.statusCode == 200 &&
        data is Map &&
        data['reported'] == true;
  }

  Future<AccountDeletionResult> deleteAccount({
    String? appleAuthorizationCode,
    bool skipAppleRevocation = false,
  }) async {
    final userId = await _storage.read(key: 'userId');
    if (userId == null || userId.isEmpty) {
      throw StateError('Kullanıcı oturumu bulunamadı.');
    }
    final payload = {
      if (appleAuthorizationCode != null)
        'appleAuthorizationCode': appleAuthorizationCode,
      if (skipAppleRevocation) 'skipAppleRevocation': true,
    };
    final response = await _dio.delete(
      'users/$userId/account',
      data: payload.isEmpty ? null : payload,
    );
    // 403, 404 ve 500 de yanıt olarak döner (TokenInterceptor); gövde boş
    // olabilir.
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : null;
    if (response.statusCode == 200 &&
        data is Map<String, dynamic> &&
        data['deleted'] == true) {
      return AccountDeletionResult.deleted;
    }
    if (body is Map<String, dynamic> &&
        body['errorCode'] == appleConsentRequiredErrorCode) {
      return AccountDeletionResult.appleConsentRequired;
    }
    return AccountDeletionResult.failed;
  }

  /// [point] cevabın **yönü**: doğruda `1`, yanlışta `-1`. Boost çarpanı
  /// buraya karıştırılmaz — bir dönem doğru cevap boost açıkken `3` olarak
  /// gönderiliyordu ve sunucu o sayıyı gizli zorluk termostatına da
  /// yazıyordu, yani boost zorluğu üçe katlıyordu. Çarpanı [boostActive]
  /// taşıyor; hangi sayacın çarpılacağına sunucu karar veriyor.
  Future<ApiResponse<UpdateScoreResponse>> updateScoreById(int point,
      {int? kartyId, bool boostActive = false, bool reinforce = false}) async {
    final userId = await _storage.read(key: 'userId');
    final response = await _dio.post('users/update-score', data: {
      'userId': userId,
      'point': point,
      'boostActive': boostActive,
      'kartyId': kartyId,
      // Pekiştirme oyununda doğru bilinen kelime pekişir.
      if (reinforce) 'reinforce': true,
    });

    var apiResponse = ApiResponse<UpdateScoreResponse>.fromJson(
      response.data,
      (data) => UpdateScoreResponse.fromJson(data as Map<String, dynamic>),
    );

    return apiResponse;
  }

  Future<ApiResponse<AcknowledgeLeaguePromotionResponse>>
      acknowledgeLeaguePromotion() async {
    final userId = await _storage.read(key: 'userId');
    final response =
        await _dio.post('users/$userId/league/promotion/acknowledge');

    return ApiResponse<AcknowledgeLeaguePromotionResponse>.fromJson(
      response.data,
      (data) => AcknowledgeLeaguePromotionResponse.fromJson(
        data as Map<String, dynamic>,
      ),
    );
  }

  Future<ApiResponse<UpdateLivesResponse>> updateLivesById() async {
    final userId = await _storage.read(key: 'userId');
    final response =
        await _dio.post('users/update-lives', data: {'userId': userId});

    var apiResponse = ApiResponse<UpdateLivesResponse>.fromJson(
      response.data,
      (data) => UpdateLivesResponse.fromJson(data as Map<String, dynamic>),
    );

    return apiResponse;
  }

  /// Profil resmi penceresinin avatarları (22 Ara 2026).
  Future<AvatarListResponse> avatars() async {
    final userId = await _storage.read(key: 'userId');
    final response = await _dio.get('users/$userId/avatars');
    final apiResponse = ApiResponse<AvatarListResponse>.fromJson(
      response.data,
      (data) => AvatarListResponse.fromJson(data as Map<String, dynamic>),
    );
    final data = apiResponse.data;
    if (apiResponse.errorCode != null || data == null) {
      throw StateError('Avatarlar alınamadı.');
    }
    return data;
  }

  /// Avatarı profil resmi yapar; yanıtta resmin anahtarı ve imzalı adresi.
  Future<UploadUserFileResponse> setAvatar(String key) async {
    final userId = await _storage.read(key: 'userId');
    final response =
        await _dio.put('users/$userId/avatar', data: {'key': key});
    final apiResponse = ApiResponse<UploadUserFileResponse>.fromJson(
      response.data,
      (data) => UploadUserFileResponse.fromJson(data as Map<String, dynamic>),
    );
    final data = apiResponse.data;
    if (apiResponse.errorCode != null || data == null) {
      throw StateError('Avatar kaydedilemedi.');
    }
    return data;
  }
}

/// Sunucu görünen adı kurala uymadığı için reddetti.
class DisplayNameRejected implements Exception {
  const DisplayNameRejected();
}
