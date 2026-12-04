import 'package:flutter/material.dart';
import 'package:stelinda/models/User.dart';
import 'package:provider/provider.dart';

import '../models/responses/GetSavedVideosByIdResponse.dart';
import '../services/AuthenticationService.dart';
import '../services/VideoService.dart';

class UserProvider with ChangeNotifier {
  final List<GetSavedVideosByIdResponse> _savedVideos = [];
  bool _isLoaded = false;

  User? _user;

  User? get user => _user;
  List<GetSavedVideosByIdResponse> get savedVideos => List.unmodifiable(_savedVideos); // Dışarıdan değiştirilemez liste
  bool get isLoaded => _isLoaded;

  Future<bool> getSavedVideos(BuildContext context) async {
    final videoService = Provider.of<VideoService>(context, listen: false);

    _savedVideos.clear();
    var apiResponse = await videoService.savedVideos();
    if (apiResponse.errorCode == null) {
      _isLoaded = false;
      notifyListeners();

      for (var savedVideo in apiResponse.data!) {
        _savedVideos.add(
          GetSavedVideosByIdResponse(
            userVideoId: savedVideo.userVideoId,
            userId: savedVideo.userId,
            video: savedVideo.video,
            savedDate: savedVideo.savedDate,
          ),
        );
      }

      _isLoaded = true;
      notifyListeners();
      return true;
    }

    return false;
  }

  /// Fotoğraf her değişince artar. Yeni fotoğraf aynı dosya adına yazılıyor;
  /// `Image.file` aynı adı görünce eski resmi göstermeyi sürdürüyordu.
  int get photoVersion => _photoVersion;
  int _photoVersion = 0;

  Future<void> setProfilePhoto(String profilePhotoUrl) async {
    _user!.profilePhotoUrl = profilePhotoUrl;
    _photoVersion++;
    notifyListeners();
  }

  /// Görünen ad değişti (profildeki kalem ya da sunucudan gelen tazeleme):
  /// ekrandaki ve cihazda saklanan kullanıcı birlikte güncellenir, açılışta
  /// eski ad geri gelmesin. Ad aynıysa hiçbir şey yapmaz.
  Future<void> syncDisplayName(String name) async {
    final user = _user;
    if (user == null || user.displayName == name) return;
    _user = user.withDisplayName(name);
    notifyListeners();
    try {
      await AuthService.storeSessionUser(_user!);
    } catch (_) {
      // Kopya yazılamazsa sonraki açılışta sunucudan yine tazelenir.
    }
  }

  void setUser(User user) {
    _user = user;
    notifyListeners();
  }

  void clearUser() {
    _user = null;
    notifyListeners();
  }
}
