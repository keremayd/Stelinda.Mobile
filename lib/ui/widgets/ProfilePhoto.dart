import 'dart:async';
import 'package:flutter/material.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/Utils/AppNotifier.dart';
import 'package:stelinda/models/responses/avatar_list_response.dart';
import 'package:stelinda/services/FileService.dart';
import 'package:stelinda/services/cached_signed_image.dart';
import 'package:stelinda/services/premium_avatar_guide.dart';
import 'package:stelinda/services/web_media.dart';
import 'package:stelinda/ui/screens/premium_screen.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/avatar_sheet.dart';
import 'package:stelinda/ui/widgets/hop_motion.dart';
import 'package:provider/provider.dart';

import '../../models/User.dart';
import '../../providers/UserProvider.dart';
import '../../services/UserService.dart';

/// Kullanıcının profil resmi (avatar); adres henüz yoksa baş harfleri.
/// Düzenlenebilirse (profil kartı) köşesinde düğme var; o da resmin kendisi
/// de profil resmi penceresini açar (22 Ara 2026). Fotoğraf yükleme 23 Ara
/// 2026'da kalktı: profil resmi yalnız avatar. Premium alınınca rehberli
/// geçişin son aşaması burada: kalem zıplar, kendiliğinden basılır ve
/// pencere premium satırı görünür açılır (`PremiumAvatarGuide`).
class ProfilePhotoWidget extends StatefulWidget {
  final double? width;
  final double? height;
  final double? borderRadius;
  final bool? editable;

  const ProfilePhotoWidget({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
    this.editable,
  });

  @override
  _ProfilePhotoWidgetState createState() => _ProfilePhotoWidgetState();
}

class _ProfilePhotoWidgetState extends State<ProfilePhotoWidget>
    with SingleTickerProviderStateMixin {
  late UserService _userService;
  late LocalFileService _localFileService;

  /// Rehberli geçişte kalemin bir zıplaması (0 → 1).
  late final AnimationController _hop =
      AnimationController(vsync: this, duration: PremiumAvatarGuide.hop);

  /// Rehberli geçişte kaleme kullanıcının yerine basmak için.
  final _pencilPress = PressDemoSignal();

  bool _guiding = false;

  bool get _editable => widget.editable ?? true;

  @override
  void initState() {
    super.initState();

    _userService = Provider.of<UserService>(context, listen: false);
    _localFileService = Provider.of<LocalFileService>(context, listen: false);
    if (_editable) {
      PremiumAvatarGuide.sheetRequest.addListener(_onGuide);
      // Sekme rehberle açıldıysa istek resim kurulmadan önce gelmiştir.
      WidgetsBinding.instance.addPostFrameCallback((_) => _onGuide());
    }
  }

  @override
  void dispose() {
    PremiumAvatarGuide.sheetRequest.removeListener(_onGuide);
    _hop.dispose();
    _pencilPress.dispose();
    super.dispose();
  }

  /// Premium alındı: kullanıcı profil ekranını gördükten sonra kalem bir
  /// kez zıplar, basılmış gibi çöker ve pencere açılır (23 Ara 2026,
  /// kullanıcı: "pat diye değil, profile girip resme tıklamış gibi").
  Future<void> _onGuide() async {
    if (!mounted || _guiding || PremiumAvatarGuide.sheetRequest.value == null) {
      return;
    }
    final request = PremiumAvatarGuide.takeSheetRequest()!;
    _guiding = true;
    try {
      final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (!calm) {
        await Future<void>.delayed(PremiumAvatarGuide.look);
        if (!mounted) return;
        await Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
        if (!mounted) return;
        await _hop.forward(from: 0);
        if (!mounted) return;
        _pencilPress.press();
        await Future<void>.delayed(PremiumAvatarGuide.pencilPress);
        if (!mounted) return;
      }
      await _openAvatarSheet(
        initialKey: request.avatarKey,
        revealPremium: true,
      );
    } finally {
      _guiding = false;
    }
  }

  /// Profil resmi penceresi: liste arkada iner, pencere hemen açılır.
  /// [initialKey] seçili gelir (premium alınınca dokunulan avatar),
  /// [revealPremium] premium satırını görünür kaydırır.
  Future<void> _openAvatarSheet({
    String? initialKey,
    bool revealPremium = false,
  }) async {
    final l10n = context.l10n;
    final userId = context.read<UserProvider>().user?.userId;
    if (userId == null) return;
    PremiumAvatarGuide.cancelDeferred();

    final list = ValueNotifier<AvatarListResponse?>(null);
    String? wantsPremium;
    var saved = false;
    var closed = false;
    BuildContext? sheetContext;

    unawaited(_userService.avatars().then<void>((value) {
      if (!closed) list.value = value;
    }, onError: (Object _) {
      if (closed) return;
      AppNotifier.showMessage(l10n.avatarLoadFailed);
      final open = sheetContext;
      if (open != null && open.mounted) Navigator.of(open).pop();
    }));

    await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      isScrollControlled: true,
      builder: (context) {
        sheetContext = context;
        return ValueListenableBuilder<AvatarListResponse?>(
          valueListenable: list,
          builder: (context, data, _) => AvatarSheet(
            choices: data?.items
                .map((item) => AvatarChoice(
                      key: item.key,
                      image: CachedSignedImage(item.url),
                      premium: item.premium,
                    ))
                .toList(),
            currentKey: data?.currentKey,
            initialKey: initialKey,
            revealPremium: revealPremium,
            isPremiumUser: data?.isPremiumUser ?? false,
            choose: (key) async {
              final result = await _userService.setAvatar(key);
              if (!mounted) return;
              await _localFileService.updateCachedProfilePhoto(
                result.signedUrl,
                userId,
                this.context,
                key: result.profilePhoto ?? key,
              );
              saved = true;
            },
            openPremium: (key) {
              wantsPremium = key;
              Navigator.of(context).pop();
            },
          ),
        );
      },
    );
    closed = true;
    sheetContext = null;
    list.dispose();

    if (!mounted) return;
    if (saved) {
      AppNotifier.showMessage(l10n.avatarUpdated);
    } else if (wantsPremium != null) {
      await PremiumScreen.open(
        context,
        entry: PremiumEntry.avatars,
        avatarKey: wantsPremium,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final photoWidth = widget.width ?? 70;
    final photoHeight = widget.height ?? 70;
    // Köşedeki düğme uygulamanın basılabilir düğmesi: alt katmana çöker.
    final badge = (photoWidth * 0.36).clamp(30.0, 44.0).toDouble();
    final depth = badge * 0.14;

    final photo = Consumer<UserProvider>(
      builder: (context, userProvider, _) {
        final photoPath = userProvider.user?.profilePhotoUrl;

        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius ?? 20),
          // Adres yoksa (oturum kopyası eski) ligdeki satırlar gibi baş
          // harfler; sunucu her hesaba bir avatar veriyor.
          child: photoPath == null || photoPath.isEmpty
              ? _Initials(
                  user: userProvider.user,
                  width: photoWidth,
                  height: photoHeight,
                )
              // Avatarın zemini saydam: profil kartındaki karonun laciverti.
              : ColoredBox(
                  color: const Color(0xFF0C2244),
                  child: Image(
                    image: localImage(photoPath),
                    width: photoWidth,
                    height: photoHeight,
                    fit: BoxFit.cover,
                    key: ValueKey('$photoPath#${userProvider.photoVersion}'),
                  ),
                ),
        );
      },
    );

    if (!_editable) return photo;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(onTap: _openAvatarSheet, child: photo),
        Positioned(
          right: -badge * 0.22,
          bottom: -badge * 0.22,
          child: Semantics(
            label: context.l10n.profilePhotoChange,
            button: true,
            // Rehberli geçişte bir zıplama: patikadaki şu anki düğümün ve
            // Görevler'deki ödülün hareketi (`HopMotion`).
            child: AnimatedBuilder(
              animation: _hop,
              builder: (context, child) {
                final motion = HopMotion.at(_hop.value * 0.39);
                final scale = MediaQuery.sizeOf(context).width / 750;
                return Transform.translate(
                  offset: Offset(0, -motion.lift * HopMotion.height * 2 * scale),
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: HopMotion.squash(motion.squash),
                    child: child,
                  ),
                );
              },
              child: DepthPressableButton(
                width: badge,
                height: badge - depth,
                radius: badge * 0.3,
                shadowOffset: depth,
                backgroundColor: const Color(0xFF1CB1F5),
                shadowColor: const Color(0xFF1B84B5),
                fontSize: badge * 0.4,
                onPressed: _openAvatarSheet,
                pressDemo: _pencilPress,
                // Kamera değil kalem: fotoğraf yüklenmiyor, avatar seçiliyor.
                child: Icon(
                  Icons.edit_rounded,
                  size: badge * 0.5,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fotoğrafı olmayan kullanıcının baş harfleri: ligdeki satırların
/// (`_RowAvatar`) renkleri ve oranı.
class _Initials extends StatelessWidget {
  const _Initials({
    required this.user,
    required this.width,
    required this.height,
  });

  final User? user;
  final double width;
  final double height;

  String get _letters {
    final full = [user?.firstName, user?.lastName]
        .whereType<String>()
        .where((part) => part.trim().isNotEmpty)
        .join(' ');
    final name = full.isNotEmpty
        ? full
        : (user?.displayName?.trim().isNotEmpty ?? false)
            ? user!.displayName!
            : (user?.userName ?? '');
    final parts =
        name.split(' ').where((part) => part.isNotEmpty).take(2).toList();
    if (parts.isEmpty) return '?';
    return parts.map((part) => part[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: const Color(0xFFE3EAF1),
      alignment: Alignment.center,
      child: Text(
        _letters,
        style: TextStyle(
          color: const Color(0xFF35424E),
          fontSize: width / 3,
          fontWeight: AppTypography.label,
          fontFamily: AppTypography.family,
        ),
      ),
    );
  }
}
