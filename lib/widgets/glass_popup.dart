import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dashboard_glass.dart';

class GlassPopupOption<T> {
  const GlassPopupOption(
    this.value,
    this.label, {
    this.icon,
    this.enabled = true,
    this.checked,
    this.dividerBefore = false,
    this.child,
  });
  final T value;
  final String label;
  final IconData? icon;
  final bool enabled, dividerBefore;
  final bool? checked;
  final Widget? child;
}

/// An anchored glass menu. The route also provides outside-click and Escape dismissal.
Future<T?> showGlassPopup<T>(
  BuildContext context, {
  required List<GlassPopupOption<T>> options,
  T? selected,
  String? title,
}) {
  final box = context.findRenderObject() as RenderBox;
  final overlay =
      Navigator.of(
            context,
            rootNavigator: true,
          ).overlay!.context.findRenderObject()
          as RenderBox;
  final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
  final anchor = origin & box.size;
  final reduce = dashboardReduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: reduce
        ? Duration.zero
        : const Duration(milliseconds: 240),
    pageBuilder: (context, animation, secondary) => LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final safe = MediaQuery.paddingOf(context);
        const margin = 10.0;
        final width = math.min(
          math.max(anchor.width, 240.0),
          math.min(380.0, math.max(0.0, size.width - margin * 2)),
        );
        final topLimit = safe.top + margin;
        final bottomLimit = size.height - safe.bottom - margin;
        final below = bottomLimit - anchor.bottom - 6;
        final above = anchor.top - topLimit - 6;
        final estimated = math.min(
          420.0,
          20.0 + options.length * 48 + (title == null ? 0 : 38),
        );
        final opensUp = below < estimated && above > below;
        final maxHeight = math.max(
          0.0,
          math.min(420.0, opensUp ? above : below),
        );
        final left = anchor.left
            .clamp(margin, math.max(margin, size.width - width - margin))
            .toDouble();
        final y = opensUp ? anchor.top - 6 : anchor.bottom + 6;
        return Stack(
          children: [
            Positioned(
              left: left,
              width: width,
              top: opensUp
                  ? null
                  : y
                        .clamp(
                          topLimit,
                          math.max(topLimit, bottomLimit - maxHeight),
                        )
                        .toDouble(),
              bottom: opensUp ? size.height - y : null,
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                ),
                child: ScaleTransition(
                  alignment: opensUp ? Alignment.bottomLeft : Alignment.topLeft,
                  scale: Tween<double>(begin: reduce ? 1 : .94, end: 1).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxHeight),
                    child: Builder(
                      builder: (context) {
                        final colors = Theme.of(context).colorScheme;
                        return DashboardGlass(
                          surface: colors.surface,
                          border: colors.outlineVariant,
                          cornerRadius: 19,
                          padding: const EdgeInsets.all(6),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (title != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      8,
                                      12,
                                      7,
                                    ),
                                    child: Text(
                                      title,
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                for (final option in options) ...[
                                  if (option.dividerBefore)
                                    Divider(
                                      height: 10,
                                      color: colors.onSurface.withValues(
                                        alpha: .13,
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    child: Material(
                                      color: option.value == selected
                                          ? colors.primary.withValues(
                                              alpha: .15,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: option.enabled
                                            ? () => Navigator.pop(
                                                context,
                                                option.value,
                                              )
                                            : null,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 11,
                                          ),
                                          child: Row(
                                            children: [
                                              if (option.icon != null) ...[
                                                Icon(
                                                  option.icon,
                                                  size: 18,
                                                  color: option.enabled
                                                      ? colors.onSurfaceVariant
                                                      : colors.onSurface
                                                            .withValues(
                                                              alpha: .3,
                                                            ),
                                                ),
                                                const SizedBox(width: 10),
                                              ],
                                              Expanded(
                                                child:
                                                    option.child ??
                                                    Text(
                                                      option.label,
                                                      style: TextStyle(
                                                        color: colors.onSurface
                                                            .withValues(
                                                              alpha:
                                                                  option.enabled
                                                                  ? 1
                                                                  : .38,
                                                            ),
                                                        fontWeight:
                                                            option.value ==
                                                                selected
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                      ),
                                                    ),
                                              ),
                                              if (option.checked == true ||
                                                  option.value == selected)
                                                Icon(
                                                  Icons.check_rounded,
                                                  size: 18,
                                                  color: colors.primary,
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
    transitionBuilder: (context, animation, secondary, child) => child,
  );
}

/// Glass replacement for the application's action menus.
class DashboardGlassMenu<T> extends StatelessWidget {
  const DashboardGlassMenu({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.initialValue,
    this.icon,
    this.child,
    this.tooltip,
    this.padding,
  });
  final List<PopupMenuEntry<T>> Function(BuildContext) itemBuilder;
  final ValueChanged<T>? onSelected;
  final T? initialValue;
  final Widget? icon, child;
  final String? tooltip;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchor) {
      Future<void> open() async {
        final entries = itemBuilder(
          anchor,
        ).whereType<PopupMenuItem<T>>().toList();
        final value = await showGlassPopup<T>(
          anchor,
          selected: initialValue,
          options: [
            for (final entry in entries)
              if (entry.value != null)
                GlassPopupOption<T>(
                  entry.value as T,
                  '',
                  enabled: entry.enabled,
                  child: entry.child,
                ),
          ],
        );
        if (anchor.mounted && value != null) onSelected?.call(value);
      }

      if (child != null) {
        return Tooltip(
          message: tooltip ?? 'Меню',
          child: InkWell(onTap: open, child: child),
        );
      }
      return IconButton(
        tooltip: tooltip,
        padding: padding ?? const EdgeInsets.all(8),
        icon: icon ?? const Icon(Icons.more_vert),
        onPressed: open,
      );
    },
  );
}

class GlassSelectField<T> extends StatelessWidget {
  const GlassSelectField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.hint = 'Выбрать',
    this.helper,
  });
  final String label, hint;
  final String? helper;
  final T? value;
  final List<GlassPopupOption<T>> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selected = options.where((o) => o.value == value).firstOrNull;
    return Builder(
      builder: (anchorContext) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final result = await showGlassPopup<T>(
            anchorContext,
            options: options,
            selected: value,
            title: label,
          );
          if (result != null && anchorContext.mounted) onChanged(result);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            filled: true,
            fillColor: colors.onSurface.withValues(alpha: .05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: colors.onSurface.withValues(alpha: .18),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: colors.onSurface.withValues(alpha: .18),
              ),
            ),
            suffixIcon: const Icon(Icons.expand_more_rounded),
          ),
          isEmpty: selected == null,
          child: Text(
            selected?.label ?? hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected == null
                  ? colors.onSurfaceVariant
                  : colors.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class GlassPopupButton<T> extends StatelessWidget {
  const GlassPopupButton({
    super.key,
    required this.options,
    required this.onSelected,
    required this.tooltip,
    this.selected,
  });
  final List<GlassPopupOption<T>> options;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final T? selected;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (anchorContext) => IconButton(
      tooltip: tooltip,
      icon: const Icon(Icons.more_horiz_rounded),
      onPressed: () async {
        final result = await showGlassPopup<T>(
          anchorContext,
          options: options,
          selected: selected,
          title: tooltip,
        );
        if (result != null && anchorContext.mounted) onSelected(result);
      },
    ),
  );
}
