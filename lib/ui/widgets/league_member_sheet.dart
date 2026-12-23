import 'package:flutter/material.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/models/responses/LeagueProgressResponse.dart';
import 'package:stelinda/services/cached_signed_image.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/Buttons/secondary_action_button.dart';
import 'package:stelinda/ui/widgets/quest_icons.dart';

/// Sıralamada başka birine dokununca seçilen eylem. App Store kuralı 1.2:
/// kullanıcıların birbirine gösterdiği içerik (ad, fotoğraf) bildirilebilmeli,
/// kişi engellenebilmeli.
sealed class LeagueMemberAction {
  const LeagueMemberAction();
}

/// Sebep sunucunun beklediği anahtar: name, photo ya da other.
class LeagueMemberReport extends LeagueMemberAction {
  const LeagueMemberReport(this.reason);

  final String reason;
}

class LeagueMemberBlock extends LeagueMemberAction {
  const LeagueMemberBlock();
}

/// Ayarlar penceresinin kalıbıyla alttan açılır. Önce kişi (avatar, ad,
/// sıra ve seri) ile Bildir / Engelle, sonra sebep ya da engel onayı;
/// kapatılırsa null döner.
Future<LeagueMemberAction?> showLeagueMemberSheet(
  BuildContext context, {
  required LeagueLeaderboardEntry entry,
}) {
  final url = entry.profilePhotoUrl;
  return showModalBottomSheet<LeagueMemberAction>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    isScrollControlled: true,
    builder: (sheetContext) => LeagueMemberSheetPanel(
      name: entry.displayName,
      // İmzalı S3 adresi; lig satırıyla aynı önbellek (§4.4).
      avatar: url == null || url.isEmpty ? null : CachedSignedImage(url),
      rank: entry.rank,
      points: entry.points,
      streakDays: entry.streakDays,
      onDone: (action) => Navigator.of(sheetContext).pop(action),
    ),
  );
}

enum _Step { choose, report, block }

/// Yerleşim (23 Ara 2026, kullanıcı onayı, taslak A): önce yalnız ad
/// görünüyordu, kimin bildirildiği belli değildi. Şimdi ortada avatar
/// penceresinin karosu, ad, sıra ve süren seri; Bildir ile Engelle yan
/// yana. Sonraki adımlarda avatar küçülüp üstte kalır.
/// Taslaklar: `test/league_member_concepts_preview_test.dart`.
class LeagueMemberSheetPanel extends StatefulWidget {
  const LeagueMemberSheetPanel({
    super.key,
    required this.name,
    required this.onDone,
    this.avatar,
    this.rank,
    this.points,
    this.streakDays = 0,
  });

  final String name;
  final ValueChanged<LeagueMemberAction?> onDone;

  /// Yoksa (resmi göndermeyen eski sunucu) baş harfler.
  final ImageProvider? avatar;
  final int? rank;
  final int? points;

  /// Süren seri; 0 ise satırda seri yok (lig satırının kuralı).
  final int streakDays;

  @override
  State<LeagueMemberSheetPanel> createState() => _LeagueMemberSheetPanelState();
}

class _LeagueMemberSheetPanelState extends State<LeagueMemberSheetPanel> {
  static const _bg = Color(0xFF041227);
  static const _lip = Color(0xFF0B2143);
  static const _handle = Color(0xFF163258);
  static const _muted = Color(0xFF8FA0B5);
  static const _danger = Color(0xFFF52A2A);
  static const _dangerDepth = Color(0xFF9A1414);

  var _step = _Step.choose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final size = MediaQuery.sizeOf(context);
    final s = size.width / 750;
    final width = 670 * s;
    final radius = Radius.circular(56 * s);

    Widget option(String text, VoidCallback onTap) => Padding(
          padding: EdgeInsets.only(bottom: 18 * s),
          child: SecondaryActionButton(
            text: text,
            scale: s,
            width: width,
            onPressed: onTap,
          ),
        );

    final half = (670 - 22) / 2 * s;
    final (String title, String? body, List<Widget> options) = switch (_step) {
      _Step.choose => (
          widget.name,
          null,
          [
            Padding(
              padding: EdgeInsets.only(bottom: 18 * s),
              child: Row(children: [
                SecondaryActionButton(
                  text: l10n.leagueMemberReport,
                  scale: s,
                  width: half,
                  onPressed: () => setState(() => _step = _Step.report),
                ),
                SizedBox(width: 22 * s),
                SecondaryActionButton(
                  text: l10n.leagueMemberBlock,
                  scale: s,
                  width: half,
                  onPressed: () => setState(() => _step = _Step.block),
                ),
              ]),
            ),
          ],
        ),
      _Step.report => (
          l10n.leagueReportTitle,
          null,
          [
            option(l10n.leagueReportReasonName,
                () => widget.onDone(const LeagueMemberReport('name'))),
            // "Uygunsuz fotoğraf" 23 Ara 2026'da kalktı: profil resmi yalnız
            // hazır avatarlardan seçiliyor, uygunsuz resim yüklenemez.
            option(l10n.leagueReportReasonOther,
                () => widget.onDone(const LeagueMemberReport('other'))),
          ],
        ),
      _Step.block => (
          l10n.leagueBlockTitle(widget.name),
          l10n.leagueBlockBody,
          [
            Padding(
              padding: EdgeInsets.only(bottom: 18 * s),
              child: DepthPressableButton(
                text: l10n.leagueMemberBlock,
                width: width,
                height: 96 * s,
                radius: 26 * s,
                shadowOffset: 10 * s,
                backgroundColor: _danger,
                shadowColor: _dangerDepth,
                fontSize: 28 * s,
                onPressed: () => widget.onDone(const LeagueMemberBlock()),
              ),
            ),
          ],
        ),
    };

    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * 0.92),
        child: Container(
          decoration: BoxDecoration(
            color: _lip,
            borderRadius: BorderRadius.vertical(top: radius),
          ),
          padding: EdgeInsets.only(top: 10 * s),
          child: Container(
            decoration: BoxDecoration(
              color: _bg,
              borderRadius: BorderRadius.vertical(top: radius),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(40 * s, 22 * s, 40 * s, 40 * s),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96 * s,
                    height: 10 * s,
                    decoration: BoxDecoration(
                      color: _handle,
                      borderRadius: BorderRadius.circular(5 * s),
                    ),
                  ),
                  SizedBox(height: 34 * s),
                  ..._identity(s),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: AppTypography.displayFamily,
                      fontSize: 46 * s,
                      fontWeight: AppTypography.heading,
                      height: 1.1,
                    ),
                  ),
                  if (_step == _Step.choose) ..._standing(s),
                  if (body != null) ...[
                    SizedBox(height: 16 * s),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _muted,
                        fontFamily: AppTypography.family,
                        fontSize: 25 * s,
                        fontWeight: AppTypography.body,
                        height: 1.3,
                      ),
                    ),
                  ],
                  SizedBox(height: _step == _Step.choose ? 44 * s : 36 * s),
                  ...options,
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onDone(null),
                      child: SizedBox(
                        width: width,
                        height: 80 * s,
                        child: Center(
                          child: Text(
                            l10n.leagueMemberCancel,
                            style: TextStyle(
                              color: _muted,
                              fontFamily: AppTypography.family,
                              fontSize: 28 * s,
                              fontWeight: AppTypography.action,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Kişinin karosu: ilk adımda büyük, sonraki adımlarda küçük. Bildirim
  /// adımında başlık kişiyi söylemediği için ad karonun altında; engel
  /// onayının başlığında ad zaten var.
  List<Widget> _identity(double s) {
    final first = _step == _Step.choose;
    return [
      _AvatarTile(
        size: (first ? 236 : 132) * s,
        image: widget.avatar,
        name: widget.name,
      ),
      SizedBox(height: (first ? 26 : 18) * s),
      if (_step == _Step.report) ...[
        Text(
          widget.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _muted,
            fontFamily: AppTypography.family,
            fontSize: 28 * s,
            fontWeight: AppTypography.label,
          ),
        ),
        SizedBox(height: 10 * s),
      ],
    ];
  }

  /// Adın altında sıra ve lig puanı, seri sürüyorsa yanında alev.
  List<Widget> _standing(double s) {
    final rank = widget.rank;
    final points = widget.points;
    final style = TextStyle(
      color: _muted,
      fontFamily: AppTypography.family,
      fontSize: 26 * s,
      fontWeight: AppTypography.caption,
      height: 1.15,
    );
    final parts = <Widget>[
      if (rank != null && points != null)
        Row(mainAxisSize: MainAxisSize.min, children: [
          TrophyIcon(size: 30 * s),
          SizedBox(width: 8 * s),
          Text(context.l10n.leagueMemberStanding(rank, points), style: style),
        ]),
      if (widget.streakDays > 0)
        Row(mainAxisSize: MainAxisSize.min, children: [
          QuestIcon(questKey: 'streak_three', size: 32 * s),
          SizedBox(width: 6 * s),
          Text(context.l10n.leagueStreakDays(widget.streakDays), style: style),
        ]),
    ];
    if (parts.isEmpty) return const [];
    return [
      SizedBox(height: 14 * s),
      // Dar ekranda ya da uzun dilde iki parça alt alta geçer.
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 26 * s,
        runSpacing: 8 * s,
        children: parts,
      ),
    ];
  }
}

/// Kişinin profil resmi: profil kartındaki gibi düz, köşeleri yuvarlak
/// kare; dudağı yok, çünkü basılmaz (23 Ara 2026, kullanıcı: "tıklanabiliyormuş
/// gibi borderlı yapmayalım"). Avatarın zemini saydam, kare profil kartındaki
/// karonun laciverti.
class _AvatarTile extends StatelessWidget {
  const _AvatarTile({
    required this.size,
    required this.image,
    required this.name,
  });

  final double size;
  final ImageProvider? image;
  final String name;

  static const _fill = Color(0xFF0C2244);
  static const _initialsFill = Color(0xFFE3EAF1);

  String get _initials {
    final parts =
        name.split(' ').where((part) => part.isNotEmpty).take(2).toList();
    if (parts.isEmpty) return '?';
    return parts.map((part) => part[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final initials = ColoredBox(
      color: _initialsFill,
      child: Center(
        child: Text(
          _initials,
          style: TextStyle(
            color: const Color(0xFF35424E),
            fontFamily: AppTypography.family,
            fontSize: size * 0.3,
            fontWeight: AppTypography.label,
          ),
        ),
      ),
    );
    final picture = image;
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        // Profil kartındaki oran (köşe 28, kenar 157).
        borderRadius: BorderRadius.circular(size * 28 / 157),
        child: picture == null
            ? initials
            : ColoredBox(
                color: _fill,
                child: Image(
                  image: picture,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => initials,
                ),
              ),
      ),
    );
  }
}
