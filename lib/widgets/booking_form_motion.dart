import 'package:flutter/material.dart';

import 'dashboard_glass.dart';

class BookingValueMotion extends StatelessWidget {
  const BookingValueMotion({
    super.key,
    required this.value,
    required this.child,
  });

  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: dashboardReduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 280),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
    child: KeyedSubtree(key: ValueKey(value), child: child),
  );
}

/// Staggers the initial appearance of the booking sections.
class BookingFormEntrance extends StatefulWidget {
  const BookingFormEntrance({super.key, required this.children});

  final List<Widget> children;

  @override
  State<BookingFormEntrance> createState() => _BookingFormEntranceState();
}

class _BookingFormEntranceState extends State<BookingFormEntrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (dashboardReduceMotion(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _controller.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      for (var i = 0; i < widget.children.length; i++)
        AnimatedBuilder(
          animation: _controller,
          child: widget.children[i],
          builder: (context, child) {
            final start = (i * .105).clamp(0.0, .55);
            final t = Interval(
              start,
              1,
              curve: Curves.easeOutCubic,
            ).transform(_controller.value);
            return Opacity(
              opacity: .35 + .65 * t,
              child: Transform.translate(
                offset: Offset(0, 14 * (1 - t)),
                child: child,
              ),
            );
          },
        ),
    ],
  );
}

/// A single light sweep across the booking header when it opens.
class BookingFormHeader extends StatefulWidget {
  const BookingFormHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onClose;

  @override
  State<BookingFormHeader> createState() => _BookingFormHeaderState();
}

class _BookingFormHeaderState extends State<BookingFormHeader>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (dashboardReduceMotion(context)) {
      _controller.value = 1;
    } else if (!_started) {
      _controller.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        child: Row(
          spacing: 12,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.onSurface.withValues(alpha: .12),
                    colors.onSurface.withValues(alpha: .035),
                  ],
                ),
                border: Border.all(
                  color: colors.onSurface.withValues(alpha: .18),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Icon(
                  Icons.event_available_rounded,
                  color: colors.primary,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.4,
                    ),
                  ),
                  Text(
                    widget.subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Закрыть',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        builder: (context, child) {
          final t = Curves.easeInOutCubic.transform(_controller.value);
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-3 + 6 * t, 0),
                end: Alignment(-1.5 + 6 * t, 0),
                colors: [
                  Colors.transparent,
                  colors.onSurface.withValues(alpha: .10 * (1 - t)),
                  Colors.transparent,
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: child,
            ),
          );
        },
      ),
    );
  }
}

/// Highlights the edge of a section as the pointer enters it.
class BookingSectionSurface extends StatefulWidget {
  const BookingSectionSurface({super.key, required this.child});

  final Widget child;

  @override
  State<BookingSectionSurface> createState() => _BookingSectionSurfaceState();
}

class _BookingSectionSurfaceState extends State<BookingSectionSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(20);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: dashboardReduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.onSurface.withValues(alpha: _hovered ? .09 : .035),
              colors.onSurface.withValues(alpha: .025),
            ],
          ),
          border: Border.all(
            color: _hovered
                ? colors.onSurface.withValues(alpha: .28)
                : colors.outlineVariant.withValues(alpha: .6),
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
