/// Profil resmi penceresinin listesi (`GET users/{id}/avatars`, 22 Ara 2026).
class AvatarListResponse {
  AvatarListResponse({
    required this.currentKey,
    required this.isPremiumUser,
    required this.items,
  });

  /// Gösterilen resmin nesne anahtarı (avatar ya da premium avatar).
  final String currentKey;

  /// Premium sürüyor mu; değilse premium avatarlar kilitli.
  final bool isPremiumUser;

  /// Önce ücretsizler, sonra premium olanlar.
  final List<AvatarListItem> items;

  factory AvatarListResponse.fromJson(Map<String, dynamic> json) =>
      AvatarListResponse(
        currentKey: json['currentKey'] as String? ?? '',
        isPremiumUser: json['isPremiumUser'] as bool? ?? false,
        items: (json['items'] as List<dynamic>? ?? const [])
            .map((e) => AvatarListItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class AvatarListItem {
  AvatarListItem({required this.key, required this.url, this.premium = false});

  final String key;

  /// İmzalı adres; görsel `CachedSignedImage` ile nesne anahtarına göre saklanır.
  final String url;

  final bool premium;

  factory AvatarListItem.fromJson(Map<String, dynamic> json) => AvatarListItem(
        key: json['key'] as String? ?? '',
        url: json['url'] as String? ?? '',
        premium: json['premium'] as bool? ?? false,
      );
}
