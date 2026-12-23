import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/services/app_review.dart';
import 'package:stelinda/services/app_version_check.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';
import 'package:url_launcher/url_launcher.dart';

/// Uygulamanın kökünde durur (`MaterialApp.builder`): yüklü sürüm sunucudaki
/// en düşük sürümden eskiyse her şeyin üstüne "Yeni sürüm hazır" ekranı
/// gelir ve kapatılamaz (23 Ara 2026). Kontrol açılışta ve uygulama öne
/// gelince yapılır; öne gelişte en çok yarım saatte bir sorulur.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.check, required this.child});

  final AppVersionCheck check;
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  static const _recheckAfter = Duration(minutes: 30);

  UpdateRequirement? _requirement;
  DateTime? _lastCheck;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _requirement != null) return;
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last) < _recheckAfter) {
      return;
    }
    _run();
  }

  Future<void> _run() async {
    if (_checking || !widget.check.enabled) return;
    _checking = true;
    final requirement = await widget.check.check();
    _checking = false;
    _lastCheck = DateTime.now();
    // Bir kez gerekli görüldüyse oturum boyunca kalır: sürüm ancak
    // güncelleyince değişir, güncellenen uygulama da yeniden açılır.
    if (!mounted || requirement == null) return;
    setState(() => _requirement = requirement);
  }

  @override
  Widget build(BuildContext context) {
    final requirement = _requirement;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Ekran yumuşakça belirir; altındaki uygulama dokunulmaz ve ekran
        // okuyucuya kapalı kalır.
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          child: requirement == null
              ? const SizedBox.shrink()
              : BlockSemantics(
                  key: const ValueKey('update-required'),
                  child: UpdateRequiredScreen(requirement: requirement),
                ),
        ),
      ],
    );
  }
}

/// "Yeni sürüm hazır": Rövanş bitişinin tamir sahnesi (maskot kartı
/// onarıyor, kartta "Fertig!"), altında açıklama ve App Store'a götüren
/// düğme. Kuruluş hoş geldin ekranının: sahne üstte, sayfa zeminine erir.
class UpdateRequiredScreen extends StatefulWidget {
  const UpdateRequiredScreen({super.key, required this.requirement});

  final UpdateRequirement requirement;

  static final appStorePage =
      Uri.parse('https://apps.apple.com/app/id${AppReview.appStoreId}');

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  static const _bg = Color(0xFF041227);
  static const _text = Color(0xFFE9EEF5);
  static const _muted = Color(0xFF8FA0B5);
  static const _green = Color(0xFF93D334);
  static const _greenDepth = Color(0xFF628C22);

  /// Sahnenin ekran boyundaki payı ve yakınlaştırması (görsel 1085 × 1449):
  /// sahne kendi yüksekliğini doldurur, üstte boş şerit kalmaz.
  static const _sceneHeight = 0.70;
  static const _sceneZoom = 1.22;

  bool _storeFailed = false;

  Future<void> _openStore() async {
    var opened = false;
    try {
      opened = await launchUrl(
        UpdateRequiredScreen.appStorePage,
        mode: LaunchMode.externalApplication,
      );
    } catch (error) {
      if (kDebugMode) debugPrint('App Store açılamadı: $error');
    }
    if (mounted) setState(() => _storeFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final l10n = context.l10n;
    return Material(
      color: _bg,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SizedBox(
              height: size.height * _sceneHeight,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                  stops: [0.62, 1.0],
                ).createShader(rect),
                child: ClipRect(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    alignment: const Alignment(0.1, -0.35),
                    child: SizedBox(
                      width: size.width * _sceneZoom,
                      child: Image.asset(
                        'assets/scenes/karty_review_complete.png',
                        fit: BoxFit.fitWidth,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(builder: (context, constraints) {
              final s = constraints.maxWidth / 750;
              return Padding(
                padding: EdgeInsets.fromLTRB(48 * s, 24 * s, 48 * s, 34 * s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    Text(
                      l10n.updateRequiredTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _text,
                        fontFamily: AppTypography.displayFamily,
                        fontSize: 48 * s,
                        fontWeight: AppTypography.heading,
                        height: 1.15,
                      ),
                    ),
                    SizedBox(height: 16 * s),
                    Text(
                      l10n.updateRequiredBody,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _muted,
                        fontFamily: AppTypography.family,
                        fontSize: 26 * s,
                        fontWeight: AppTypography.body,
                        height: 1.3,
                      ),
                    ),
                    SizedBox(height: 44 * s),
                    DepthPressableButton(
                      key: const Key('update-required-store'),
                      text: l10n.updateRequiredAction,
                      width: 654 * s,
                      height: 96 * s,
                      radius: 26 * s,
                      shadowOffset: 10 * s,
                      backgroundColor: _green,
                      shadowColor: _greenDepth,
                      fontSize: 28 * s,
                      fontWeight: AppTypography.action,
                      onPressed: _openStore,
                    ),
                    SizedBox(height: 22 * s),
                    Text(
                      _storeFailed
                          ? l10n.updateRequiredStoreFailed
                          : l10n.updateRequiredVersions(
                              widget.requirement.installed,
                              widget.requirement.required,
                            ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _muted.withValues(alpha: 0.7),
                        fontFamily: AppTypography.family,
                        fontSize: 21 * s,
                        fontWeight: AppTypography.caption,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
