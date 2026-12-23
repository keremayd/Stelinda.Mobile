import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:stelinda/services/web_media.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/karty_card_material.dart';

// # Tanışma kartı döner: arkasında kelimenin ana dildeki karşılığı
//
// 23 Ara 2026, kullanıcı: görselden anlamayan kullanıcı kelimenin kendi
// dilindeki karşılığına bakabilsin, yalnız tanışmada. Kartın yüzüne düğme
// ya da yazı eklenmez (bir "i" düğmesi reddedildi: "zorlama bir yerleşim");
// kart bir nesne olarak döner, arkasında karşılık yazar. Almanca yazmaz.
//
// Dönerken kart kâğıt gibi incelmez: kalınlığı, dururken görünen alt bantla
// aynı katı levhadır (kullanıcı: "dönerken incecik duruyor, kötü"). Kalınlık
// yüzün biçiminde üst üste dizilmiş koyu katmanlardır; dururken alt bant,
// döndükçe yan kenar olur, köşede tek parça kalır (ikinci tur: kenar ile alt
// bant iki ayrı parça gibi duruyordu).

/// Testler için: null değilse depolama okunmaz. true: ipucu görülmüş sayılır,
/// kart kendiliğinden kalkmaz; false: her yeni kartta kalkar.
/// `test/flutter_test_config.dart` true yapar (testlerde depolama asılı
/// kalıyor).
@visibleForTesting
bool? debugKartyFlipHintOverride;

/// "Bu kart döner" ipucu: ilk yeni kelimelerde kart bir kez kenarından
/// kalkıp yerine oturur. Kullanıcı kartı bir kez çevirince ya da ipucu
/// [maxPeeks] kartta görülünce bir daha olmaz (kullanıcı: "bir kere
/// öğrendikten sonra rahatsız etmesek daha iyi"). Bilgi cihazda; okunamazsa
/// ipucu çıkmaz.
class KartyFlipHint {
  KartyFlipHint._();

  static const maxPeeks = 3;
  static const _flippedKey = 'kartyFlip.flipped';
  static const _peeksKey = 'kartyFlip.peeks';
  static const _timeout = Duration(seconds: 2);

  @visibleForTesting
  static FlutterSecureStorage storage = const FlutterSecureStorage();

  /// Bu oturumda çevrildiyse depolamaya sormaya gerek yok.
  static bool _flippedThisRun = false;

  @visibleForTesting
  static void debugReset() => _flippedThisRun = false;

  static Future<bool> shouldPeek() async {
    final override = debugKartyFlipHintOverride;
    if (override != null) return !override;
    if (_flippedThisRun) return false;
    try {
      if (await storage.read(key: _flippedKey).timeout(_timeout) != null) {
        return false;
      }
      final peeks = int.tryParse(
              await storage.read(key: _peeksKey).timeout(_timeout) ?? '') ??
          0;
      return peeks < maxPeeks;
    } catch (error) {
      if (kDebugMode) debugPrint('Kart ipucu bilgisi okunamadı: $error');
      return false;
    }
  }

  static Future<void> recordPeek() async {
    if (debugKartyFlipHintOverride != null) return;
    try {
      final peeks = int.tryParse(
              await storage.read(key: _peeksKey).timeout(_timeout) ?? '') ??
          0;
      await storage.write(key: _peeksKey, value: '${peeks + 1}');
    } catch (error) {
      if (kDebugMode) debugPrint('Kart ipucu bilgisi yazılamadı: $error');
    }
  }

  static Future<void> recordFlip() async {
    if (_flippedThisRun) return;
    _flippedThisRun = true;
    if (debugKartyFlipHintOverride != null) return;
    try {
      await storage.write(key: _flippedKey, value: '1');
    } catch (error) {
      if (kDebugMode) debugPrint('Kart ipucu bilgisi yazılamadı: $error');
    }
  }
}

/// Kart, kalınlığı olan tek parça bir levha gibi çizilir.
///
/// [angle] 0'da ön yüz, pi'de arka yüz görünür; [sink] 1'de yüz basılmış
/// düğme gibi kalınlığına çöker. Kalınlık [depth] (kartın alt bandı) kadar,
/// [_layers] + 1 koyu katmandan oluşur: her katman levhanın içinde bir
/// derinlikte, döndükçe yana kayar; uygulamanın kalınlık dili gereği
/// derinliği kadar da aşağı iner. Böylece dururken görünen alt bant ile
/// dönerken görünen yan kenar aynı cismin iki yüzü olur.
///
/// `saveLayer` yok, `ShaderMask` yok: her parça yalnız dönüşümle çizilir
/// (CLAUDE.md §4.4, hareket eden bilette katman takılması).
class KartyFlipSlab extends StatelessWidget {
  const KartyFlipSlab({
    super.key,
    required this.size,
    required this.depth,
    required this.radius,
    required this.angle,
    required this.sink,
    required this.front,
    required this.back,
  });

  final Size size;
  final double depth;
  final double radius;
  final double angle;
  final double sink;

  /// Yüzler kartın tam boyunda, yüz rengi ve kenarıyla birlikte.
  final Widget front;
  final Widget back;

  static const _layers = 12;

  /// Hafif perspektif: yaklaşan kenar kelimenin satırına binmesin.
  static const _perspective = 0.0006;

  @override
  Widget build(BuildContext context) {
    final w = size.width;
    final h = size.height;
    final t = depth;
    final cos = math.cos(angle);
    final lift = 1 + 0.025 * math.sin(angle.clamp(0.0, math.pi));
    final center = Offset(w / 2, h / 2);

    // Levha ortası etrafında döner; görünen yüz ekran düzleminde durur,
    // dururken boyu değişmez.
    Matrix4 turn(double z) => Matrix4.identity()
      ..setEntry(3, 2, _perspective)
      ..scaleByDouble(lift, lift, 1.0, 1.0)
      ..translateByDouble(0, 0, t / 2, 1)
      ..rotateY(angle)
      ..translateByDouble(0, 0, z, 1);

    // Ekrandaki aşağı kayma: izleyiciye yakın yüz 0, uzak yüz [depth];
    // yan dönükken hepsi 0. Basılınca yüz kalınlığına oturur.
    double drop(double z) {
      final share = (z * cos + (t / 2) * cos.abs()) / t;
      return t * math.max(share, sink * cos.abs());
    }

    Widget at(double z, Widget child, {Key? key}) => Positioned(
          key: key,
          left: 0,
          top: 0,
          width: w,
          height: h,
          child: Transform.translate(
            offset: Offset(0, drop(z)),
            child: Transform(transform: turn(z), origin: center, child: child),
          ),
        );

    final layer = DecoratedBox(
      decoration: BoxDecoration(
        color: KartyCardMaterial.base,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    final showFront = cos >= 0;

    return SizedBox(
      width: w,
      height: h + t,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Katmanların hepsi aynı renkte: aralarındaki sıra görünmez.
          for (var i = 0; i <= _layers; i++)
            at(-t / 2 + t * i / _layers, layer, key: ValueKey('slab-$i')),
          // Görünen yüz hep en yakındaki: en son çizilir. Öbür yüz ekranda
          // tutulur ama çizilmez; dönüşte görseli yeniden yüklenmez.
          at(
            -t / 2,
            Offstage(offstage: !showFront, child: front),
            key: const ValueKey('slab-front'),
          ),
          at(
            t / 2,
            Offstage(
              offstage: showFront,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.rotationY(math.pi),
                child: back,
              ),
            ),
            key: const ValueKey('slab-back'),
          ),
        ],
      ),
    );
  }
}

/// Kartın arka yüzünün içi: nesnenin silüeti kartın kendi koyu tonunda
/// (patikadaki kilitli ünitenin silüet dili), üstünde ana dildeki karşılık.
/// "doktor (erkek)" gibi parantezli ek ayrı, küçük satıra iner.
class KartyMeaningFace extends StatelessWidget {
  const KartyMeaningFace({
    super.key,
    required this.scale,
    required this.imagePath,
    required this.label,
    required this.meaning,
    required this.cardWidth,
    required this.cardHeight,
    required this.borderWidth,
  });

  final double scale;
  final String imagePath;
  final String label;
  final String meaning;
  final double cardWidth;
  final double cardHeight;
  final double borderWidth;

  static const _text = Color(0xFFE9EEF5);
  static const _muted = Color(0xFF8FA0B5);

  /// "doktor (erkek)" → ("doktor", "erkek").
  static (String, String?) split(String meaning) {
    final match =
        RegExp(r'^(.+?)\s*\(([^()]+)\)\s*$').firstMatch(meaning.trim());
    if (match == null) return (meaning.trim(), null);
    return (match.group(1)!, match.group(2)!);
  }

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final innerHeight = cardHeight - 2 * borderWidth;
    final (head, note) = split(meaning);
    return Padding(
      padding: EdgeInsets.all(borderWidth),
      child: Stack(
        children: [
          // Ön yüzdeki görselin yeri ve boyu.
          Positioned.fill(
            top: innerHeight * .09,
            bottom: innerHeight * .10,
            child: Center(
              child: Image(
                image: localImage(imagePath),
                fit: BoxFit.contain,
                width: (cardWidth - 2 * borderWidth) * .92,
                height: innerHeight * .81,
                color: KartyCardMaterial.base,
                colorBlendMode: BlendMode.srcIn,
              ),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 40 * s),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: _muted,
                        fontFamily: AppTypography.family,
                        fontSize: 28 * s,
                        fontWeight: AppTypography.caption,
                      ),
                    ),
                    SizedBox(height: 6 * s),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        head,
                        maxLines: 1,
                        style: TextStyle(
                          color: _text,
                          fontFamily: AppTypography.displayFamily,
                          fontSize: 92 * s,
                          fontWeight: AppTypography.heading,
                          height: 1.1,
                        ),
                      ),
                    ),
                    if (note != null) ...[
                      SizedBox(height: 2 * s),
                      Text(
                        '($note)',
                        style: TextStyle(
                          color: _muted,
                          fontFamily: AppTypography.family,
                          fontSize: 32 * s,
                          fontWeight: AppTypography.label,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
