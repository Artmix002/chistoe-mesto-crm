import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';

import 'dashboard_glass.dart';

/// The shared glass material for windows opened from the dashboard.
class DashboardDialog extends StatelessWidget {
  const DashboardDialog({
    super.key,
    required this.child,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 40,
      vertical: 24,
    ),
    this.constraints,
  });

  final Widget child;
  final EdgeInsets insetPadding;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: colors.outlineVariant.withValues(alpha: .7),
      ),
    );
    final dialogTheme = theme.copyWith(
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.onSurface.withValues(alpha: .055),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: colors.primary, width: 1.6),
        ),
        errorBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: colors.error),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerHigh),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
    final route = ModalRoute.of(context)?.animation;
    final lens =
        !dashboardReduceMotion(context) && !MediaQuery.highContrastOf(context);
    final glass = DashboardGlass(
      surface: colors.surface,
      border: colors.outlineVariant,
      cornerRadius: 24,
      child: Theme(data: dialogTheme, child: child),
    );
    return Dialog(
      insetPadding: insetPadding,
      constraints: constraints,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      child: !lens || route == null
          ? glass
          : AnimatedBuilder(
              animation: route,
              child: glass,
              builder: (_, panel) {
                final angle = route.value * (1 - route.value) * 4;
                if (angle <= 0) return panel!;
                final matrix = Matrix4.translationValues(0, angle * 9, 0);
                return ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ImageFilter.matrix(
                      matrix.storage,
                      filterQuality: FilterQuality.low,
                    ),
                    child: panel,
                  ),
                );
              },
            ),
    );
  }
}

/// An alert with the same material as dashboard forms.
class DashboardAlertDialog extends StatelessWidget {
  const DashboardAlertDialog({
    super.key,
    this.title,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 40,
      vertical: 24,
    ),
    this.content,
    this.actions,
    this.scrollable = false,
    this.width = 480,
  });

  final Widget? title;
  final EdgeInsets insetPadding;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DashboardDialog(
      insetPadding: insetPadding,
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                DefaultTextStyle.merge(
                  style:
                      theme.dialogTheme.titleTextStyle ??
                      theme.textTheme.titleLarge,
                  child: title!,
                ),
              if (content != null) ...[
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: DefaultTextStyle.merge(
                      style: theme.textTheme.bodyMedium,
                      child: content!,
                    ),
                  ),
                ),
              ],
              if (actions != null && actions!.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions!,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<T?> showDealWindow<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Rect? origin,
}) {
  final reduced = dashboardReduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black38,
    transitionDuration: reduced
        ? Duration.zero
        : const Duration(milliseconds: 390),
    pageBuilder: (context, _, _) => SafeArea(child: builder(context)),
    transitionBuilder: (context, animation, _, child) {
      if (reduced) return child;
      final t = Curves.easeOutCubic.transform(animation.value);
      final viewport = MediaQuery.sizeOf(context);
      final travel = origin == null
          ? const Offset(0, 22)
          : origin.center - viewport.center(Offset.zero);
      final start = origin == null ? .92 : (origin.width / 680).clamp(.24, .75);
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6 * t, sigmaY: 6 * t),
        child: Transform.translate(
          offset: travel * (1 - t),
          child: Transform.scale(
            scale: start + (1 - start) * t,
            child: Opacity(opacity: t, child: child),
          ),
        ),
      );
    },
  );
}

void showSavedFeedback(BuildContext context, String message) {
  final reduced = dashboardReduceMotion(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 1600),
      behavior: SnackBarBehavior.floating,
      content: Row(
        children: [
          TweenAnimationBuilder<double>(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 450),
            curve: Curves.easeOutBack,
            tween: Tween(begin: 0, end: 1),
            builder: (_, t, child) => Transform.scale(scale: t, child: child),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Color(0xff79d3b3),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}
