import 'dart:async';

import 'package:stelinda/services/app_review.dart';
import 'package:stelinda/services/premium_store.dart';
import 'package:stelinda/ui/widgets/karty_flip_card.dart';
import 'package:stelinda/ui/widgets/step_intro_sheet.dart';

/// Bütün testlerden önce çalışır. Testler varsayılan olarak Android gibi
/// çalışıyor; satın alma şimdilik yalnız iOS'ta olduğu için premium girişleri
/// orada gizli. Önizlemeler uygulamanın iOS'taki hâlini çizsin.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  PremiumStore.debugSupportedOverride = true;
  // Ayarlar'daki "Uygulamayı değerlendir" satırı da iPhone'daki gibi
  // görünsün. Puan isteme (`AppReview.instance`) testlerde kapalı kalır.
  AppReview.debugStoreLinkShownOverride = true;
  // Adım kartları testlerde çıkmaz; depolama cevap vermiyor, oyun açılmazdı.
  debugStepIntroSeenOverride = true;
  // Tanışma kartı kendiliğinden kalkmaz: depolama aynı sebeple asılı kalır.
  debugKartyFlipHintOverride = true;
  await testMain();
}
