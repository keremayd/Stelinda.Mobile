import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/Buttons/secondary_action_button.dart';
import 'package:stelinda/ui/widgets/app_shape_style.dart';
import 'package:stelinda/ui/widgets/points_star_icon.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';

/// Oyunun duraklatma penceresi (6 Ara 2026, kullanıcı onayı; taslak
/// `test/pause_menu_concepts_preview_test.dart`, seçilen A).
///
/// Uygulamanın öteki pencerelerinin dili (bilet penceresi): yüz sayfa
/// zemini, kontur ve alt dudak `0B2143`. Başlığın altında oyunun yeri
/// ("Ünite 1 · Deste 2"), altında bu oyunun sayıları oturum özetindeki
/// hücrelerle. Önceki pencere düz `0B2143` levhaydı; "Oyundan çık"
/// düğmesinin yüzü pencereyle aynı tondaydı (kontrast 1,01:1), büyük ⏸
/// başlığı tekrarlıyordu ve tek bilgi kırmızı alevli "0 Doğru serisi"ydi
/// (kırmızı yanlış demek, alev günlük serinin simgesi).
class KartyPauseOverlay extends StatelessWidget {
  const KartyPauseOverlay({
    super.key,
    required this.scale,
    required this.correct,
    required this.answered,
    required this.streak,
    required this.onResume,
    required this.onExit,
    this.tagline,
    this.points,
  });

  final double scale;

  /// Oyunun yeri ("Ünite 1 · Deste 2", "Rövanş"); bilinmiyorsa satır yok.
  final String? tagline;

  /// Bu oyunda kazanılan puan. Rövanş puan vermez: null, hücre çizilmez.
  final int? points;
  final int correct;
  final int answered;

  /// Art arda doğru: boost şimşeklerini dolduran seri, simgesi şimşek.
  final int streak;
  final VoidCallback onResume;
  final VoidCallback onExit;

  static const _face = Color(0xFF041227);
  static const _panel = Color(0xFF0B2143);
  static const _tile = Color(0xFF0C2244);
  static const _accent = Color(0xFF1CB1F5);
  static const _accentDepth = Color(0xFF1B84B5);
  static const _muted = Color(0xFF8FA0B5);

  static const _width = 662.0;
  static const _padding = 34.0;
  static const _contentWidth = _width - _padding * 2;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final l10n = context.l10n;
    final radius = BorderRadius.circular(AppShapeStyle.cardRadius(34 * s));
    final line = tagline;

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: l10n.pauseSpoken,
      child: Stack(children: [
        Positioned.fill(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: const ModalBarrier(
                dismissible: false, color: Color(0xD9041227)),
          ),
        ),
        Center(
          child: Container(
            width: _width * s,
            decoration: BoxDecoration(color: _panel, borderRadius: radius),
            padding: EdgeInsets.only(bottom: AppShapeStyle.cardDepth(8 * s)),
            child: Container(
              decoration: BoxDecoration(
                color: _face,
                borderRadius: radius,
                border: Border.all(
                    color: _panel, width: AppShapeStyle.outline(2 * s)),
              ),
              padding: EdgeInsets.fromLTRB(
                  _padding * s, 48 * s, _padding * s, 34 * s),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  l10n.pauseTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: AppTypography.displayFamily,
                    fontSize: 50 * s,
                    fontWeight: AppTypography.heading,
                    height: 1.05,
                  ),
                ),
                if (line != null) ...[
                  SizedBox(height: 8 * s),
                  Text(
                    line,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _accent,
                      fontFamily: AppTypography.family,
                      fontSize: 27 * s,
                      fontWeight: AppTypography.label,
                      height: 1.2,
                    ),
                  ),
                ],
                SizedBox(height: 38 * s),
                _stats(context),
                SizedBox(height: 42 * s),
                DepthPressableButton(
                  text: l10n.actionContinue,
                  width: _contentWidth * s,
                  height: 110 * s,
                  radius: 30 * s,
                  shadowOffset: 10 * s,
                  backgroundColor: _accent,
                  shadowColor: _accentDepth,
                  fontSize: 32 * s,
                  onPressed: onResume,
                ),
                SizedBox(height: 22 * s),
                SecondaryActionButton(
                  text: l10n.gameExit,
                  scale: s,
                  width: _contentWidth * s,
                  onPressed: onExit,
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  /// İç panelde (`0C2244`) oturum özetinin hücreleri: simge, sayı, etiket.
  Widget _stats(BuildContext context) {
    final s = scale;
    final l10n = context.l10n;
    final earned = points;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 22 * s, horizontal: 10 * s),
      decoration: BoxDecoration(
        color: _tile,
        borderRadius: BorderRadius.circular(AppShapeStyle.cardRadius(24 * s)),
      ),
      child: Row(children: [
        if (earned != null)
          _cell(PointsStarIcon(size: 48 * s), '+$earned', l10n.statPoints),
        _cell(
          QuestCheckMark(size: 46 * s),
          // Henüz cevap yokken "0/0" değil.
          answered == 0 ? '0' : '$correct/$answered',
          l10n.statCorrect,
        ),
        _cell(QuestIcon(questKey: 'correct_five', size: 48 * s), '$streak',
            l10n.statInARow),
      ]),
    );
  }

  Widget _cell(Widget icon, String value, String label) {
    final s = scale;
    return Expanded(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 48 * s, child: Center(child: icon)),
        SizedBox(height: 12 * s),
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            color: Colors.white,
            fontFamily: AppTypography.family,
            fontSize: 34 * s,
            fontWeight: AppTypography.number,
            height: 1,
          ),
        ),
        SizedBox(height: 8 * s),
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: _muted,
            fontFamily: AppTypography.family,
            fontSize: 18 * s,
            fontWeight: AppTypography.caption,
            letterSpacing: 0.5 * s,
            height: 1,
          ),
        ),
      ]),
    );
  }
}
