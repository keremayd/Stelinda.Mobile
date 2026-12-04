import 'package:json_annotation/json_annotation.dart';

part 'User.g.dart';

@JsonSerializable()
class User {
  final String userId;
  final String? firstName;
  final String? lastName;
  final String? displayName;
  String? profilePhotoUrl;
  final String userNickname;
  final String userName;
  final int? userRank;

  User({required this.userId, required this.firstName, required this.lastName, required this.displayName, required this.profilePhotoUrl, required this.userNickname,  required this.userName, required this.userRank});

  /// Görünen ad değişince (profildeki kalem ya da sunucudan gelen tazeleme):
  /// ad tek alan, soyad artık tutulmaz.
  User withDisplayName(String name) => User(
        userId: userId,
        firstName: name,
        lastName: '',
        displayName: name,
        profilePhotoUrl: profilePhotoUrl,
        userNickname: userNickname,
        userName: userName,
        userRank: userRank,
      );

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);
  Map<String, dynamic> toJson() => _$UserToJson(this);
}
