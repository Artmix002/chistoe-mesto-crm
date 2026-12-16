import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout.dart';
import 'dashboard_glass.dart';
import 'dashboard_background.dart';

/// Общая адаптивная оболочка рабочего стола CRM.
///
/// Содержит навигационную панель, заголовок, действия верхней панели и
/// прокручиваемую область страницы. Бизнес-экраны передаются снаружи, поэтому
/// состояние CRM не смешивается с кодом адаптивной вёрстки.
class DashboardShell extends StatelessWidget {
  const DashboardShell({
    super.key,
    required this.darkMode,
    required this.sidebar,
    required this.title,
    required this.now,
    required this.hasUnreadNotifications,
    required this.onOpenNotifications,
    this.syncing = false,
    this.selectedPage = 0,
    this.mobileDestinations = const [],
    this.onPageSelected,
    this.sidebarCollapsed = false,
    this.headerControl,
    this.updateNotice,
    this.background = DashboardBackground.prism,
    required this.body,
    this.bodyHandlesScrolling = false,
  });

  final bool darkMode;
  final Widget sidebar;
  final String title;
  final DateTime now;
  final bool hasUnreadNotifications;
  final VoidCallback onOpenNotifications;
  final bool syncing;
  final int selectedPage;
  final List<DashboardMobileDestination> mobileDestinations;
  final ValueChanged<int>? onPageSelected;
  final Widget body;
  final bool bodyHandlesScrolling;
  final bool sidebarCollapsed;
  final Widget? headerControl;
  final Widget? updateNotice;
  final DashboardBackground background;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = usesCompactNavigation(constraints.maxWidth);
      final scheme = Theme.of(context).colorScheme;
      final gutter = compact ? 16.0 : 28.0;
      final toolbarHeight = compact ? 56.0 : 64.0;
      final noticeHeight = updateNotice == null ? 0.0 : 64.0;
      final showDashboardBackdrop =
          (selectedPage == 0 ||
              selectedPage == 2 ||
              selectedPage == 3 ||
              selectedPage == 4 ||
              selectedPage == 6 ||
              selectedPage == 7) &&
          !MediaQuery.highContrastOf(context);
      final mainSurface = darkMode
          ? const Color(0xFF211E23)
          : const Color(0xFFF9F5F0);
      final mainTint = mainSurface.withValues(alpha: darkMode ? .78 : .84);
      final floatingBar =
          compact && mobileDestinations.length >= 2 && onPageSelected != null;
      final sidebarPanel = Stack(
        fit: StackFit.expand,
        children: [
          if (compact && !MediaQuery.highContrastOf(context))
            DashboardAmbientBackdrop(background: background),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(sidebarInset),
              child: sidebar,
            ),
          ),
        ],
      );
      return Scaffold(
        extendBody: floatingBar,
        backgroundColor: scheme.surface,
        drawer: compact
            ? Drawer(
                width: 286,
                backgroundColor: Colors.transparent,
                child: sidebarPanel,
              )
            : null,
        bottomNavigationBar: floatingBar
            ? _MobileNavigationBar(
                selectedPage: selectedPage,
                destinations: mobileDestinations,
                onPageSelected: onPageSelected!,
              )
            : null,
        body: Builder(
          builder: (context) {
            final bottomGutter = floatingBar
                ? MediaQuery.paddingOf(context).bottom
                : 0.0;
            return Stack(
              fit: StackFit.expand,
              children: [
                if (showDashboardBackdrop)
                  DashboardAmbientBackdrop(background: background),
                Row(
                  children: [
                    if (!compact)
                      AnimatedContainer(
                        duration: dashboardReduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 420),
                        curve: Curves.easeOutQuart,
                        width: sidebarCollapsed
                            ? sidebarCollapsedWidth
                            : sidebarExpandedWidth,
                        child: sidebarPanel,
                      ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 0 : 8),
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Color.alphaBlend(
                                Colors.white.withValues(
                                  alpha: darkMode ? .19 : .85,
                                ),
                                scheme.outlineVariant.withValues(alpha: .5),
                              ),
                              width: 1.2,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: ColoredBox(
                              color: showDashboardBackdrop
                                  ? Colors.transparent
                                  : darkMode
                                  ? const Color(0xFF141415)
                                  : const Color(0xFFF6F5F2),
                              child: SafeArea(
                                bottom: false,
                                child: BackdropGroup(
                                  child: Stack(
                                    children: [
                                      if (showDashboardBackdrop)
                                        Positioned.fill(
                                          child: BackdropFilter(
                                            filter: ImageFilter.blur(
                                              sigmaX: 16,
                                              sigmaY: 16,
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: mainSurface.withValues(
                                                  alpha: darkMode ? .62 : .66,
                                                ),
                                                gradient: LinearGradient(
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                  stops: const [0, .28, .54, 1],
                                                  colors: [
                                                    Color.alphaBlend(
                                                      Colors.white.withValues(
                                                        alpha: darkMode
                                                            ? .13
                                                            : .46,
                                                      ),
                                                      mainTint,
                                                    ),
                                                    Color.alphaBlend(
                                                      Colors.white.withValues(
                                                        alpha: darkMode
                                                            ? .045
                                                            : .13,
                                                      ),
                                                      mainTint,
                                                    ),
                                                    mainTint,
                                                    Color.alphaBlend(
                                                      scheme.primary.withValues(
                                                        alpha: darkMode
                                                            ? .075
                                                            : .055,
                                                      ),
                                                      mainTint,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              child: const SizedBox.expand(),
                                            ),
                                          ),
                                        ),
                                      Positioned.fill(
                                        child: DashboardReveal(
                                          key: ValueKey(selectedPage),
                                          distance: 12,
                                          duration: const Duration(
                                            milliseconds: 320,
                                          ),
                                          child: bodyHandlesScrolling
                                              ? Padding(
                                                  padding: EdgeInsets.fromLTRB(
                                                    gutter,
                                                    toolbarHeight +
                                                        20 +
                                                        noticeHeight,
                                                    gutter,
                                                    16 + bottomGutter,
                                                  ),
                                                  child: body,
                                                )
                                              : SingleChildScrollView(
                                                  key: ValueKey(selectedPage),
                                                  padding: EdgeInsets.fromLTRB(
                                                    gutter,
                                                    toolbarHeight +
                                                        22 +
                                                        noticeHeight,
                                                    gutter,
                                                    26 + bottomGutter,
                                                  ),
                                                  child: body,
                                                ),
                                        ),
                                      ),
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        child: _Header(
                                          height: toolbarHeight,
                                          gutter: gutter,
                                          compact: compact,
                                          darkMode: darkMode,
                                          title: title,
                                          now: now,
                                          control: headerControl,
                                        ),
                                      ),
                                      if (updateNotice != null)
                                        Positioned(
                                          top: toolbarHeight + 8,
                                          left: gutter,
                                          right: gutter,
                                          height: 48,
                                          child: updateNotice!,
                                        ),
                                      if (syncing)
                                        Positioned(
                                          top: toolbarHeight - 2,
                                          left: 12,
                                          right: 12,
                                          child: const LinearProgressIndicator(
                                            minHeight: 2,
                                            semanticsLabel: 'Синхронизация',
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

class DashboardMobileDestination {
  const DashboardMobileDestination({
    required this.pageIndex,
    required this.label,
    required this.icon,
    this.isMore = false,
  });

  final int pageIndex;
  final String label;
  final IconData icon;
  final bool isMore;
}

class _MobileNavigationBar extends StatelessWidget {
  const _MobileNavigationBar({
    required this.selectedPage,
    required this.destinations,
    required this.onPageSelected,
  });

  final int selectedPage;
  final List<DashboardMobileDestination> destinations;
  final ValueChanged<int> onPageSelected;

  @override
  Widget build(BuildContext context) {
    var selectedIndex = destinations.indexWhere(
      (destination) => destination.pageIndex == selectedPage,
    );
    if (selectedIndex < 0) {
      selectedIndex = destinations.indexWhere(
        (destination) => destination.isMore,
      );
    }
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 320);
    final index = selectedIndex < 0 ? 0 : selectedIndex;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: DashboardGlass(
        surface: colors.surface,
        border: colors.outlineVariant,
        cornerRadius: 28,
        tintOpacity: dark ? .79 : .86,
        child: SizedBox(
          height: 62,
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: AnimatedAlign(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  alignment: AlignmentDirectional(
                    -1 + 2 * index / (destinations.length - 1),
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / destinations.length,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(index),
                        tween: Tween(begin: reduce ? 1 : .86, end: 1),
                        duration: duration,
                        curve: Curves.easeOutBack,
                        builder: (context, amount, child) => Transform.scale(
                          scaleX: amount,
                          scaleY: 2 - amount,
                          child: child,
                        ),
                        child: Container(
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: .36),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                colors.primary.withValues(alpha: .28),
                                colors.primary.withValues(alpha: .10),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              NavigationBarTheme(
                data: NavigationBarTheme.of(context).copyWith(
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => TextStyle(
                      fontSize: 10,
                      fontWeight: states.contains(WidgetState.selected)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: states.contains(WidgetState.selected)
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                child: NavigationBar(
                  height: 62,
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: Colors.transparent,
                  animationDuration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  selectedIndex: index,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (index) {
                    final destination = destinations[index];
                    if (Theme.of(context).platform == TargetPlatform.iOS &&
                        (destination.isMore ||
                            destination.pageIndex != selectedPage)) {
                      HapticFeedback.selectionClick();
                    }
                    if (destination.isMore) {
                      Scaffold.of(context).openDrawer();
                      return;
                    }
                    onPageSelected(destination.pageIndex);
                  },
                  destinations: destinations.map((destination) {
                    return NavigationDestination(
                      icon: Icon(
                        destination.icon,
                        size: 21,
                        color: colors.onSurfaceVariant,
                      ),
                      selectedIcon: Icon(
                        destination.icon,
                        size: 22,
                        color: colors.primary,
                      ),
                      label: destination.label,
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.height,
    required this.gutter,
    required this.compact,
    required this.darkMode,
    required this.title,
    required this.now,
    required this.control,
  });

  final double height, gutter;
  final bool compact, darkMode;
  final String title;
  final DateTime now;
  final Widget? control;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final toolbar = ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: gutter),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(
              alpha: highContrast ? 1 : (darkMode ? .55 : .70),
            ),
            gradient: highContrast
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: darkMode ? .075 : .20),
                      scheme.surface.withValues(alpha: darkMode ? .22 : .32),
                    ],
                  ),
            border: Border(
              bottom: BorderSide(
                color: scheme.outlineVariant.withValues(
                  alpha: highContrast ? 1 : .28,
                ),
              ),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: Row(
              children: [
                Expanded(
                  flex: compact && control != null ? 2 : 1,
                  child: Semantics(
                    header: true,
                    child: DashboardReveal(
                      key: ValueKey(title),
                      distance: 5,
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 0,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: compact ? 20 : 24,
                              letterSpacing: -.55,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (control != null) _Clock(now: now),
                        ],
                      ),
                    ),
                  ),
                ),
                if (control != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: compact ? 3 : 1,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: compact ? 160 : 246,
                        ),
                        child: control!,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return toolbar;
  }
}

class _Clock extends StatelessWidget {
  const _Clock({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    const months = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря',
    ];
    const weekdays = [
      'понедельник',
      'вторник',
      'среда',
      'четверг',
      'пятница',
      'суббота',
      'воскресенье',
    ];
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final colors = Theme.of(context).colorScheme;
    return Text(
      MediaQuery.sizeOf(context).width < 600
          ? '${now.day} ${months[now.month - 1].substring(0, 3)} · $time'
          : '${now.day} ${months[now.month - 1]}, ${weekdays[now.weekday - 1]} · $time',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: colors.onSurfaceVariant,
        fontSize: 13,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
