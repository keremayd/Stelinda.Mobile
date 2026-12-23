import 'package:flutter/foundation.dart';
import 'package:stelinda/ui/widgets/app_notice.dart';

import '../main.dart'; // navigatorKey için

export 'package:stelinda/ui/widgets/app_notice.dart' show NoticeIcon;

/// Uygulamanın kısa bildirimleri: ekranın tepesinden inen kart
/// (`app_notice.dart`). Anlamı simge taşır: başarıda yeşil tik (ya da
/// konunun simgesi), hatada kırmızı ünlem, bilgide konunun simgesi.
/// Gezgin henüz yoksa (uygulama açılmadan, bazı testler) bir şey yapmaz.
abstract final class AppNotifier {
  /// İş tamam.
  static void success(String message, {NoticeIcon icon = NoticeIcon.check}) =>
      _show(Notice(message, icon: icon));

  /// Bir şey olmadı.
  static void error(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _show(Notice(
        message,
        icon: NoticeIcon.alert,
        actionLabel: actionLabel,
        onAction: onAction,
      ));

  /// Bilgi: konunun simgesiyle.
  static void info(
    String message, {
    required NoticeIcon icon,
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      _show(Notice(
        message,
        icon: icon,
        actionLabel: actionLabel,
        onAction: onAction,
      ));

  static void _show(Notice notice) {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null) return;
    AppNotice.show(overlay, notice);
  }
}
