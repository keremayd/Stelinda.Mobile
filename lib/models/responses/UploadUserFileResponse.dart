import 'package:json_annotation/json_annotation.dart';

part 'UploadUserFileResponse.g.dart';

@JsonSerializable()
class UploadUserFileResponse {
  final String id;
  final String signedUrl;

  /// Kaydedilen resmin nesne anahtarı (fotoğraf ya da avatar). Cihaz bunu
  /// saklar; ana ekran tazelenince aynı resim yeniden inmesin.
  final String? profilePhoto;

  UploadUserFileResponse(
      {required this.id, required this.signedUrl, this.profilePhoto});

  factory UploadUserFileResponse.fromJson(Map<String, dynamic> json) => _$UploadUserFileResponseFromJson(json);
  Map<String, dynamic> toJson() => _$UploadUserFileResponseToJson(this);
}