import 'dart:math' show pi;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../layout.dart';

import '../navigation.dart';
import 'dashboard_glass.dart';

class CrmSidebar extends StatelessWidget {
  const CrmSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    this.canView,
    this.userName = 'Профиль',
    this.userRole = 'Настройте аккаунт',
    this.onSwitchUser,
    this.onLogout,
    this.syncLabel,
    this.syncColor,
    this.onSyncStatus,
    this.darkMode = false,
    this.onThemeChanged,
    this.collapsed = false,
    this.onToggleCollapsed,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final bool Function(int index)? canView;
  final String userName;
  final String userRole;
  final VoidCallback? onSwitchUser;
  final VoidCallback? onLogout;
  final String? syncLabel;
  final Color? syncColor;
  final VoidCallback? onSyncStatus;
  final bool darkMode;
  final ValueChanged<bool>? onThemeChanged;
  final bool collapsed;
  final VoidCallback? onToggleCollapsed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final progress =
          ((constraints.maxWidth + 2 * sidebarInset - sidebarCollapsedWidth) /
                  (sidebarExpandedWidth - sidebarCollapsedWidth))
              .clamp(0.0, 1.0);
      final canCollapse = constraints.maxWidth <= sidebarExpandedWidth;
      return _panel(context, progress, canCollapse ? onToggleCollapsed : null);
    },
  );

  Widget _panel(BuildContext context, double progress, VoidCallback? toggle) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final details = _reveal(progress, .40);
    final inset = lerpDouble(6, 10, progress)!;
    final initial =
        userName.trim().characters.firstOrNull?.toUpperCase() ?? '·';
    const pages = [0, 1, 3, 2, 4, 5, 6, 8, 10, 9, 7];
    final visible = pages.where((i) => canView?.call(i) ?? true).toList();
    return DashboardGlass(
      surface: dark ? const Color(0xFF211E23) : const Color(0xFFF9F5F0),
      border: scheme.outlineVariant,
      tintOpacity: dark ? .78 : .84,
      padding: EdgeInsets.symmetric(horizontal: inset, vertical: 8),
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: toggle == null
              ? null
              : (event) {
                  final speed = event.primaryVelocity ?? 0;
                  if (collapsed ? speed > 250 : speed < -250) {
                    toggle();
                  }
                },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 50,
                child: Stack(
                  children: [
                    if (details > 0)
                      Positioned.fill(
                        right: toggle == null ? 0 : 44,
                        child: Opacity(
                          opacity: details,
                          child: Row(
                            spacing: 8,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: Image.asset(
                                  'assets/logo.png',
                                  width: 32,
                                  height: 32,
                                ),
                              ),
                              const Expanded(
                                child: Text(
                                  'Чистое место',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (toggle != null)
                      Align(
                        alignment: Alignment(progress, 0),
                        child: _CollapseButton(
                          collapsed: collapsed,
                          progress: progress,
                          onPressed: toggle,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final gap =
                        ((bounds.maxHeight -
                                    32 * visible.length -
                                    (onThemeChanged == null ? 0 : 48)) /
                                (visible.length +
                                    (onThemeChanged == null ? 1 : 2)))
                            .clamp(0.0, double.infinity);
                    final index = visible.indexOf(selected);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (index >= 0)
                          AnimatedPositioned(
                            top: gap + index * (gap + 32),
                            height: 30,
                            left: 0,
                            right: 0,
                            duration: dashboardReduceMotion(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 380),
                            curve: Curves.easeOutQuart,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  gradient: LinearGradient(
                                    colors: [
                                      scheme.primary.withValues(alpha: .21),
                                      scheme.primary.withValues(alpha: .075),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: scheme.primary.withValues(
                                      alpha: .35,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final (order, index) in pages.indexed)
                              if (canView?.call(index) ?? true)
                                Tooltip(
                                  key: ValueKey(index),
                                  message: crmPages[index].title,
                                  child: _NavigationItem(
                                    title: crmPages[index].title,
                                    icon: crmPageIcons[index],
                                    active: index == selected,
                                    onTap: () => onSelect(index),
                                    progress: progress,
                                    labelOpacity: _reveal(
                                      progress,
                                      .23 + order * .035,
                                    ),
                                  ),
                                ),
                            if (onThemeChanged != null)
                              SizedBox(
                                height: 48,
                                child: details == 0
                                    ? Center(
                                        child: IconButton(
                                          tooltip: 'Сменить тему',
                                          onPressed: () =>
                                              onThemeChanged!(!darkMode),
                                          icon: Icon(
                                            darkMode
                                                ? Icons.dark_mode_rounded
                                                : Icons.light_mode_rounded,
                                          ),
                                        ),
                                      )
                                    : _ThemeSwitch(
                                        darkMode: darkMode,
                                        onChanged: onThemeChanged!,
                                      ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (syncLabel != null)
                Tooltip(
                  message: syncLabel!,
                  child: InkWell(
                    onTap: onSyncStatus,
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 32,
                      child: Row(
                        children: [
                          const SizedBox(width: 12),
                          Icon(
                            Icons.cloud_sync_outlined,
                            size: 18,
                            color: syncColor,
                          ),
                          if (details > 0) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Opacity(
                                opacity: details,
                                child: Text(
                                  syncLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: syncColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: .055),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SizedBox(
                  height: 46,
                  child: LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        SizedBox(
                          width: lerpDouble(
                            (constraints.maxWidth - 30) / 2,
                            6,
                            progress,
                          ),
                        ),
                        Tooltip(
                          message: 'Сменить профиль · $userName',
                          child: InkWell(
                            onTap: onSwitchUser,
                            borderRadius: BorderRadius.circular(15),
                            child: CircleAvatar(
                              radius: 15,
                              backgroundColor: scheme.primary.withValues(
                                alpha: .13,
                              ),
                              foregroundColor: scheme.primary,
                              child: Text(initial),
                            ),
                          ),
                        ),
                        Expanded(
                          child: details == 0
                              ? const SizedBox.shrink()
                              : Opacity(
                                  opacity: details,
                                  child: InkWell(
                                    onTap: onSwitchUser,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            userName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        if (progress > .50 && onLogout != null)
                          Opacity(
                            opacity: _reveal(progress, .50),
                            child: IconButton(
                              tooltip: 'Выйти из аккаунта',
                              onPressed: onLogout,
                              icon: const Icon(Icons.logout_outlined, size: 18),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

double _reveal(double value, double start) => Curves.easeOutCubic.transform(
  ((value - start) / (1 - start)).clamp(0.0, 1.0),
);

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    super.key,
    required this.title,
    required this.icon,
    required this.active,
    required this.onTap,
    required this.progress,
    required this.labelOpacity,
  });

  final String title;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final double progress, labelOpacity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = BorderRadius.circular(12);
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 220);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: active,
        label: 'Раздел $title',
        onTap: onTap,
        excludeSemantics: true,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: shape,
            color: scheme.primary.withValues(alpha: active ? .025 : 0),
            border: Border.all(
              color: scheme.primary.withValues(alpha: active ? .08 : 0),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: shape,
              hoverColor: scheme.onSurface.withValues(alpha: .065),
              highlightColor: scheme.primary.withValues(alpha: .13),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final left = lerpDouble(
                    (constraints.maxWidth - 18) / 2,
                    18,
                    progress,
                  )!;
                  return SizedBox(
                    height: 30,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        if (active && progress > 0)
                          Positioned(
                            left: 7,
                            child: Opacity(
                              opacity: progress,
                              child: Container(
                                width: 3,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          left: left,
                          child: AnimatedScale(
                            scale: active ? 1.12 : 1,
                            duration: duration,
                            curve: Curves.easeOutBack,
                            child: TweenAnimationBuilder<Color?>(
                              tween: ColorTween(
                                end: active
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                              duration: duration,
                              builder: (context, color, _) =>
                                  Icon(icon, size: 18, color: color),
                            ),
                          ),
                        ),
                        if (labelOpacity > 0)
                          Positioned(
                            left: left + 24 + 6 * (1 - labelOpacity),
                            right: 6,
                            child: Opacity(
                              opacity: labelOpacity,
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: scheme.onSurface,
                                  fontSize: 13,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollapseButton extends StatelessWidget {
  const _CollapseButton({
    required this.collapsed,
    required this.progress,
    required this.onPressed,
  });
  final double progress;
  final bool collapsed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: collapsed ? 'Развернуть меню' : 'Свернуть меню',
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
    icon: Transform.rotate(
      angle: progress * pi,
      child: const Icon(Icons.chevron_right_rounded, size: 20),
    ),
  );
}

class _ThemeSwitch extends StatelessWidget {
  const _ThemeSwitch({required this.darkMode, required this.onChanged});
  final bool darkMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 350);
    final radius = BorderRadius.circular(14);
    return Semantics(
      label: 'Тёмная тема',
      toggled: darkMode,
      button: true,
      onTap: () => onChanged(!darkMode),
      excludeSemantics: true,
      child: Material(
        color: colors.onSurface.withValues(alpha: .07),
        borderRadius: radius,
        child: InkWell(
          onTap: () => onChanged(!darkMode),
          borderRadius: radius,
          child: SizedBox(
            height: 48,
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: duration,
                  curve: Curves.easeInOutCubic,
                  alignment: darkMode
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: .5,
                    child: Container(
                      margin: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: colors.primary.withValues(alpha: .4),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: colors.primary.withValues(
                              alpha: darkMode ? .25 : .16,
                            ),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: Icon(
                          Icons.light_mode_rounded,
                          color: darkMode
                              ? colors.onSurfaceVariant
                              : colors.primary,
                          size: 20,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Icon(
                          Icons.dark_mode_rounded,
                          color: darkMode
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
