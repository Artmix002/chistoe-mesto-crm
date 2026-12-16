import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'dashboard_glass.dart';

enum DashboardBackground {
  prism('Призма', 0x506EAE, 0xC87952, 0x579786, _Pattern.ribbon),
  midnight('Ночной залив', 0x315BBC, 0x4269AB, 0x249BA9, _Pattern.tide),
  amber('Мёд и медь', 0xE2A951, 0xA55D45, 0xF5C675, _Pattern.orbit),
  forest('Хвойный лес', 0x5C9275, 0xA5B46C, 0x367F75, _Pattern.tide),
  dusk('Сумерки', 0x7771CF, 0xB6619A, 0x4C70A8, _Pattern.ribbon),
  glacier('Ледник', 0x7CACD8, 0x4B89B8, 0x70D3D7, _Pattern.prism),
  ember('Тлеющие угли', 0xB13C3F, 0xDC783D, 0x834465, _Pattern.orbit),
  quartz('Розовый кварц', 0xD280A7, 0xA37BC9, 0xD7A18D, _Pattern.prism),
  aurora('Северное сияние', 0x4275BB, 0x40B995, 0x8B6CCD, _Pattern.aurora),
  graphite('Графит', 0x505664, 0xA5A9B2, 0x636A73, _Pattern.orbit);

  const DashboardBackground(
    this.label,
    this.first,
    this.second,
    this.third,
    this._pattern,
  );
  final String label;
  final int first, second, third;
  final _Pattern _pattern;

  static const preferenceKey = 'dashboard_background';

  static DashboardBackground fromPreference(String? value) =>
      values.where((background) => background.name == value).firstOrNull ??
      prism;
}

enum _Pattern { ribbon, tide, orbit, prism, aurora }

class DashboardAmbientBackdrop extends StatefulWidget {
  const DashboardAmbientBackdrop({
    super.key,
    this.background = DashboardBackground.prism,
  });

  final DashboardBackground background;

  @override
  State<DashboardAmbientBackdrop> createState() => _AmbientState();
}

class _AmbientState extends State<DashboardAmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final phase = AnimationController(vsync: this, upperBound: 2 * math.pi);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final live =
        context.dependOnInheritedWidgetOfExactType<MotionScope>()?.live ??
        false;
    if (live && !dashboardReduceMotion(context)) {
      phase.repeat(
        period: Duration(
          seconds: CrmMotion.of(context) == CrmMotion.full ? 22 : 38,
        ),
      );
    } else {
      phase.stop();
    }
  }

  @override
  void dispose() {
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRect(
          child: CustomPaint(
            painter: _BackgroundPainter(
              widget.background,
              dark,
              phase,
              dashboardReduceMotion(context)
                  ? 0
                  : CrmMotion.of(context) == CrmMotion.full
                  ? 1
                  : .55,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.background, this.dark, this.phase, this.strength)
    : super(repaint: phase);
  final Animation<double> phase;
  final double strength;
  final DashboardBackground background;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final first = Color(0xFF000000 | background.first);
    final second = Color(0xFF000000 | background.second);
    final third = Color(0xFF000000 | background.third);
    final base = dark ? const Color(0xFF151821) : const Color(0xFFF9F7F2);
    Color shade(Color tint) =>
        Color.alphaBlend(tint.withValues(alpha: .14), base);
    final isDefault = background == DashboardBackground.prism;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDefault
              ? dark
                    ? const [
                        Color(0xFF20232D),
                        Color(0xFF171821),
                        Color(0xFF192728),
                      ]
                    : const [
                        Color(0xFFE2E6F3),
                        Color(0xFFF0E8DC),
                        Color(0xFFDCEAE5),
                      ]
              : [shade(first), shade(second), shade(third)],
        ).createShader(bounds),
    );

    final breadth = size.longestSide;
    Color glow(Color color, double alpha) => dark
        ? color.withValues(alpha: alpha)
        : Color.lerp(color, Colors.white, .45)!.withValues(alpha: alpha + .08);
    void light(double x, double y, double radius, Color tint) {
      final center = Offset(
        size.width * (x + .09 * strength * math.sin(phase.value + 4 * y)),
        size.height * (y + .08 * strength * math.cos(phase.value + 5 * x)),
      );
      final region = Rect.fromCircle(center: center, radius: breadth * radius);
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = RadialGradient(
            stops: const [0, .5, 1],
            colors: [
              tint,
              tint.withValues(alpha: tint.a * .44),
              tint.withValues(alpha: 0),
            ],
          ).createShader(region),
      );
    }

    switch (background._pattern) {
      case _Pattern.ribbon:
        light(
          .10,
          .05,
          .58,
          isDefault && !dark ? const Color(0x8FA6C4FA) : glow(first, .52),
        );
        light(
          .77,
          .23,
          .42,
          isDefault && !dark ? const Color(0x9DEAC096) : glow(second, .50),
        );
        light(
          .90,
          .85,
          .56,
          isDefault && !dark ? const Color(0x8CB2DCD2) : glow(third, .50),
        );
      case _Pattern.tide:
        light(.04, .20, .58, glow(first, .55));
        light(.91, .88, .68, glow(second, .57));
        light(.60, .57, .39, glow(third, .32));
      case _Pattern.orbit:
        light(.23, .50, .58, glow(first, .47));
        light(.67, .10, .44, glow(second, .48));
        light(.92, .78, .43, glow(third, .38));
      case _Pattern.prism:
        light(.12, .95, .60, glow(first, .58));
        light(.64, .29, .46, glow(second, .46));
        light(.93, .05, .55, glow(third, .46));
      case _Pattern.aurora:
        light(.16, .08, .53, glow(first, .59));
        light(.48, .53, .58, glow(second, .63));
        light(.91, .83, .55, glow(third, .56));
    }

    final w = size.width;
    final h = size.height;
    canvas.translate(0, h * .045 * strength * math.sin(phase.value));
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.shortestSide * .005).clamp(1.0, 3.0)
      ..color = Colors.white.withValues(alpha: dark ? .23 : .64)
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        (size.shortestSide * .005).clamp(.65, 3.0),
      );
    switch (background._pattern) {
      case _Pattern.ribbon:
        canvas.drawPath(
          Path()
            ..moveTo(-w * .15, h * .84)
            ..cubicTo(w * .25, h * .1, w * .54, h, w * 1.12, h * .18),
          edge,
        );
      case _Pattern.tide:
        for (final y in [.12, .22, .34]) {
          canvas.drawPath(
            Path()
              ..moveTo(0, h * y)
              ..cubicTo(
                w * .46,
                h * (y + .8),
                w * .58,
                h * (y - .45),
                w,
                h * (y + .41),
              ),
            edge,
          );
        }
      case _Pattern.orbit:
        final center = Offset(w * .62, h * .48);
        for (final radius in [.31, .46, .62]) {
          canvas.drawOval(
            Rect.fromCenter(
              center: center,
              width: w * radius * 2,
              height: h * radius * 2,
            ),
            edge,
          );
        }
      case _Pattern.prism:
        for (final x in [.12, .29, .46]) {
          canvas.drawPath(
            Path()
              ..moveTo(w * x, 0)
              ..lineTo(w * (x + .4), h * .48)
              ..lineTo(w * (x + .05), h),
            edge,
          );
        }
      case _Pattern.aurora:
        for (final y in [.08, .24, .38]) {
          canvas.drawPath(
            Path()
              ..moveTo(-w * .06, h * (y + .5))
              ..cubicTo(
                w * .40,
                h * (y - .58),
                w * .55,
                h * (y + .82),
                w * 1.03,
                h * y,
              ),
            edge,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _BackgroundPainter oldDelegate) =>
      oldDelegate.strength != strength ||
      oldDelegate.dark != dark ||
      oldDelegate.background != background;
}
