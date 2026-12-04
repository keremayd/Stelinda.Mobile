import 'package:flutter/widgets.dart';
import 'package:stelinda/l10n/l10n.dart';

/// Görünen ad (4 Ara 2026, kullanıcı kararı): ad ve soyad yerine tek alan;
/// ligde başkalarına yalnız bu görünür. Sunucudaki `DisplayNameRules`'ın
/// aynısı: 2–20 karakter; harf (her alfabe), rakam, boşluk ve . ' ’ - _.
/// Sunucu yine denetler; burada denetlemek beklemeden uyarı göstermek için.
class DisplayNameRules {
  DisplayNameRules._();

  static const minLength = 2;
  static const maxLength = 20;

  static final _allowed =
      RegExp(r"^[\p{L}\p{M}\p{N} .'’\-_]+$", unicode: true);
  static final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
  static final _spaces = RegExp(r'\s+');

  /// Baştaki ve sondaki boşluk atılır, aradakiler tek boşluk olur.
  static String clean(String raw) => raw.trim().replaceAll(_spaces, ' ');

  /// Adın sorunu varsa kullanıcıya gösterilecek metin, yoksa null.
  static String? problem(BuildContext context, String raw) {
    final name = clean(raw);
    final l10n = context.l10n;
    if (name.isEmpty) return l10n.authNameRequired;
    if (name.characters.length < minLength) return l10n.nameTooShort;
    if (name.characters.length > maxLength ||
        !_allowed.hasMatch(name) ||
        !_letterOrDigit.hasMatch(name)) {
      return l10n.nameInvalid;
    }
    return null;
  }
}
