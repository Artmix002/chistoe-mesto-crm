import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../finance.dart' show formatRubles;
import '../workspace_models.dart';
import 'dashboard_glass.dart';

class DashboardWorkspace extends StatelessWidget {
  const DashboardWorkspace({
    super.key,
    required this.notes,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onAddNote,
    required this.canEditNotes,
    required this.plan,
    required this.actualRevenue,
    required this.onEditPlan,
    required this.surfaceColor,
    required this.borderColor,
    required this.mainTextColor,
    required this.mutedTextColor,
  });

  final List<StickyNote> notes;
  final ValueChanged<StickyNote> onEditNote;
  final ValueChanged<StickyNote> onDeleteNote;
  final VoidCallback onAddNote;
  final bool canEditNotes;
  final DashboardRevenuePlan? plan;
  final double actualRevenue;
  final VoidCallback onEditPlan;
  final Color surfaceColor;
  final Color borderColor;
  final Color mainTextColor;
  final Color mutedTextColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final target = plan?.target ?? 0;
    final progress = target > 0 ? actualRevenue / target : 0.0;
    final planCard = _panel(
      children: [
        _heading(
          'План выручки',
          IconButton(
            tooltip: plan == null ? 'Поставить план' : 'Изменить',
            onPressed: canEditNotes ? onEditPlan : null,
            icon: Icon(
              plan == null ? Icons.add_rounded : Icons.edit_outlined,
              size: 20,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Semantics(
            label: 'Выполнение плана выручки',
            value: plan == null
                ? 'План не задан'
                : '${(progress * 100).round()}%',
            child: ExcludeSemantics(
              child: SizedBox.square(
                dimension: 108,
                child: Stack(
                  alignment: Alignment.center,
                  fit: StackFit.expand,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: progress.clamp(0, 1).toDouble(),
                      ),
                      duration:
                          MediaQuery.disableAnimationsOf(context) ||
                              MediaQuery.accessibleNavigationOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 720),
                      curve: Curves.easeOutCubic,
                      builder: (context, amount, _) =>
                          CircularProgressIndicator(
                            value: amount,
                            strokeWidth: 7,
                            strokeCap: StrokeCap.round,
                            color: scheme.primary,
                            backgroundColor: scheme.primary.withValues(
                              alpha: .14,
                            ),
                          ),
                    ),
                    if (progress >= 1 && !dashboardReduceMotion(context))
                      IgnorePointer(
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey(plan?.id),
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 1500),
                          builder: (_, t, _) => CustomPaint(
                            painter: _GoalBurst(t, scheme.primary),
                          ),
                        ),
                      ),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            plan == null ? '—' : '${(progress * 100).round()}%',
                            style: TextStyle(
                              color: mainTextColor,
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (plan == null)
          Text(
            'На выбранный период план не задан.',
            style: TextStyle(color: mutedTextColor),
          )
        else ...[
          Text(
            plan!.title,
            style: TextStyle(color: mainTextColor, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '${_date(plan!.from)} — ${_date(plan!.to)}',
            style: TextStyle(color: mutedTextColor, fontSize: 12),
          ),
          const SizedBox(height: 12),
          _amountRow('Факт', actualRevenue),
          const SizedBox(height: 4),
          _amountRow('Цель', target),
          const SizedBox(height: 8),
          Text(
            actualRevenue >= target
                ? 'План выполнен'
                : 'Осталось ${formatRubles(target - actualRevenue)}',
            style: TextStyle(color: mutedTextColor, fontSize: 12),
          ),
        ],
      ],
    );
    final notesCard = _panel(
      children: [
        _heading(
          'Быстрые заметки',
          IconButton.filledTonal(
            tooltip: 'Новая заметка',
            onPressed: !canEditNotes || notes.length >= 8 ? null : onAddNote,
            icon: const Icon(Icons.add_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSize(
          alignment: Alignment.topCenter,
          duration: dashboardReduceMotion(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: AnimatedSwitcher(
            duration: dashboardReduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            child: notes.isEmpty
                ? SizedBox(
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: .035),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: borderColor.withValues(alpha: .6),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(
                              Icons.sticky_note_2_outlined,
                              color: mutedTextColor,
                            ),
                            Expanded(
                              child: Text(
                                'Заметок пока нет',
                                style: TextStyle(color: mutedTextColor),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : Column(
                    key: ValueKey(notes.map((n) => n.id).join('/')),
                    children: [
                      for (final note in notes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _StickyNoteCard(
                            note: note,
                            onTap: canEditNotes ? () => onEditNote(note) : null,
                            onDelete: canEditNotes
                                ? () => onDeleteNote(note)
                                : null,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        return constraints.maxWidth >= 740 * scale
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: planCard),
                    const SizedBox(width: 12),
                    Expanded(flex: 4, child: notesCard),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [planCard, const SizedBox(height: 12), notesCard],
              );
      },
    );
  }

  Widget _amountRow(String label, double value) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: Text(label, style: TextStyle(color: mutedTextColor)),
      ),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatRubles(value),
            style: TextStyle(
              color: mainTextColor,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _heading(String label, Widget action) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: mainTextColor,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -.2,
          ),
        ),
      ),
      action,
    ],
  );

  Widget _panel({required List<Widget> children}) => DashboardGlass(
    padding: const EdgeInsets.fromLTRB(16, 10, 12, 16),
    surface: surfaceColor,
    border: borderColor,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}.${value.month.toString().padLeft(2, '0')}.${value.year}';
}

class _StickyNoteCard extends StatefulWidget {
  const _StickyNoteCard({required this.note, this.onTap, this.onDelete});
  final StickyNote note;
  final VoidCallback? onTap, onDelete;

  @override
  State<_StickyNoteCard> createState() => _StickyNoteCardState();
}

class _StickyNoteCardState extends State<_StickyNoteCard> {
  bool _hovered = false;

  Future<void> _openActions(BuildContext anchorContext) async {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: dashboardReduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) {
        final colors = Theme.of(context).colorScheme;
        return LayoutBuilder(
          builder: (context, constraints) {
            const menuWidth = 188.0;
            const menuHeight = 112.0;
            final left = (anchor.right - menuWidth)
                .clamp(
                  8.0,
                  (constraints.maxWidth - menuWidth - 8).clamp(
                    8.0,
                    double.infinity,
                  ),
                )
                .toDouble();
            final below = anchor.bottom + 4;
            final top = below + menuHeight <= constraints.maxHeight - 8
                ? below
                : (anchor.top - menuHeight - 4)
                      .clamp(8.0, double.infinity)
                      .toDouble();
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  width: menuWidth,
                  child: FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      alignment: Alignment.topRight,
                      scale: Tween(begin: .94, end: 1.0).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                      child: DashboardGlass(
                        surface: colors.surface,
                        border: colors.outlineVariant,
                        cornerRadius: 18,
                        animateHighlights: false,
                        padding: const EdgeInsets.all(6),
                        child: Material(
                          color: Colors.transparent,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onTap != null)
                                _NoteMenuAction(
                                  icon: Icons.edit_outlined,
                                  label: 'Изменить',
                                  onTap: () => Navigator.pop(context, 'edit'),
                                ),
                              if (widget.onDelete != null)
                                _NoteMenuAction(
                                  icon: Icons.delete_outline_rounded,
                                  label: 'Удалить',
                                  destructive: true,
                                  onTap: () => Navigator.pop(context, 'delete'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          child,
    );
    if (!mounted) return;
    if (action == 'edit') widget.onTap?.call();
    if (action == 'delete') widget.onDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(16);
    final date = DateTime.tryParse(
      widget.note.updatedAt ?? widget.note.createdAt,
    )?.toLocal();
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: dashboardReduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.onSurface.withValues(alpha: _hovered ? .09 : .055),
              scheme.onSurface.withValues(alpha: .025),
            ],
          ),
          border: Border.all(
            color: scheme.onSurface.withValues(alpha: _hovered ? .24 : .12),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.notes_rounded,
                        size: 19,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          date == null
                              ? 'Заметка'
                              : MaterialLocalizations.of(
                                  context,
                                ).formatCompactDate(date),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (widget.onTap != null || widget.onDelete != null)
                        Builder(
                          builder: (anchorContext) => IconButton(
                            tooltip: 'Действия с заметкой',
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              size: 20,
                            ),
                            onPressed: () => _openActions(anchorContext),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.note.text,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteMenuAction extends StatelessWidget {
  const _NoteMenuAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = destructive
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          spacing: 10,
          children: [
            Icon(icon, size: 19, color: color),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalBurst extends CustomPainter {
  _GoalBurst(this.t, this.accent);
  final double t;
  final Color accent;
  @override
  void paint(Canvas canvas, Size size) {
    if (t < .36 || t >= 1) return;
    final p = (t - .36) / .64;
    for (var i = 0; i < 18; i++) {
      final a = i * math.pi / 9;
      final r = size.width * (.41 + .24 * Curves.easeOutCubic.transform(p));
      final point = size.center(Offset.zero) + Offset.fromDirection(a, r);
      canvas.drawCircle(
        point,
        i.isEven ? 2 : 1.3,
        Paint()
          ..color = (i % 3 == 0 ? const Color(0xff77dbb7) : accent).withValues(
            alpha: 1 - p,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_GoalBurst old) => old.t != t || old.accent != accent;
}
