import 'package:PiliBro/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class CustomToast extends StatelessWidget {
  const CustomToast(this.msg, {super.key});

  final String msg;

  static double toastOpacity = Pref.defaultToastOp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return Container(
      margin: .only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 30,
      ),
      padding: const .symmetric(horizontal: 17, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: toastOpacity),
        borderRadius: const .all(.circular(20)),
      ),
      child: Text(
        msg,
        style: TextStyle(
          fontSize: 13,
          color: colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget(this.msg, {super.key});

  ///loading msg
  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const .symmetric(horizontal: 30, vertical: 20),
      decoration: BoxDecoration(
        color: theme.dialogTheme.backgroundColor,
        borderRadius: const .all(.circular(15)),
      ),
      child: Column(
        spacing: 20,
        mainAxisSize: .min,
        children: [
          //loading animation
          CircularProgressIndicator(
            strokeWidth: 3,
            valueColor: AlwaysStoppedAnimation(onSurfaceVariant),
          ),
          //msg
          Text(msg, style: TextStyle(color: onSurfaceVariant)),
        ],
      ),
    );
  }
}

class NotifyWarning extends StatelessWidget {
  const NotifyWarning(this.msg, {super.key});

  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    return Container(
      decoration: BoxDecoration(
        borderRadius: const .all(.circular(8)),
        color: theme.dialogTheme.backgroundColor,
      ),
      padding: const .symmetric(horizontal: 20, vertical: 10),
      child: Column(
        spacing: 5,
        mainAxisSize: .min,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 22,
            color: onSurfaceVariant,
          ),
          Text(msg, style: TextStyle(color: onSurfaceVariant)),
        ],
      ),
    );
  }
}

enum CdnToastStyle { switched, audio, fallback, error, cacheAnomaly }

void showCdnSwitchToast(
  String msg, {
  CdnToastStyle style = CdnToastStyle.switched,
  Duration displayTime = const Duration(seconds: 3),
}) {
  SmartDialog.showToast(
    msg,
    alignment: Alignment.topCenter,
    displayType: SmartToastType.normal,
    displayTime: displayTime,
    builder: (_) => CdnSwitchToast(msg, style: style),
  );
}

class CdnSwitchToast extends StatelessWidget {
  const CdnSwitchToast(
    this.msg, {
    super.key,
    this.style = CdnToastStyle.switched,
  });

  final String msg;
  final CdnToastStyle style;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final isDark = colorScheme.brightness == Brightness.dark;
    final (Color bg, Color fg, Color accent, IconData icon) = switch (style) {
      CdnToastStyle.switched => (
        colorScheme.tertiaryContainer,
        colorScheme.onTertiaryContainer,
        colorScheme.tertiary,
        Icons.swap_horiz_rounded,
      ),
      CdnToastStyle.audio => isDark
          ? (
              const Color(0xFF4A152C),
              const Color(0xFFFFD8E4),
              const Color(0xFFFF6B9D),
              Icons.music_note_rounded,
            )
          : (
              const Color(0xFFFCE4EC),
              const Color(0xFF880E4F),
              const Color(0xFFE91E63),
              Icons.music_note_rounded,
            ),
      CdnToastStyle.fallback => isDark
          ? (
              const Color(0xFF3E2D0F),
              const Color(0xFFFFE082),
              const Color(0xFFFFB300),
              Icons.replay_rounded,
            )
          : (
              const Color(0xFFFFF8E1),
              const Color(0xFF5D4037),
              const Color(0xFFFF8F00),
              Icons.replay_rounded,
            ),
      CdnToastStyle.error => (
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
        colorScheme.error,
        Icons.warning_amber_rounded,
      ),
      CdnToastStyle.cacheAnomaly => isDark
          ? (
              const Color(0xFF31105E),
              const Color(0xFFF3E5FF),
              const Color(0xFFC084FC),
              Icons.science_rounded,
            )
          : (
              const Color(0xFF6D28D9),
              const Color(0xFFFFFFFF),
              const Color(0xFFE9D5FF),
              Icons.science_rounded,
            ),
    };
    return Container(
      margin: EdgeInsets.only(
        top: MediaQuery.viewPaddingOf(context).top + 20,
        left: 20,
        right: 20,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: bg.withValues(
          alpha: style == CdnToastStyle.cacheAnomaly
              ? 0.96
              : CustomToast.toastOpacity.clamp(0.88, 1.0),
        ),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(
          color: accent.withValues(
            alpha: style == CdnToastStyle.cacheAnomaly ? 0.95 : 0.75,
          ),
          width: style == CdnToastStyle.cacheAnomaly ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 18,
            color: style == CdnToastStyle.audio ||
                    style == CdnToastStyle.fallback ||
                    (style == CdnToastStyle.cacheAnomaly && isDark)
                ? accent
                : fg,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              msg,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}