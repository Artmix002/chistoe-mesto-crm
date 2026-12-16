import 'package:flutter/material.dart';
import '../finance.dart' show formatRubles;
import 'dashboard_glass.dart';

class DashboardStatCard extends StatelessWidget {
  const DashboardStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.surfaceColor,
    required this.borderColor,
    required this.mainTextColor,
    required this.mutedTextColor,
    this.accentColor,
    this.amount,
    this.subtitle,
    this.onTap,
  });

  final String title;
  final String value;
  final double? amount;
  final IconData icon;
  final Color surfaceColor;
  final Color borderColor;
  final Color mainTextColor;
  final Color mutedTextColor;
  final Color? accentColor;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(14);
    Widget number(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          color: mainTextColor,
          fontSize: 20,
          height: 1.1,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    return DashboardGlass(
      surface: surfaceColor,
      border: borderColor,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          hoverColor: accent.withValues(alpha: .06),
          highlightColor: accent.withValues(alpha: .12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(icon, size: 14, color: accent),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: mutedTextColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      Icon(
                        Icons.arrow_outward,
                        size: 15,
                        color: mutedTextColor,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (amount case final sum?
                    when sum.isFinite && !dashboardReduceMotion(context))
                  Semantics(
                    label: value,
                    child: ExcludeSemantics(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: sum),
                        duration: const Duration(milliseconds: 620),
                        curve: Curves.easeOutCubic,
                        builder: (context, amount, _) =>
                            number(formatRubles(amount)),
                      ),
                    ),
                  )
                else
                  number(value),
                if (subtitle != null) ...[
                  const SizedBox(height: 7),
                  Text(
                    subtitle!,
                    style: TextStyle(color: mutedTextColor, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
