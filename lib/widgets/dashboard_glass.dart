import 'dart:ui' as ui;

import 'package:flutter/material.dart';

bool dashboardReduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.accessibleNavigationOf(context);

AnimationStyle dashboardDialogMotion(BuildContext context) =>
    dashboardReduceMotion(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutCubic,
        duration: Duration(milliseconds: 320),
        reverseDuration: Duration(milliseconds: 210),
      );

class DashboardGlass extends StatefulWidget {
  const DashboardGlass({
    super.key,
    required this.surface,
    required this.border,
    this.padding = EdgeInsets.zero,
    this.cornerRadius = 20,
    this.tintOpacity,
    this.animateHighlights = true,
    required this.child,
  });

  final Color surface, border;
  final EdgeInsetsGeometry padding;
  final double cornerRadius;
  final double? tintOpacity;
  final bool animateHighlights;
  final Widget child;

  @override
  State<DashboardGlass> createState() => _DashboardGlassState();
}

class _DashboardGlassState extends State<DashboardGlass>
    with SingleTickerProviderStateMixin {
  final _pointer = ValueNotifier<Offset>(Offset.zero);
  late final AnimationController _shine;
  late final _paintUpdates = Listenable.merge([_pointer, _shine]);
  bool _lit = false;

  @override
  void initState() {
    super.initState();
    _shine = AnimationController(vsync: this);
  }

  void _lightAt(Offset position) {
    _pointer.value = position;
    if (_lit) return;
    _lit = true;
    _shine.animateTo(
      1,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
    );
  }

  void _dim() {
    if (!_lit) return;
    _lit = false;
    _shine.animateTo(
      0,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _shine.dispose();
    _pointer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final opaque = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(widget.cornerRadius);
    final rim = Colors.white.withValues(alpha: dark ? .19 : .85);
    final tint = widget.surface.withValues(alpha: widget.tintOpacity ?? 0);
    final panel = Container(
      padding: widget.padding,
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: opaque
              ? widget.border
              : Color.alphaBlend(rim, widget.border.withValues(alpha: .5)),
        ),
      ),
      decoration: BoxDecoration(
        color: widget.surface.withValues(
          alpha: opaque ? 1 : (dark ? .62 : .66),
        ),
        borderRadius: radius,
        gradient: opaque
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, .28, .54, 1],
                colors: [
                  Color.alphaBlend(
                    Colors.white.withValues(alpha: dark ? .13 : .46),
                    tint,
                  ),
                  Color.alphaBlend(
                    Colors.white.withValues(alpha: dark ? .045 : .13),
                    tint,
                  ),
                  tint,
                  Color.alphaBlend(
                    colors.primary.withValues(alpha: dark ? .075 : .055),
                    tint,
                  ),
                ],
              ),
      ),
      child: widget.child,
    );
    final reduce = dashboardReduceMotion(context) || !widget.animateHighlights;
    final glass = ClipRRect(
      borderRadius: radius,
      child: opaque
          ? panel
          : BackdropFilter.grouped(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: CustomPaint(
                foregroundPainter: _GlassEdgePainter(
                  dark,
                  widget.cornerRadius,
                  reduce ? null : _pointer,
                  reduce ? null : _shine,
                  reduce ? null : _paintUpdates,
                ),
                child: panel,
              ),
            ),
    );
    if (opaque || reduce) return glass;
    return MouseRegion(
      onHover: (event) => _lightAt(event.localPosition),
      onExit: (_) => _dim(),
      child: Listener(
        onPointerDown: (event) => _lightAt(event.localPosition),
        onPointerMove: (event) => _lightAt(event.localPosition),
        onPointerUp: (_) => _dim(),
        onPointerCancel: (_) => _dim(),
        child: glass,
      ),
    );
  }
}

class _GlassEdgePainter extends CustomPainter {
  _GlassEdgePainter(
    this.dark,
    this.cornerRadius,
    this.pointer,
    this.shine,
    Listenable? repaint,
  ) : super(repaint: repaint);
  final bool dark;
  final double cornerRadius;
  final ValueNotifier<Offset>? pointer;
  final Animation<double>? shine;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 4) return;
    final bounds = (Offset.zero & size).deflate(1.5);
    final highlight = Colors.white.withValues(alpha: dark ? .48 : .95);
    final warm = const Color(0xFFFFC08F).withValues(alpha: dark ? .26 : .40);
    final position = pointer?.value;
    final intensity = shine?.value ?? 0;
    final shape = RRect.fromRectAndRadius(
      bounds,
      Radius.circular(cornerRadius - 1.5),
    );
    if (position != null && intensity > .001) {
      final glow = Rect.fromCircle(center: position, radius: 152);
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: (dark ? .16 : .35) * intensity),
              Colors.transparent,
            ],
          ).createShader(glow),
      );
      canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: .72 * intensity),
              Colors.transparent,
            ],
          ).createShader(glow),
      );
    }
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .20, .43, .76, 1],
          colors: [
            highlight,
            Colors.transparent,
            Colors.transparent,
            warm,
            highlight,
          ],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.cornerRadius != cornerRadius ||
      oldDelegate.shine != shine;
}

class DashboardReveal extends StatelessWidget {
  const DashboardReveal({
    super.key,
    required this.child,
    this.delay = 0,
    this.distance = 16,
    this.duration = const Duration(milliseconds: 540),
  });
  final Widget child;
  final double delay, distance;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (dashboardReduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Interval(delay, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, amount, child) => Transform.translate(
        offset: Offset(0, distance * (1 - amount)),
        transformHitTests: false,
        child: Opacity(opacity: .25 + .75 * amount, child: child),
      ),
    );
  }
}

class DashboardPressMotion extends StatefulWidget {
  const DashboardPressMotion({super.key, required this.builder});
  final Widget Function(WidgetStatesController states) builder;

  @override
  State<DashboardPressMotion> createState() => _DashboardPressMotionState();
}

class _DashboardPressMotionState extends State<DashboardPressMotion> {
  final _states = WidgetStatesController();
  bool _pressed = false;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _states.addListener(_handleStates);
  }

  void _handleStates() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final pressed = _states.value.contains(WidgetState.pressed);
      if (pressed != _pressed) setState(() => _pressed = pressed);
    });
  }

  @override
  void dispose() {
    _states.removeListener(_handleStates);
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final button = widget.builder(_states);
    if (dashboardReduceMotion(context)) return button;
    return AnimatedScale(
      scale: _pressed ? .965 : 1,
      duration: Duration(milliseconds: _pressed ? 82 : 240),
      curve: _pressed ? Curves.easeOut : Curves.easeOutCubic,
      child: button,
    );
  }
}
