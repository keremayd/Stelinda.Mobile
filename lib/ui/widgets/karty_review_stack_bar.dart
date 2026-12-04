import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Rövanş'ın ilerleme çubuğu: yatırılmış bir deney tüpü (4 Ara 2026,
/// kullanıcı onayı). Her kademenin ucu basık bir bombe; kademe sınırı çizgi
/// değil, o bombenin koyu hilal gölgesi. Dolgunun ilerleyen ucu da aynı
/// bombe, tam kademede sınırın hilaline oturur. Tüpün alt bandı koyu, tepede
/// parlama: silindir hacmi. Sabit kalınlıkta yarım daire bölme ")" harfi
/// gibi okunuyordu (kullanıcı).
class KartyReviewStackBar extends StatelessWidget {
  const KartyReviewStackBar({
    super.key,
    required this.width,
    required this.height,
    required this.completedStack,
    required this.totalStack,
  });

  final double width;
  final double height;
  final int completedStack;
  final int totalStack;

  @override
  Widget build(BuildContext context) {
    final safeTotal = math.max(totalStack, 1);
    final safeCompleted = completedStack.clamp(0, safeTotal);
    // 12'den çok kademede bölme sayılamayacak kadar sık; yalnız dolgu.
    final segmentCount = safeTotal <= 12 ? safeTotal : 0;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: safeCompleted / safeTotal),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => CustomPaint(
        size: Size(width, height),
        painter: KartyReviewTubePainter(
          progress: progress,
          segmentCount: segmentCount,
        ),
      ),
    );
  }
}

class KartyReviewTubePainter extends CustomPainter {
  const KartyReviewTubePainter({
    required this.progress,
    required this.segmentCount,
  });

  final double progress;
  final int segmentCount;

  static const _fill = Color(0xFF93D334);
  static const _fillLight = Color(0xFFA7E33F);
  static const _fillDeep = Color(0xFF628C22);
  // Süre çubuğuyla aynı yuva (patikadaki boş taşların laciverti).
  static const _track = Color(0xFF163258);
  static const _trackDeep = Color(0xFF0B2143);

  /// Bombenin yatay yarıçapı, yüksekliğe oranla (yarım daire 0,5 olurdu).
  static const domeShare = 0.32;

  /// Hilalin iç kenarı: tepede ve dipte dış kenarla birleşir, ortada açılır.
  static const _domeInnerShare = 0.10;

  /// Tüpün alt bandının başladığı yer.
  static const _bandTop = 0.74;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = h / 2;
    final rx = h * domeShare;
    final fillWidth = w * progress.clamp(0.0, 1.0);
    final band = Rect.fromLTRB(0, h * _bandTop, w, h);

    canvas.save();
    canvas.clipRRect(RRect.fromLTRBR(0, 0, w, h, Radius.circular(r)));

    // Boş tüp
    canvas.drawRect(Offset.zero & size, Paint()..color = _track);
    canvas.drawRect(band, Paint()..color = _trackDeep);

    // Dolgu: solda tüpün yuvarlak ucu, sağda bombe
    final fill = Path()
      ..addRRect(RRect.fromLTRBAndCorners(
        0,
        0,
        fillWidth,
        h,
        topLeft: Radius.circular(r),
        bottomLeft: Radius.circular(r),
        topRight: Radius.elliptical(rx, r),
        bottomRight: Radius.elliptical(rx, r),
      ));
    final filled = fillWidth > 0;
    if (filled) {
      canvas.drawPath(
        fill,
        Paint()
          ..shader = const LinearGradient(colors: [_fill, _fillLight])
              .createShader(Rect.fromLTWH(0, 0, fillWidth, h)),
      );
      canvas.save();
      canvas.clipPath(fill);
      canvas.drawRect(band, Paint()..color = _fillDeep);
      canvas.restore();
    }

    // Kademe uçlarının gölgesi: dolgunun içinde yeşilin koyusu, boşta
    // tüpün koyusu. Dolgunun kendi ucu da gölgelenir.
    final empty = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      fill,
    );
    for (var index = 1; index < segmentCount; index++) {
      final crescent = _crescent(w * index / segmentCount, h);
      if (filled) {
        canvas.save();
        canvas.clipPath(fill);
        canvas.drawPath(crescent, Paint()..color = _fillDeep);
        canvas.restore();
      }
      canvas.save();
      canvas.clipPath(empty);
      canvas.drawPath(crescent, Paint()..color = _trackDeep);
      canvas.restore();
    }
    // Tüpün ucuna varınca bombe yok, tüpün yuvarlak ucu kalır.
    if (fillWidth > rx && fillWidth < w - r) {
      canvas.save();
      canvas.clipPath(fill);
      canvas.drawPath(_crescent(fillWidth, h), Paint()..color = _fillDeep);
      canvas.restore();
    }

    // Camın parlaması: dolgunun tepesinde, bombeye girmeden biter.
    final glossEnd = fillWidth - rx - h * 0.1;
    if (glossEnd > h * 0.34 + h * 0.22) {
      canvas.drawRRect(
        RRect.fromLTRBR(
            h * 0.34, h * 0.12, glossEnd, h * 0.34, Radius.circular(h)),
        Paint()..color = Colors.white,
      );
    }
    canvas.restore();
  }

  /// Sınırı [end]'de biten kademenin bombesi: dış kenar yarım elips
  /// (dolgunun ucu), iç kenar daha basık bir yarım elips.
  static Path _crescent(double end, double h) {
    final rx = h * domeShare;
    final cx = end - rx;
    final r = h / 2;
    return Path()
      ..moveTo(cx, 0)
      ..arcTo(
        Rect.fromCenter(center: Offset(cx, r), width: 2 * rx, height: h),
        -math.pi / 2,
        math.pi,
        false,
      )
      ..arcTo(
        Rect.fromCenter(
            center: Offset(cx, r), width: 2 * h * _domeInnerShare, height: h),
        math.pi / 2,
        -math.pi,
        false,
      )
      ..close();
  }

  @override
  bool shouldRepaint(covariant KartyReviewTubePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.segmentCount != segmentCount;
}
