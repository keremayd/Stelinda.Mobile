import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:stelinda/l10n/l10n.dart';
import 'package:stelinda/providers/UserProvider.dart';
import 'package:stelinda/services/UserService.dart';
import 'package:stelinda/services/display_name_rules.dart';
import 'package:stelinda/ui/app_typography.dart';
import 'package:stelinda/ui/widgets/Buttons/depth_pressable_button.dart';

/// Profildeki kalemin penceresi: görünen adı değiştirir (4 Ara 2026,
/// kullanıcı onayı, `stelinda-onizleme/gorunen-ad/2-profil.png`). Ayarlar
/// penceresinin kalıbıyla alttan açılır, klavyenin üstünde durur.
Future<void> showDisplayNameSheet(BuildContext context) {
  final users = context.read<UserService>();
  final userProvider = context.read<UserProvider>();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    isScrollControlled: true,
    builder: (sheetContext) => DisplayNameSheet(
      initial: userProvider.user?.displayName ?? '',
      save: (name) async {
        final saved = await users.updateDisplayName(name);
        await userProvider.syncDisplayName(saved);
      },
    ),
  );
}

class DisplayNameSheet extends StatefulWidget {
  const DisplayNameSheet({super.key, required this.initial, required this.save});

  /// Şu anki ad; alan bununla dolu açılır.
  final String initial;

  /// Adı sunucuya yazar ve cihazdaki kopyayı günceller. Ad kurala uymazsa
  /// [DisplayNameRejected] atar.
  final Future<void> Function(String name) save;

  @override
  State<DisplayNameSheet> createState() => _DisplayNameSheetState();
}

class _DisplayNameSheetState extends State<DisplayNameSheet> {
  static const _bg = Color(0xFF041227);
  static const _lip = Color(0xFF0B2143);
  static const _handle = Color(0xFF163258);
  static const _muted = Color(0xFF8FA0B5);
  static const _fill = Color(0xFF0C2244);
  static const _accent = Color(0xFF1CB1F5);
  // Kayıt formunun uyarı rengi.
  static const _warning = Color(0xFFFF4D5E);

  late final TextEditingController _controller =
      TextEditingController(text: widget.initial)
        ..selection = TextSelection.collapsed(offset: widget.initial.length);
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      if (_error != null) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = DisplayNameRules.clean(_controller.text);
    final problem = DisplayNameRules.problem(context, name);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (name == widget.initial) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.save(name);
      if (mounted) Navigator.of(context).pop();
    } on DisplayNameRejected {
      if (mounted) setState(() => _error = context.l10n.nameInvalid);
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.profileNameSaveFailed);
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
    final l10n = context.l10n;
    final textStyle = TextStyle(
      color: Colors.white,
      fontSize: 30 * s,
      fontWeight: AppTypography.body,
      fontFamily: AppTypography.family,
    );

    return Padding(
      // Pencere klavyenin üstünde durur.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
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
                      l10n.profileNameTitle,
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: AppTypography.displayFamily,
                        fontSize: 46 * s,
                        fontWeight: AppTypography.heading,
                        height: 1,
                      ),
                    ),
                    SizedBox(height: 34 * s),
                    // Kayıt alanının malzemesi; odaktayken accent kontur,
                    // hatada uyarı rengi. Sayaç sağda soluk.
                    Container(
                      width: width,
                      height: 112 * s,
                      decoration: BoxDecoration(
                        color: _fill,
                        borderRadius: BorderRadius.circular(26 * s),
                        border: Border.all(
                          color: _error != null ? _warning : _accent,
                          width: 3.5 * s,
                        ),
                      ),
                      padding: EdgeInsets.symmetric(horizontal: 43 * s),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('display-name-field'),
                              controller: _controller,
                              autofocus: true,
                              readOnly: _saving,
                              maxLength: DisplayNameRules.maxLength,
                              keyboardType: TextInputType.name,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              cursorColor: _accent,
                              style: textStyle,
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                isCollapsed: true,
                                counterText: '',
                                hintText: l10n.authNameHint,
                                hintStyle: textStyle.copyWith(color: _muted),
                              ),
                            ),
                          ),
                          SizedBox(width: 16 * s),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _controller,
                            builder: (context, value, _) => Text(
                              '${value.text.characters.length}/${DisplayNameRules.maxLength}',
                              style: TextStyle(
                                color: _muted,
                                fontSize: 24 * s,
                                fontWeight: AppTypography.caption,
                                fontFamily: AppTypography.family,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 16 * s),
                    Text(
                      _error ?? l10n.profileNameNote,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _error != null ? _warning : _muted,
                        fontSize: 24 * s,
                        fontWeight: AppTypography.caption,
                        fontFamily: AppTypography.family,
                      ),
                    ),
                    SizedBox(height: 32 * s),
                    DepthPressableButton(
                      width: width,
                      height: 96 * s,
                      radius: 26 * s,
                      shadowOffset: 10 * s,
                      backgroundColor: const Color(0xFF93D334),
                      shadowColor: const Color(0xFF628C22),
                      fontSize: 28 * s,
                      enabled: !_saving,
                      onPressed: _submit,
                      child: _saving
                          ? SizedBox(
                              width: 30 * s,
                              height: 30 * s,
                              child: const CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              l10n.profileNameSave,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28 * s,
                                fontWeight: AppTypography.action,
                                fontFamily: AppTypography.family,
                              ),
                            ),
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
