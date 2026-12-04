/// Kayıt: görünen ad, e-posta, şifre (4 Ara 2026'dan beri soyad yok).
class SignUpRequest {
  final String displayName;
  final String password;
  final String email;

  SignUpRequest({required this.displayName, required this.password, required this.email});
}