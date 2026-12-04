import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/services/GameFeedbackService.dart';

/// Basılabilir bir yüzey çöktüğü an (depth-press, CLAUDE.md §2.4): patikada
/// ünite başlığı yerine oturduğundaki hafif titreşim (4 Ara 2026, kullanıcı).
/// Titreşim ayarına bağlı; sağlayıcı yoksa (testler, önizlemeler) bir şey
/// yapmaz. Çökmeyi kendisi çizen her yüzey basıldığı an bunu çağırır.
void pressHaptic(BuildContext context) =>
    context.read<GameFeedbackService?>()?.pressed();
