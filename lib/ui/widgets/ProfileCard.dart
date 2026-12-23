import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/app_shape_style.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/ui/widgets/Buttons/app_icon_control_button.dart';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:stelinda/Utils/AppNotifier.dart';
import 'package:stelinda/services/AuthenticationService.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/account_deletion.dart';
import 'package:stelinda/services/app_review.dart';
import 'package:stelinda/services/premium_store.dart';
import 'package:stelinda/services/subscription_management.dart';
import 'package:stelinda/ui/widgets/Buttons/auth_social_button.dart';
import 'package:stelinda/ui/screens/legal_document_screen.dart';
import 'package:stelinda/ui/screens/premium_screen.dart';
import 'package:stelinda/ui/widgets/ProfilePhoto.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:stelinda/ui/widgets/display_name_sheet.dart';
import 'package:stelinda/ui/widgets/settings_sheet.dart';
import 'package:provider/provider.dart';

import '../../providers/ScoreWithLivesProvider.dart';
import '../../providers/UserProvider.dart';

class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.color});

  final Color color;

  static const _backgroundColor = Color(0xFF041227);
  static const _borderColor = Color(0xFF0B2143);

  @override
  Widget build(BuildContext context) {
    final user = Provider.of<UserProvider>(context).user;
    final scale = MediaQuery.sizeOf(context).width / 750;

    // Kart 440'tan **366** birime indi.
    //
    // Kısalma ayar düğmesini küçültmekten değil, fotoğrafı yukarı
    // çekmekten geliyor: düğme sağ üst **köşede** duruyor ve fotoğrafın
    // yanında kaldığı için artık onun üstünde ayrı bir satır işgal
    // etmiyor. Fotoğraf 120 → 46'ya çıktı, altındaki her şey onunla
    // birlikte yukarı geldi.
    //
    // Düğme bir ara fotoğrafın dikey merkezine hizalanmıştı; kartın
    // ortasında asılı duruyordu ve fotoğrafı sağa kaymış gösteriyordu.
    // Köşe doğru yer.
    return SizedBox(
      height: 366 * scale,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: AppShapeStyle.cardDepth(9 * scale),
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0B2143),
                borderRadius:
                    BorderRadius.circular(AppShapeStyle.cardRadius(38 * scale)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: AppShapeStyle.cardDepth(9 * scale),
            child: Container(
              decoration: BoxDecoration(
                color: ProfileCard._backgroundColor,
                borderRadius:
                    BorderRadius.circular(AppShapeStyle.cardRadius(38 * scale)),
              ),
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 30 * scale,
                    right: 38 * scale,
                    // Uygulamanın öbür ikon düğmeleri gibi basınca çöker.
                    child: AppIconControlButton(
                      scale: scale,
                      label: context.l10n.settingsTitle,
                      onPressed: () => _openSettings(context),
                      child: Icon(
                        Icons.settings,
                        color: Colors.white,
                        size: 47 * scale,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 46 * scale,
                    // Fotoğraf buradan değiştirilir (23 Kas 2026, kullanıcı).
                    child: ProfilePhotoWidget(
                      width: 157 * scale,
                      height: 162 * scale,
                      borderRadius: 28 * scale,
                    ),
                  ),
                  Positioned(
                    top: 237 * scale,
                    left: 20 * scale,
                    right: 20 * scale,
                    child: Column(
                      children: [
                        Text(
                          '@${user?.userNickname ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontFamily: AppTypography.family,
                            fontSize: 25 * scale,
                            fontWeight: AppTypography.caption,
                            height: 1.1,
                          ),
                        ),
                        SizedBox(height: 12 * scale),
                        // Ad buradan değişir (4 Ara 2026, kullanıcı onayı):
                        // yanında fotoğraftaki kamera düğmesinin kardeşi
                        // kalem. Düğmenin eni kadar sol pay, ad ortada kalsın.
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(width: _editChipSpan(scale)),
                            Flexible(
                              child: Text(
                                user?.displayName ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: AppTypography.displayFamily,
                                  fontSize: 38 * scale,
                                  fontWeight: AppTypography.heading,
                                  height: 1,
                                ),
                              ),
                            ),
                            SizedBox(width: 14 * scale),
                            _EditNameChip(
                              scale: scale,
                              onPressed: () => showDisplayNameSheet(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _NoTopBorderPainter(
                          color: ProfileCard._borderColor,
                          strokeWidth: AppShapeStyle.outline(2 * scale),
                          radius: AppShapeStyle.cardRadius(38 * scale),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static double _editChipSpan(double scale) =>
      _EditNameChip.size(scale) + 14 * scale;

  /// Çark ayarlar penceresini açar; pencere kapanınca seçilen eylem burada
  /// yürür (çıkış ve silme sayfayı değiştiriyor).
  Future<void> _openSettings(BuildContext context) async {
    final action = await showSettingsSheet(context);
    if (action == null || !context.mounted) return;
    switch (action) {
      case SettingsAction.rateApp:
        if (!await AppReview.openStorePage()) {
          if (!context.mounted) return;
          AppNotifier.error(context.l10n.settingsRateOpenFailed);
        }
      case SettingsAction.terms:
        await LegalDocumentScreen.open(context, LegalDocument.terms);
      case SettingsAction.privacy:
        await LegalDocumentScreen.open(context, LegalDocument.privacy);
      case SettingsAction.manageSubscription:
        if (!await SubscriptionManagement.open()) {
          if (!context.mounted) return;
          AppNotifier.error(context.l10n.subscriptionOpenFailed);
        }
      case SettingsAction.goPremium:
        await PremiumScreen.open(context);
      case SettingsAction.signOut:
        await AuthService(Dio()).signOut(context);
      case SettingsAction.deleteAccount:
        final users = context.read<UserService>();
        final premium = context
                .read<ScoreWithLivesProvider>()
                .scoreWithLives
                ?.isPremium ==
            true;
        final deleted = await confirmAccountDeletion(
          context,
          subscriptionActive: PremiumStore.supported && premium,
          // Apple ile bağlı hesapta arada Apple penceresi açılır; Android'de
          // Apple penceresi yok, sunucu izni geri almadan siler.
          delete: () => deleteAccountWithAppleConsent(
            delete: users.deleteAccount,
            appleAuthorizationCode:
                AuthService(Dio()).requestAppleAuthorizationCode,
            appleAvailable: appleSignInShown,
          ),
        );
        if (deleted && context.mounted) {
          await AuthService(Dio()).endDeletedAccount(context);
        }
    }
  }
}

/// Adı değiştiren kalem: fotoğraftaki kamera düğmesinin malzemesi (accent
/// mavi, beyaz simge). Mavi düğme bu kartta "değiştirilebilir" demek.
class _EditNameChip extends StatelessWidget {
  const _EditNameChip({required this.scale, required this.onPressed});

  final double scale;
  final VoidCallback onPressed;

  static double size(double scale) => 48 * scale;

  @override
  Widget build(BuildContext context) {
    final badge = size(scale);
    final depth = badge * 0.14;
    return Semantics(
      label: context.l10n.profileNameEdit,
      button: true,
      child: DepthPressableButton(
        key: const ValueKey('profile-name-edit'),
        width: badge,
        height: badge - depth,
        radius: badge * 0.3,
        shadowOffset: depth,
        backgroundColor: const Color(0xFF1CB1F5),
        shadowColor: const Color(0xFF1B84B5),
        fontSize: badge * 0.4,
        onPressed: onPressed,
        child: Icon(Icons.edit_rounded, size: badge * 0.5, color: Colors.white),
      ),
    );
  }
}

class _NoTopBorderPainter extends CustomPainter {
  const _NoTopBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final usableRadius = radius.clamp(0, size.shortestSide / 2).toDouble();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(inset, usableRadius)
      ..lineTo(inset, size.height - usableRadius)
      ..quadraticBezierTo(
        inset,
        size.height - inset,
        usableRadius,
        size.height - inset,
      )
      ..lineTo(size.width - usableRadius, size.height - inset)
      ..quadraticBezierTo(
        size.width - inset,
        size.height - inset,
        size.width - inset,
        size.height - usableRadius,
      )
      ..lineTo(size.width - inset, usableRadius);

    canvas.drawPath(path, paint);

    final leftCorner = Path()
      ..moveTo(usableRadius, inset)
      ..quadraticBezierTo(inset, inset, inset, usableRadius);
    final rightCorner = Path()
      ..moveTo(size.width - usableRadius, inset)
      ..quadraticBezierTo(
        size.width - inset,
        inset,
        size.width - inset,
        usableRadius,
      );

    final cornerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(
      leftCorner,
      cornerPaint
        ..shader = ui.Gradient.linear(
          Offset(usableRadius, inset),
          Offset(inset, usableRadius),
          [color.withValues(alpha: 0), color],
        ),
    );
    canvas.drawPath(
      rightCorner,
      cornerPaint
        ..shader = ui.Gradient.linear(
          Offset(size.width - usableRadius, inset),
          Offset(size.width - inset, usableRadius),
          [color.withValues(alpha: 0), color],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _NoTopBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}
