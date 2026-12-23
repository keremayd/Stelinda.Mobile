import 'package:flutter/material.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/app_button_style.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/loading_skeleton.dart';
import 'package:stelinda/ui/widgets/premium_ticket_mark.dart';

/// Seçilebilen bir avatar: sunucudaki nesne anahtarı ve resmi.
class AvatarChoice {
  const AvatarChoice({
    required this.key,
    required this.image,
    this.premium = false,
  });

  final String key;
  final ImageProvider image;

  /// Premium üyelere özel; pencerede ayrı satırda.
  final bool premium;
}

/// Profil resmi penceresi (22 Ara 2026, "kozmos hayvanları"): 12 ücretsiz
/// avatar 4 × 3 ızgarada, altında "PREMIUM'A ÖZEL" satırı, en altta KAYDET.
/// Avatara dokununca seçilir, KAYDET'le kaydedilir ve pencere kapanır
/// (kullanıcı: "Kaydet butonu da ekle"). Premium olmayan kullanıcı premium
/// avatara dokununca premium ekranı açılır. Profil resmi yalnız avatar:
/// fotoğraf yükleme 23 Ara 2026'da kalktı (kullanıcı; premium avatarın
/// ekran görüntüsü fotoğraf diye yüklenebiliyordu). Ayarlar penceresinin
/// kalıbıyla alttan açılır; kısa ekranda kayar.
class AvatarSheet extends StatefulWidget {
  const AvatarSheet({
    super.key,
    required this.choices,
    required this.currentKey,
    required this.choose,
    this.isPremiumUser = false,
    this.openPremium,
    this.initialKey,
    this.revealPremium = false,
  });

  /// Seçilebilen avatarlar; `null` iken liste iniyor (boş karolar).
  final List<AvatarChoice>? choices;

  /// Şu anki profil resminin anahtarı.
  final String? currentKey;

  /// Avatarı kaydeder; hata olursa atar.
  final Future<void> Function(String key) choose;

  /// Premium sürüyor mu; değilse premium avatarlar seçilemez.
  final bool isPremiumUser;

  /// Premium olmayan kullanıcı premium avatara dokununca; dokunduğu avatar.
  final ValueChanged<String>? openPremium;

  /// Liste inince seçili gelecek avatar (premium alınınca dokunulan avatar,
  /// 23 Ara 2026). Seçilemiyorsa (premium değil, listede yok) şu anki resim.
  final String? initialKey;

  /// Liste inince premium satırı görünür kaydırılır (premium alınınca).
  final bool revealPremium;

  @override
  State<AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<AvatarSheet> {
  static const _bg = Color(0xFF041227);
  static const _lip = Color(0xFF0B2143);
  static const _handle = Color(0xFF163258);
  static const _muted = Color(0xFF8FA0B5);
  // Karo patikadaki durak karosunun malzemesi (23 Ara 2026, kullanıcı):
  // önceki dudak `07182F` pencere zeminine (`041227`) karışıp kayboluyordu.
  static const _tileFace = Color(0xFF163258);
  static const _tileBase = Color(0xFF0B2143);
  // Seçili karonun dudağı accent koyusu: mavi konturla birlikte mavi düğme.
  static const _selectedBase = Color(0xFF1B84B5);
  static const _accent = Color(0xFF1CB1F5);
  static const _warning = Color(0xFFFF4D5E);
  static const _green = Color(0xFF93D334);
  static const _greenDeep = Color(0xFF628C22);

  static const _columns = 4;

  bool _saving = false;
  String? _selected;
  bool _failed = false;
  bool _initialApplied = false;
  bool _premiumRevealed = false;
  final _premiumRowKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _selected = widget.currentKey;
    _applyInitial();
  }

  /// [AvatarSheet.initialKey]: liste indiğinde bir kez.
  void _applyInitial() {
    final choices = widget.choices;
    if (choices == null) return;
    if (!_initialApplied) {
      _initialApplied = true;
      final key = widget.initialKey;
      final choice = choices.where((c) => c.key == key).firstOrNull;
      if (choice != null && (!choice.premium || widget.isPremiumUser)) {
        _selected = choice.key;
      }
    }
    if (widget.revealPremium && !_premiumRevealed) {
      _premiumRevealed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _premiumRowKey.currentContext;
        if (!mounted || row == null) return;
        Scrollable.ensureVisible(
          row,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      });
    }
  }

  @override
  void didUpdateWidget(covariant AvatarSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Liste inince şu anki resim belli olur; kullanıcı henüz seçmediyse onu
    // işaretle.
    if (oldWidget.currentKey != widget.currentKey &&
        _selected == oldWidget.currentKey) {
      _selected = widget.currentKey;
    }
    _applyInitial();
  }

  void _tap(AvatarChoice choice) {
    if (_saving) return;
    if (choice.premium && !widget.isPremiumUser) {
      widget.openPremium?.call(choice.key);
      return;
    }
    setState(() {
      _selected = choice.key;
      _failed = false;
    });
  }

  /// Şu anki profil resminden başka bir avatar seçildi mi. Seçilmediyse
  /// KAYDET kapalı (23 Ara 2026, kullanıcı); pencere sürükleyerek ya da
  /// dışına dokunarak kapanır. Önceden basılabiliyor, istek atmadan
  /// pencereyi kapatıyordu.
  bool get _changed => _selected != null && _selected != widget.currentKey;

  Future<void> _save() async {
    if (_saving || !_changed) return;
    final key = _selected!;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.choose(key);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final s = size.width / 750;
    final radius = Radius.circular(56 * s);
    final width = 670 * s;
    final gap = 22 * s;
    final tile = (width - gap * (_columns - 1)) / _columns;
    // Karonun yüzü resim kadar kare, koyu dudak yüzün altına eklenir
    // (23 Ara 2026, kullanıcı: "alt border'ı da dahil ederek resmi içine
    // yerleştiriyorsun, montlar gözükmüyor"). Önceden yükseklik `tile`
    // verilip dudak içinden ayrılıyordu: ortak düğme stili dudağı 4 pt
    // yerine 11 pt yapıyor, resim kalan yüze sığdırılıyor ve alt %14'ü
    // kesiliyordu. Dudak ve köşe aynı kaldı; yalnız yüz uzadı. Resmin köşesi
    // yüzünkiyle aynı (önceden daha küçüktü, premium resmin zemini yüzün
    // köşesinden taşıyordu).
    final depth = AppButtonStyle.resolve(
      width: tile,
      totalHeight: tile,
      legacyRadius: tile * 28 / 157,
      legacyDepth: 8 * s,
    ).depth;
    final face = AppButtonStyle.resolve(
      width: tile,
      totalHeight: tile + depth,
      legacyRadius: tile * 28 / 157,
      legacyDepth: depth,
      roundedDepthOverride: depth,
    );
    final tileRadius = face.radius;
    final l10n = context.l10n;
    final choices = widget.choices;
    final free = choices?.where((c) => !c.premium).toList();
    final premium = choices?.where((c) => c.premium).toList() ?? const [];

    Widget tileFor(AvatarChoice? choice) {
      if (choice == null) {
        return SkeletonBlock(width: tile, height: tile + depth, radius: tileRadius);
      }
      final selected = choice.key == _selected;
      return Semantics(
        button: true,
        selected: selected,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            DepthPressableButton(
              key: ValueKey('avatar-${choice.key}'),
              width: tile,
              height: tile,
              radius: tileRadius,
              shadowOffset: depth,
              roundedDepthOverride: depth,
              backgroundColor: _tileFace,
              shadowColor: selected ? _selectedBase : _tileBase,
              fontSize: 20 * s,
              enabled: !_saving,
              onPressed: () => _tap(choice),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tileRadius),
                child: Image(
                  image: choice.image,
                  width: tile,
                  height: face.faceHeight,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (selected)
              // Seçili karo accent konturla çevrilir; çizgi yüzle birlikte
              // çökmesin diye dışta, durağan.
              Positioned(
                left: -5 * s,
                top: -5 * s,
                child: IgnorePointer(
                  child: Container(
                    width: tile + 10 * s,
                    height: face.faceHeight + 10 * s,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(tileRadius + 5 * s),
                      border: Border.all(color: _accent, width: 4.5 * s),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    List<Widget> grid(List<AvatarChoice?> items) {
      final rows = (items.length / _columns).ceil();
      return [
        for (var row = 0; row < rows; row++) ...[
          if (row > 0) SizedBox(height: gap),
          Row(
            children: [
              for (var col = 0; col < _columns; col++) ...[
                if (col > 0) SizedBox(width: gap),
                if (row * _columns + col < items.length)
                  tileFor(items[row * _columns + col])
                else
                  SizedBox(width: tile),
              ],
            ],
          ),
        ],
      ];
    }

    final premiumHeading = Padding(
      padding: EdgeInsets.only(top: 38 * s, bottom: 26 * s),
      child: Row(
        children: [
          PremiumTicketMark(width: 44 * s),
          SizedBox(width: 12 * s),
          Text(
            l10n.avatarPremiumHeading,
            style: TextStyle(
              color: _muted,
              fontSize: 21 * s,
              letterSpacing: 1.6 * s,
              fontWeight: AppTypography.label,
              fontFamily: AppTypography.family,
            ),
          ),
        ],
      ),
    );

    final buttonText = TextStyle(
      color: Colors.white,
      fontSize: 28 * s,
      fontWeight: AppTypography.action,
      fontFamily: AppTypography.family,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: size.height - MediaQuery.paddingOf(context).top - 24,
      ),
      child: Material(
        type: MaterialType.transparency,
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
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(40 * s, 22 * s, 40 * s, 36 * s),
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
                    Text(
                      l10n.avatarSheetTitle,
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: AppTypography.displayFamily,
                        fontSize: 46 * s,
                        fontWeight: AppTypography.heading,
                        height: 1,
                      ),
                    ),
                    SizedBox(height: 24 * s),
                    Flexible(
                      child: SingleChildScrollView(
                        // Seçili karonun konturu karonun dışına taşıyor;
                        // kırpılmasın diye pay.
                        padding: EdgeInsets.only(top: 16 * s, bottom: 4 * s),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ...grid(free ?? List.filled(12, null)),
                            if (premium.isNotEmpty)
                              Column(
                                key: _premiumRowKey,
                                mainAxisSize: MainAxisSize.min,
                                children: [premiumHeading, ...grid(premium)],
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 16 * s),
                    SizedBox(
                      height: 34 * s,
                      child: _failed
                          ? Text(
                              l10n.avatarSaveFailed,
                              style: TextStyle(
                                color: _warning,
                                fontSize: 24 * s,
                                fontWeight: AppTypography.caption,
                                fontFamily: AppTypography.family,
                              ),
                            )
                          : null,
                    ),
                    SizedBox(height: 14 * s),
                    DepthPressableButton(
                      key: const ValueKey('avatar-save'),
                      width: width,
                      height: 96 * s,
                      radius: 26 * s,
                      shadowOffset: 10 * s,
                      backgroundColor: _green,
                      shadowColor: _greenDeep,
                      fontSize: 28 * s,
                      enabled: !_saving && choices != null && _changed,
                      onPressed: _save,
                      child: _saving
                          ? SizedBox(
                              width: 30 * s,
                              height: 30 * s,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(l10n.profileNameSave, style: buttonText),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
