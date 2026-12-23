import 'package:stelinda/models/karty_path.dart';

/// Oyunun Karty Yolu'nda hangi adımdan açıldığı (`/kartyquiz` rota
/// argümanı). Yoksa oyun eski sonsuz akışta açılır (ör. Artikel'in kilitli
/// ekranından) ve özet gösterilmez.
class KartySessionArgs {
  const KartySessionArgs({
    required this.unit,
    this.deck,
    this.reviewCount = 0,
    this.reinforce = false,
    this.daily = false,
  });

  /// Adımın ünitesi, oyun başındaki hâliyle: özetteki ünite çubuğu buradan
  /// başlar.
  final KartyUnit unit;

  /// Oynanacak deste; yalnız tekrar adımında null.
  final int? deck;

  /// Oyun başında vadesi gelmiş tekrar. Deste yokken bu da sıfırsa oyun
  /// baştan pratiktir: bitişi sunucu değil tur uzunluğu belirler.
  final int reviewCount;

  /// Ünitenin pekiştirme oyunu: kartlar ünitenin pekişmemiş kelimelerinden
  /// gelir, tur [reinforceRound] cevapla biter, doğru bilinen kelime pekişir.
  final bool reinforce;

  /// Günün tekrarı (4 Ara 2026): patikanın sol yan durağından, biletsiz
  /// açılan yalnız tekrar oyunu. Deste yok; tur sunucunun tekrar payıyla
  /// ([dailyRound]) ya da vakti gelen bitince biter. Özette pratik turu
  /// yok (bedava puan olurdu); vakti gelen kaldıysa "Bir tur daha".
  final bool daily;

  /// Günün tekrarının bir turu; sunucudaki yalnız tekrar oyununun payı
  /// (`KartyDeckRules.ReviewsPerReviewGame`).
  static const dailyRound = 15;

  /// Pekiştirme turunun uzunluğu: bir bilet sekiz soru; ünitenin bütün
  /// pekiştirmesi tek girişte bitmez (kullanıcı, 24 Kas 2026).
  static const reinforceRound = 8;

  /// Pratik turu bu kadar cevapla biter, "Pratik tamam!" açılır. Turun sonu
  /// yokken on dakika oynayan kullanıcı "bunun sonu yok mu?" diye sordu
  /// (12 Kas 2026); Duolingo'da da pratik belli sayıda soruyla biter. Oyun
  /// özetindeki tur kartı da bu sayıyı yazar.
  static const practiceRound = 10;

  /// Bitişi sorulacak bir işi var mı.
  bool get hasWork => deck != null || reviewCount > 0 || reinforce;
}
