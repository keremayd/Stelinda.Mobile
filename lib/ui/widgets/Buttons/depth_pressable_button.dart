import 'dart:async';

import 'package:stelinda/ui/app_typography.dart';
import 'app_button_style.dart';
import 'press_haptic.dart';
import 'package:flutter/material.dart';

/// [DepthPressableButton.pressDemo] için sinyal: [press] düğmeyi kullanıcının
/// yerine basılmış gibi çökertir (rehberli geçiş, 23 Ara 2026).
class PressDemoSignal extends ChangeNotifier {
  void press() => notifyListeners();
}

class DepthPressableButton extends StatefulWidget {
  const DepthPressableButton({
    super.key,
    this.text,
    this.child,
    required this.width,
    required this.height,
    required this.radius,
    required this.shadowOffset,
    this.roundedDepthOverride,
    required this.backgroundColor,
    required this.shadowColor,
    required this.fontSize,
    required this.onPressed,
    this.fontWeight = AppTypography.action,
    this.enabled = true,
    this.haptic = true,
    this.pressDemo,
  }) : assert(
          (text == null) != (child == null),
          'Provide exactly one of text or child.',
        );

  final String? text;
  final Widget? child;
  final double width;
  final double height;
  final double radius;
  final double shadowOffset;

  /// Ortak yuvarlak stil açıkken kullanılacak alt katman kalınlığı.
  final double? roundedDepthOverride;
  final Color backgroundColor;
  final Color shadowColor;
  final double fontSize;
  final FontWeight fontWeight;
  final VoidCallback onPressed;
  final bool enabled;

  /// Çökerken hafif titreşim (`pressHaptic`). Cevap karolarında kapalı:
  /// parmak kalkınca cevabın kendi titreşimi geliyor, ikisi elde çift vuruş
  /// gibi hissediliyordu (4 Ara 2026, kullanıcı).
  final bool haptic;

  /// Kullanıcının yerine basma (rehberli geçiş, 23 Ara 2026): her
  /// bildirimde yüz dokunulmuş gibi çöker ve kalkar, titreşir. [onPressed]
  /// çağrılmaz; basılınca olacak işi çağıran kendisi yapar.
  final Listenable? pressDemo;

  @override
  State<DepthPressableButton> createState() => _DepthPressableButtonState();
}

class _DepthPressableButtonState extends State<DepthPressableButton> {
  /// Kaydırılabilir listede (patika, lig) dokunuş tanıyıcısı kaydırmayla
  /// yarıştığı için hızlı dokunuşta onTapDown ile onTapUp aynı karede
  /// geliyor ve çökme hiç görünmüyordu; yalnız basılı tutunca çöküyordu
  /// (6 Ara 2026, kullanıcı). Basılı görünüm en az bu kadar sürer; Görevler'in
  /// `_ClaimButton`'ıyla aynı süre.
  static const minPressDuration = Duration(milliseconds: 120);

  bool _isPressed = false;

  /// Çökmenin en kısa süresi dolana kadar kurulu.
  Timer? _hold;

  /// Parmak kalktı ama en kısa süre dolmadı: süre dolunca yüz kalkar.
  bool _releasePending = false;

  @override
  void initState() {
    super.initState();
    widget.pressDemo?.addListener(_demoPress);
  }

  void _demoPress() {
    if (!mounted || !widget.enabled) return;
    _press();
    _unpress();
  }

  @override
  void didUpdateWidget(covariant DepthPressableButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pressDemo != widget.pressDemo) {
      oldWidget.pressDemo?.removeListener(_demoPress);
      widget.pressDemo?.addListener(_demoPress);
    }
    if (!widget.enabled) {
      _hold?.cancel();
      _hold = null;
      _isPressed = false;
    }
  }

  @override
  void dispose() {
    widget.pressDemo?.removeListener(_demoPress);
    _hold?.cancel();
    super.dispose();
  }

  void _press() {
    _hold?.cancel();
    _releasePending = false;
    setState(() => _isPressed = true);
    _hold = Timer(minPressDuration, () {
      _hold = null;
      if (_releasePending && mounted) setState(() => _isPressed = false);
    });
    if (widget.haptic) pressHaptic(context);
  }

  /// Parmak kalkınca yüz, çökmüş hâli en az [minPressDuration] gösterdikten
  /// sonra kalkar. Kaydırma dokunuşu iptal ederse beklemeden kalkar.
  void _unpress({bool immediately = false}) {
    if (immediately || _hold == null) {
      _hold?.cancel();
      _hold = null;
      setState(() => _isPressed = false);
      return;
    }
    _releasePending = true;
  }

  @override
  Widget build(BuildContext context) {
    final isVisuallyPressed = _isPressed || !widget.enabled;
    final geometry = AppButtonStyle.resolve(
      width: widget.width,
      totalHeight: widget.height + widget.shadowOffset,
      legacyRadius: widget.radius,
      legacyDepth: widget.shadowOffset,
      roundedDepthOverride: widget.roundedDepthOverride,
    );

    return Semantics(
      button: true,
      enabled: widget.enabled,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: widget.enabled ? 1 : 0.45,
        child: GestureDetector(
          onTapDown: widget.enabled ? (_) => _press() : null,
          onTapCancel:
              widget.enabled ? () => _unpress(immediately: true) : null,
          onTapUp: widget.enabled
              ? (_) {
                  _unpress();
                  widget.onPressed();
                }
              : null,
          child: SizedBox(
            width: widget.width,
            height: geometry.faceHeight + geometry.depth,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: geometry.depth,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 60),
                    opacity: isVisuallyPressed ? 0 : 1,
                    child: Container(
                      width: widget.width,
                      height: geometry.faceHeight,
                      decoration: BoxDecoration(
                        color: widget.shadowColor,
                        borderRadius: BorderRadius.circular(geometry.radius),
                      ),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 80),
                  curve: Curves.easeOut,
                  left: 0,
                  top: isVisuallyPressed ? geometry.depth : 0,
                  width: widget.width,
                  height: geometry.faceHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.backgroundColor,
                      borderRadius: BorderRadius.circular(geometry.radius),
                    ),
                    alignment: Alignment.center,
                    child: widget.child ??
                        Text(
                          widget.text!,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: widget.fontSize,
                            fontWeight: widget.fontWeight,
                            fontFamily: AppTypography.family,
                          ),
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
