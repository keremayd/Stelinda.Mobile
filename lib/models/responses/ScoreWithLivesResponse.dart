import 'package:json_annotation/json_annotation.dart';
import 'package:stelinda/models/responses/DailyActivityResponse.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';

part 'ScoreWithLivesResponse.g.dart';

@JsonSerializable()
class ScoreWithLivesResponse {
  /// Eski zorluk termostatı. 4 Kas 2026'dan beri sunucuda oynatılmıyor ve
  /// hiçbir şeyi belirlemiyor; içerik Karty Yolu'nda ünitelerle açılıyor.
  /// Yanıtta durduğu için modelde; kullanıcıya gösterilmez.
  int score;

  /// İlerleme sayacı: yalnızca doğru cevapta artar. Ekranda gösterilen sayı.
  @JsonKey(defaultValue: 0)
  int experience;

  int lives;

  /// Bilet tavanı.
  @JsonKey(defaultValue: 5)
  int maxLives;

  /// Sıradaki biletin geleceği an; tavandayken null.
  DateTime? nextTicketAt;

  /// Bir biletin yenilenme süresi, dakika. Tavandayken geri sayım yok;
  /// bilet penceresi kuralı bununla söyler. Eski sunucu göndermez, 0 okunur.
  @JsonKey(defaultValue: 0)
  int ticketRegenMinutes;

  LeagueProgressResponse? league;

  /// Ana ekranın üst şeridi için: günlük seri ve elde kalan koruma.
  ///
  /// Profil istatistikleri ucundan da geliyor ama ana ekran o ucu çağırmıyor;
  /// üst şerit veriyi zaten çektiği bu yanıttan okuyor.
  @JsonKey(defaultValue: 0)
  int streak;

  /// Geçmişte ulaşılan en uzun seri; ana ekrandaki sahneleri seçer.
  @JsonKey(defaultValue: 0)
  int longestStreak;

  @JsonKey(defaultValue: 0)
  int freezeCount;

  /// Bugün gerçekten oynandı mı. Seri sayısı bunu söylemiyor: "2" yazması
  /// bugünün kurtarıldığı anlamına gelmez.
  @JsonKey(defaultValue: false)
  bool playedToday;

  /// Son yedi gün; ana ekrandaki seri şeridi için. Profildeki şeritle aynı
  /// modeli kullanır (`toStrip()` ile çevrilir).
  @JsonKey(defaultValue: <DailyActivityDay>[])
  List<DailyActivityDay> streakWeek;

  /// Premium üyenin bileti sınırsız; sunucu oyuna girerken bilet düşmez.
  @JsonKey(defaultValue: false)
  bool isPremium;

  DateTime? premiumUntil;

  /// Görünen ad (4 Ara 2026). Cihazdaki oturum kopyası bununla tazelenir:
  /// ad başka cihazda değişmiş ya da eski oturumda "Ad Soyad" kalmış olabilir.
  /// Eski sunucu göndermez, null okunur ve kopya olduğu gibi kalır.
  String? displayName;

  /// Profil resminin nesne anahtarı: yüklenen fotoğraf, seçilen ya da
  /// varsayılan avatar (22 Ara 2026). Cihazdaki kopya anahtar değişince
  /// tazelenir. Eski sunucu göndermez, null okunur.
  String? profilePhotoKey;

  /// Profil resminin imzalı adresi.
  String? profilePhotoUrl;

  ScoreWithLivesResponse({
    required this.score,
    required this.experience,
    required this.lives,
    required this.maxLives,
    this.nextTicketAt,
    this.ticketRegenMinutes = 0,
    this.league,
    this.streak = 0,
    this.longestStreak = 0,
    this.freezeCount = 0,
    this.playedToday = false,
    this.streakWeek = const <DailyActivityDay>[],
    this.isPremium = false,
    this.premiumUntil,
    this.displayName,
    this.profilePhotoKey,
    this.profilePhotoUrl,
  });

  factory ScoreWithLivesResponse.fromJson(Map<String, dynamic> json) =>
      _$ScoreWithLivesResponseFromJson(json);
  Map<String, dynamic> toJson() => _$ScoreWithLivesResponseToJson(this);
}
