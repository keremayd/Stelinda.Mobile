import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/app_shape_style.dart';
import 'package:stelinda/ui/widgets/clock_mark.dart';
import 'package:stelinda/ui/widgets/premium_ticket_mark.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';
import 'package:stelinda/ui/widgets/speaker_mark.dart';
import 'package:stelinda/ui/widgets/streak_freeze_flake.dart';
import 'package:stelinda/ui/widgets/surface_gloss.dart';

// # Bildirim kartı (23 Ara 2026)
//
// Kullanıcı: çıkışta, Premium'a hoş geldinde aynı panel açılıyor, "debug
// modda bir panel bildirimi gibi"; konsepte uygun olmalı (taslak A,
// `test/notice_concepts_preview_test.dart`). Önceki hâl Flutter'ın hazır
// alt şeridiydi: palet dışı renk, simgesiz, alt menünün üstünü örtüyordu.
//
// Kart durum çubuğunun altından iner. Malzemesi patikadaki durağan karonun:
// `163258` yüz, üstte cam kenar; dudağı yok, çünkü basılmaz. Renk yalnız
// simgede, anlamı simge taşır. Geçişler akıcı (kullanıcı: "pat diye ekrana
// düşüp pat diye kaybolmasın"): süzülerek iner, solarak yukarı kalkar; yeni
// mesaj gelirse kart kalkmaz, içeriği değişir; parmakla yukarı itilir.

/// Bildirimin simgesi; anlamı bu taşır, kart her mesajda aynı.
enum NoticeIcon {
  /// Yeşil tik: iş tamam.
  check,

  /// Kırmızı ünlem: bir şey olmadı.
  alert,

  /// Premium bileti.
  premium,

  /// Bilet.
  ticket,

  /// Seri koruması.
  freeze,

  /// Kapalı hoparlör.
  sound,

  /// Saat: bir şey bekleniyor.
  clock,
}

@immutable
class Notice {
  const Notice(
    this.message, {
    this.icon = NoticeIcon.check,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final NoticeIcon icon;

  /// Kartın sağında küçük düğme (büyük harfle, ARB'de yazıldığı gibi).
  final String? actionLabel;
  final VoidCallback? onAction;

  bool get hasAction => actionLabel != null && onAction != null;

  /// Kartın ekranda kalma süresi: kısa mesaj ~3 sn, uzunu en çok 5 sn;
  /// düğmeli kart 6 sn (dokunmaya vakit kalsın).
  Duration get holdDuration {
    if (hasAction) return const Duration(seconds: 6);
    final extra = math.max(0, message.length - 30) * 40;
    return Duration(milliseconds: math.min(5000, 2800 + extra));
  }
}

/// Ekranın tepesinde tek bir bildirim kartı; uygulamanın kök katmanında
/// durur, pencerelerin ve geçişlerin üstünde kalır.
abstract final class AppNotice {
  static OverlayEntry? _entry;
  static _NoticeHostState? _host;

  static void show(OverlayState overlay, Notice notice) {
    final host = _host;
    if (host != null && host.mounted) {
      host.present(notice);
      return;
    }
    final entry = OverlayEntry(
      builder: (_) => _NoticeHost(initial: notice),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// Kartı kaldırır (örn. çıkıştan sonra yeni ekran açılırken gerekmez;
  /// testler için).
  @visibleForTesting
  static void debugDismiss() => _host?._dismiss();

  static void _gone(_NoticeHostState host) {
    if (_host != host) return;
    _host = null;
    final entry = _entry;
    _entry = null;
    if (entry != null && entry.mounted) entry.remove();
  }
}

class _NoticeHost extends StatefulWidget {
  const _NoticeHost({required this.initial});

  final Notice initial;

  @override
  State<_NoticeHost> createState() => _NoticeHostState();
}

class _NoticeHostState extends State<_NoticeHost>
    with TickerProviderStateMixin {
  static const _enter = Duration(milliseconds: 460);
  static const _exit = Duration(milliseconds: 360);
  static const _flick = Duration(milliseconds: 240);

  /// Kartın yolu: 0 gizli, 1 yerinde. Eğri değerin içinde (animateTo'nun
  /// eğrisi), yani yön ortada değişse de kart sıçramaz: kalkarken gelen
  /// mesajda bulunduğu yerden süzülerek geri iner.
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);

  /// Parmakla itilen kartın yerine dönüşü.
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  late Notice _notice = widget.initial;
  final _cardKey = GlobalKey();
  Timer? _timer;
  double _drag = 0;
  double _settleFrom = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    AppNotice._host = this;
    _settle.addListener(() {
      setState(() => _drag =
          _settleFrom * (1 - Curves.easeOutCubic.transform(_settle.value)));
    });
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hareket azaltma ayarı ancak burada okunabilir (initState'te değil).
    if (_started) return;
    _started = true;
    _enterNow();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    _settle.dispose();
    if (AppNotice._host == this) {
      AppNotice._host = null;
      AppNotice._entry = null;
    }
    super.dispose();
  }

  bool get _calm => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Yeni mesaj: kart gizliyse ya da kalkıyorsa yeniden iner; yerindeyse
  /// kalkmaz, içeriği yumuşakça değişir.
  void present(Notice notice) {
    _timer?.cancel();
    setState(() => _notice = notice);
    // Yukarı itilip kalkarken gelen mesaj: kart yerine süzülerek döner.
    if (_drag != 0 && !_dragging) {
      _settleFrom = _drag;
      _settle.forward(from: 0);
    }
    if (_motion.status == AnimationStatus.completed) {
      _startTimer();
    } else {
      _enterNow();
    }
  }

  /// Yavaşlayarak iner (ani duruş yok).
  void _enterNow() {
    if (_calm) {
      _motion.value = 1; // durum "completed": süre başlar
      return;
    }
    final left = 1 - _motion.value;
    _motion.animateTo(
      1,
      duration: _enter * math.max(0.4, left),
      curve: Curves.easeOutCubic,
    );
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _startTimer();
    } else if (status == AnimationStatus.dismissed) {
      AppNotice._gone(this);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer(_notice.holdDuration, _dismiss);
  }

  /// Kalkış: sakin başlar, hızlanarak yukarı çıkar ve solar. Parmakla
  /// fırlatılan kart hızını korur: hızlı başlar, yavaşlayarak gider.
  void _dismiss({bool flicked = false}) {
    _timer?.cancel();
    if (!mounted || _motion.status == AnimationStatus.dismissed) return;
    if (_calm) {
      _motion.value = 0; // durum "dismissed": kart kalkar
      return;
    }
    _motion.animateBack(
      0,
      duration: (flicked ? _flick : _exit) * math.max(0.4, _motion.value),
      curve: flicked ? Curves.easeOutCubic : Curves.easeInCubic,
    );
  }

  double get _cardHeight => _cardKey.currentContext?.size?.height ?? 80;

  void _onDragStart(DragStartDetails _) {
    _timer?.cancel();
    _settle.stop();
    _dragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final dy = details.delta.dy;
    setState(() {
      // Aşağı çekince direnir, yukarı serbest.
      _drag = _drag + (dy > 0 && _drag >= 0 ? dy * 0.25 : dy);
      _drag = math.min(_drag, 14);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    if (_drag < -_cardHeight * 0.3 || velocity < -500) {
      // Kart parmağın bıraktığı yerden, parmağın hızıyla kalkar.
      _dismiss(flicked: true);
      return;
    }
    _settleFrom = _drag;
    _settle.forward(from: 0);
    if (_motion.status == AnimationStatus.completed) _startTimer();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final s = media.size.width / 750;

    return AnimatedBuilder(
      animation: _motion,
      builder: (context, child) {
        final v = _motion.value;
        // Kart boyunun yarısı kadar yukarıdan, belirerek ve çok az büyüyerek
        // iner; yolun yarısında görünür olmuştur.
        final fade = Curves.easeOut.transform((v / 0.55).clamp(0.0, 1.0));
        return Stack(children: [
          Positioned(
            left: 28 * s,
            right: 28 * s,
            top: media.padding.top + 12 * s,
            child: Transform.translate(
              offset: Offset(0, (1 - v) * -24 * s + _drag),
              child: FractionalTranslation(
                translation: Offset(0, (1 - v) * -0.5),
                child: Transform.scale(
                  scale: 0.96 + 0.04 * v,
                  alignment: Alignment.topCenter,
                  child: Opacity(opacity: fade, child: child),
                ),
              ),
            ),
          ),
        ]);
      },
      // Katman sayfaların dışında: metin stili (ve altındaki sarı hata
      // çizgisinin olmaması) için saydam Material.
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _dismiss,
          onVerticalDragStart: _onDragStart,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          onVerticalDragCancel: () {
            if (_dragging) _onDragEnd(DragEndDetails());
          },
          child: Semantics(
            liveRegion: true,
            container: true,
            child: RepaintBoundary(
              key: _cardKey,
              child: NoticeCard(
                scale: s,
                notice: _notice,
                onDismiss: _dismiss,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartın kendisi (önizlemeler ve testler de kullanır).
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.scale,
    required this.notice,
    this.onDismiss,
  });

  final double scale;
  final Notice notice;

  /// Düğmeye basılınca kartı kaldırır (düğme önce kendi işini yapar).
  final VoidCallback? onDismiss;

  static const _face = Color(0xFF163258);
  static const _rim = Color(0xFF40527E);
  static const _text = Color(0xFFE9EEF5);

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final radius = 32 * s;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _face,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: CustomPaint(
        painter: TopRimPainter(
          color: _rim,
          radius: radius,
          strokeWidth: AppShapeStyle.outline(3 * s),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(26 * s, 24 * s, 0, 24 * s),
          // Yeni mesaj aynı kartta: kartın boyu, eski içerik söndükten sonra
          // yenisi belirirken uyar; içerik kartın ortasında kalır, sıçramaz.
          child: AnimatedSize(
            duration: _NoticeBodyState.resize,
            curve: Curves.easeInOutCubic,
            alignment: Alignment.center,
            child: _NoticeBody(
              notice: notice,
              builder: (shown) => _row(s, shown),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(double s, Notice notice) {
    final onDismiss = this.onDismiss;
    return Padding(
      padding: EdgeInsets.only(right: (notice.hasAction ? 20 : 30) * s),
      child: Row(
        children: [
          SizedBox(
            width: 72 * s,
            child: Center(child: noticeIconOf(notice.icon, 60 * s)),
          ),
          SizedBox(width: 20 * s),
          Expanded(
            child: Text(
              notice.message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _text,
                fontFamily: AppTypography.family,
                fontSize: 28 * s,
                fontWeight: AppTypography.label,
                height: 1.25,
              ),
            ),
          ),
          if (notice.hasAction) ...[
            SizedBox(width: 18 * s),
            _ActionButton(
              scale: s,
              label: notice.actionLabel!,
              onPressed: () {
                notice.onAction!();
                onDismiss?.call();
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// İçeriğin değişimi: önce eski içerik söner (hafifçe yukarı), boş kartta
/// içerik değişir, yenisi alttan hafifçe yükselerek belirir. Kartın boyu
/// değişim anından başlayıp yeni içerik belirirken uyar; iki içerik hiçbir
/// karede birlikte görünmez.
class _NoticeBody extends StatefulWidget {
  const _NoticeBody({required this.notice, required this.builder});

  final Notice notice;
  final Widget Function(Notice notice) builder;

  @override
  State<_NoticeBody> createState() => _NoticeBodyState();
}

class _NoticeBodyState extends State<_NoticeBody>
    with SingleTickerProviderStateMixin {
  static const _out = Duration(milliseconds: 150);
  static const _in = Duration(milliseconds: 280);

  /// Kartın boyunun uyma süresi: yeni içeriğin belirmesiyle birlikte biter.
  static const resize = Duration(milliseconds: 280);

  /// 1: içerik görünür, 0: sönmüş.
  late final AnimationController _shownness =
      AnimationController(vsync: this, value: 1);
  late Notice _shown = widget.notice;
  bool _leaving = false;

  @override
  void didUpdateWidget(covariant _NoticeBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.notice, oldWidget.notice)) _change();
  }

  @override
  void dispose() {
    _shownness.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      setState(() => _shown = widget.notice);
      return;
    }
    setState(() => _leaving = true);
    try {
      await _shownness
          .animateBack(0,
              duration: _out * _shownness.value, curve: Curves.easeIn)
          .orCancel;
    } on TickerCanceled {
      return; // arada bir mesaj daha geldi; sırayı o sürdürür
    }
    if (!mounted) return;
    setState(() {
      _shown = widget.notice;
      _leaving = false;
    });
    _shownness.animateTo(1, duration: _in, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shownness,
      builder: (context, child) {
        final v = _shownness.value;
        // Giderken yukarı, gelirken aşağıdan: hareket hep aynı yönde.
        final dy = _leaving ? -(1 - v) * 0.08 : (1 - v) * 0.12;
        return FadeTransition(
          opacity: _shownness,
          child: FractionalTranslation(
            translation: Offset(0, dy),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ObjectKey(_shown),
        child: widget.builder(_shown),
      ),
    );
  }
}

/// Simgeler uygulamada zaten olanlar; hata ünlemi görev tikinin reçetesinde.
Widget noticeIconOf(NoticeIcon icon, double size) => switch (icon) {
      NoticeIcon.check => QuestCheckMark(size: size),
      NoticeIcon.alert => NoticeAlertMark(size: size),
      NoticeIcon.premium => PremiumTicketMark(width: size * 1.15),
      NoticeIcon.ticket =>
        Image.asset('assets/icons/ticket.png', width: size * 1.15),
      NoticeIcon.freeze => StreakFreezeFlake(size: size),
      NoticeIcon.sound => SpeakerMark(size: size * 0.9, muted: true),
      NoticeIcon.clock => ClockMark(size: size),
    };

/// Kartın düğmesi: uygulamanın basılabilir düğmesi, accent mavi.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.scale,
    required this.label,
    required this.onPressed,
  });

  final double scale;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final style = TextStyle(
      fontFamily: AppTypography.family,
      fontSize: 23 * s,
      fontWeight: AppTypography.action,
    );
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 48 * s;
    painter.dispose();
    return DepthPressableButton(
      text: label,
      width: width,
      height: 62 * s,
      radius: 18 * s,
      shadowOffset: 7 * s,
      backgroundColor: const Color(0xFF1CB1F5),
      shadowColor: const Color(0xFF1B84B5),
      fontSize: 23 * s,
      fontWeight: AppTypography.action,
      onPressed: onPressed,
    );
  }
}

/// Hata: görev tikinin ve yanlış işaretinin reçetesinde kırmızı disk, beyaz
/// ünlem. Yanlış cevabın X'i değil: hata bir cevap değil.
class NoticeAlertMark extends StatelessWidget {
  const NoticeAlertMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _AlertPainter());
}

class _AlertPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100;
    final disc = Path()
      ..addOval(
          Rect.fromCircle(center: Offset(50 * u, 48 * u), radius: 44 * u));
    canvas.drawPath(
      disc.shift(Offset(0, 7 * u)),
      Paint()..color = const Color(0xFF9A1414),
    );
    canvas.drawPath(disc, Paint()..color = const Color(0xFFF52A2A));
    final bar = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(50 * u, 27 * u), Offset(50 * u, 52 * u), bar);
    canvas.drawCircle(
        Offset(50 * u, 70 * u), 8.5 * u, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
