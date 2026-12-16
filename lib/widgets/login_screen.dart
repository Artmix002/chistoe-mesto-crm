import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth_service.dart';
import 'dashboard_background.dart';
import 'dashboard_glass.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.users,
    required this.loading,
    required this.error,
    required this.onLogin,
    required this.onRetry,
    required this.onConfigureServer,
    this.initialUserId,
    this.background = DashboardBackground.prism,
  });

  final List<CrmUser> users;
  final bool loading;
  final String? error;
  final String? initialUserId;
  final DashboardBackground background;
  final Future<void> Function(String userId, String pin) onLogin;
  final VoidCallback onRetry;
  final VoidCallback onConfigureServer;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _keyboardFocus = FocusNode(debugLabel: 'CRM PIN');
  String? _selectedUserId;
  String _pin = '';
  bool _submitting = false;
  bool? _showKeypad;

  @override
  void initState() {
    super.initState();
    _selectedUserId = widget.initialUserId;
    _ensureSelection();
  }

  List<CrmUser> get _orderedUsers {
    const order = ['Дмитрий', 'Артём', 'Егор'];
    int rank(CrmUser user) {
      final index = order.indexOf(user.name);
      return index < 0 ? order.length : index;
    }

    return [...widget.users]..sort((a, b) {
      final comparison = rank(a).compareTo(rank(b));
      return comparison != 0 ? comparison : a.name.compareTo(b.name);
    });
  }

  void _ensureSelection() {
    if (widget.users.any((user) => user.id == _selectedUserId)) return;
    _selectedUserId = widget.users.isEmpty ? null : widget.users.first.id;
  }

  @override
  void didUpdateWidget(covariant LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = _selectedUserId;
    _ensureSelection();
    if (previous != _selectedUserId) _pin = '';
  }

  void _digit(String digit) {
    if (widget.loading ||
        _submitting ||
        _selectedUserId == null ||
        _pin.length == 4) {
      return;
    }
    setState(() => _pin += digit);
    if (_pin.length == 4) _submit();
  }

  void _erase() {
    if (_submitting || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _select(String id) {
    if (!_submitting && id != _selectedUserId) {
      setState(() {
        _selectedUserId = id;
        _pin = '';
      });
    }
    _keyboardFocus.requestFocus();
  }

  Future<void> _submit() async {
    final id = _selectedUserId;
    if (id == null || _submitting || _pin.length != 4) return;
    setState(() => _submitting = true);
    try {
      await widget.onLogin(id, _pin);
    } finally {
      if (mounted) {
        setState(() {
          _pin = '';
          _submitting = false;
        });
        _keyboardFocus.requestFocus();
      }
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || widget.loading || _selectedUserId == null) {
      return KeyEventResult.ignored;
    }
    final character = event.character;
    if (character != null && RegExp(r'^[0-9]$').hasMatch(character)) {
      _digit(character);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _erase();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (_pin.length == 4) _submit();
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _keyboardFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF5F3F0) : const Color(0xFF20232D);
    final muted = dark ? const Color(0xFFBDC5D1) : const Color(0xFF555F70);
    final accent = dark ? const Color(0xFFFFB77E) : const Color(0xFFAD5318);
    final surface = dark ? const Color(0xFF202633) : const Color(0xFFF4F4F7);
    final rim = dark ? const Color(0xFF657083) : const Color(0xFFCDD3DF);
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          DashboardAmbientBackdrop(background: widget.background),
          const _LoginFlowLight(),
          SafeArea(
            child: Focus(
              focusNode: _keyboardFocus,
              autofocus: true,
              onKeyEvent: _onKey,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 600;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: compact ? 24 : 40,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: math.max(
                          0,
                          constraints.maxHeight - (compact ? 48 : 80),
                        ),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 450),
                          child: _LoginEntrance(
                            child: DashboardGlass(
                              surface: surface,
                              border: rim,
                              cornerRadius: 30,
                              padding: EdgeInsets.all(compact ? 22 : 32),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(17),
                                        child: Image.asset(
                                          'assets/logo.png',
                                          width: 58,
                                          height: 58,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Чистое место',
                                              style: TextStyle(
                                                color: ink,
                                                fontSize: 24,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -.7,
                                              ),
                                            ),
                                            Text(
                                              'Рабочее пространство CRM',
                                              style: TextStyle(
                                                color: muted,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 27),
                                  if (widget.loading) ...[
                                    const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Проверяем доступ…',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: muted),
                                    ),
                                  ] else if (widget.users.isEmpty) ...[
                                    Text(
                                      'Нет связи с CRM-сервером',
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      widget.error ??
                                          'Не удалось загрузить профили.',
                                      style: TextStyle(color: muted),
                                    ),
                                    const SizedBox(height: 16),
                                    FilledButton(
                                      onPressed: widget.onRetry,
                                      child: const Text(
                                        'Повторить подключение',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: widget.onConfigureServer,
                                      child: const Text(
                                        'Изменить адрес сервера',
                                      ),
                                    ),
                                  ] else ...[
                                    Text(
                                      'Вход в CRM',
                                      style: TextStyle(
                                        color: ink,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -.9,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      'Выберите профиль и введите 4 цифры PIN.',
                                      style: TextStyle(
                                        color: muted,
                                        height: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (final user in _orderedUsers)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: _ProfileTile(
                                              user: user,
                                              selected:
                                                  user.id == _selectedUserId,
                                              ink: ink,
                                              muted: muted,
                                              accent: accent,
                                              rim: rim,
                                              onTap: () => _select(user.id),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Semantics(
                                      label:
                                          'Введено цифр PIN: ${_pin.length} из 4',
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: List.generate(4, (index) {
                                          final filled = index < _pin.length;
                                          return AnimatedContainer(
                                            duration:
                                                dashboardReduceMotion(context)
                                                ? Duration.zero
                                                : const Duration(
                                                    milliseconds: 220,
                                                  ),
                                            curve: Curves.easeOutBack,
                                            width: 38,
                                            height: 38,
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                              color: filled
                                                  ? accent.withValues(
                                                      alpha: .23,
                                                    )
                                                  : ink.withValues(alpha: .045),
                                              border: Border.all(
                                                color: filled
                                                    ? accent
                                                    : rim.withValues(
                                                        alpha: .75,
                                                      ),
                                              ),
                                            ),
                                            child: AnimatedScale(
                                              duration:
                                                  dashboardReduceMotion(context)
                                                  ? Duration.zero
                                                  : const Duration(
                                                      milliseconds: 220,
                                                    ),
                                              scale: filled ? 1 : .1,
                                              child: Center(
                                                child: Container(
                                                  width: 10,
                                                  height: 10,
                                                  decoration: BoxDecoration(
                                                    color: accent,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ),
                                    ),
                                    const SizedBox(height: 9),
                                    Text(
                                      _submitting
                                          ? 'Проверяем PIN…'
                                          : 'Введите PIN с клавиатуры',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                    if (widget.error != null) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        widget.error!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFFE77980),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    if (_submitting) ...[
                                      const SizedBox(height: 12),
                                      const Center(
                                        child: SizedBox.square(
                                          dimension: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      ),
                                    ],
                                    TextButton.icon(
                                      onPressed: () {
                                        setState(
                                          () => _showKeypad =
                                              !(_showKeypad ?? compact),
                                        );
                                        _keyboardFocus.requestFocus();
                                      },
                                      icon: const Icon(
                                        Icons.dialpad_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        (_showKeypad ?? compact)
                                            ? 'Скрыть цифровую панель'
                                            : 'Цифровая панель',
                                      ),
                                    ),
                                    if (_showKeypad ?? compact)
                                      _Keypad(
                                        ink: ink,
                                        rim: rim,
                                        disabled: _submitting,
                                        onDigit: (digit) {
                                          _digit(digit);
                                          _keyboardFocus.requestFocus();
                                        },
                                        onErase: () {
                                          _erase();
                                          _keyboardFocus.requestFocus();
                                        },
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.user,
    required this.selected,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.rim,
    required this.onTap,
  });
  final CrmUser user;
  final bool selected;
  final Color ink, muted, accent, rim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final words = user.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials = words.take(2).map((word) => word[0].toUpperCase()).join();
    return Semantics(
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: dashboardReduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected
                  ? accent.withValues(alpha: .12)
                  : ink.withValues(alpha: .035),
              border: Border.all(
                color: selected
                    ? accent.withValues(alpha: .8)
                    : rim.withValues(alpha: .55),
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: selected
                      ? accent.withValues(alpha: .24)
                      : rim.withValues(alpha: .35),
                  foregroundColor: selected ? accent : ink,
                  child: Text(
                    initials,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: selected ? 1 : 0,
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: accent,
                    size: 21,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.ink,
    required this.rim,
    required this.disabled,
    required this.onDigit,
    required this.onErase,
  });
  final Color ink, rim;
  final bool disabled;
  final ValueChanged<String> onDigit;
  final VoidCallback onErase;
  @override
  Widget build(BuildContext context) {
    const keys = [
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '',
      '0',
      'erase',
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 7,
      crossAxisSpacing: 7,
      childAspectRatio: 2.8,
      children: [
        for (final key in keys)
          if (key.isEmpty)
            const SizedBox.shrink()
          else
            Material(
              color: ink.withValues(alpha: .055),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: rim.withValues(alpha: .45)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: disabled
                    ? null
                    : key == 'erase'
                    ? onErase
                    : () => onDigit(key),
                child: Center(
                  child: key == 'erase'
                      ? Icon(Icons.backspace_outlined, color: ink, size: 20)
                      : Text(
                          key,
                          style: TextStyle(
                            color: ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ),
      ],
    );
  }
}

class _LoginEntrance extends StatelessWidget {
  const _LoginEntrance({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => dashboardReduceMotion(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          child: child,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 16 * (1 - value)),
              child: child,
            ),
          ),
        );
}

class _LoginFlowLight extends StatefulWidget {
  const _LoginFlowLight();
  @override
  State<_LoginFlowLight> createState() => _LoginFlowLightState();
}

class _LoginFlowLightState extends State<_LoginFlowLight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (dashboardReduceMotion(context)) {
      _flow.stop();
    } else if (!_flow.isAnimating) {
      _flow.repeat();
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _FlowPainter(
          _flow,
          Theme.of(context).brightness == Brightness.dark,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(this.flow, this.dark) : super(repaint: flow);
  final Animation<double> flow;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final phase = flow.value * math.pi * 2;
    final radius = size.shortestSide * .46;
    if (radius <= 0) return;
    for (final entry in [
      (
        Offset(
          size.width * (.22 + .08 * math.sin(phase)),
          size.height * (.32 + .1 * math.cos(phase)),
        ),
        const Color(0xFF679CEB),
      ),
      (
        Offset(
          size.width * (.75 + .08 * math.cos(phase)),
          size.height * (.65 + .1 * math.sin(phase)),
        ),
        const Color(0xFF58BAAB),
      ),
      (
        Offset(size.width * (.72 + .08 * math.sin(phase)), size.height * .18),
        const Color(0xFFCE8B76),
      ),
    ]) {
      final color = entry.$2.withValues(alpha: dark ? .15 : .10);
      canvas.drawCircle(
        entry.$1,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: entry.$1, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlowPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.flow != flow;
}
