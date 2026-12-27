import 'dart:async';

import 'package:flutter/material.dart';

/// Curvas y duraciones compartidas por Home, Buscar y la navegación.
abstract final class MochyMotion {
  static const page = Duration(milliseconds: 400);
  static const header = Duration(milliseconds: 380);
  static const morph = Duration(milliseconds: 400);
  static const tap = Duration(milliseconds: 180);
  static const reveal = Duration(milliseconds: 460);
  static const Curve settle = Cubic(0.22, 0.7, 0.14, 1);
  static const Curve revealCurve = Cubic(0.2, 0.72, 0.16, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;
}

/// Aparece una sola vez aunque la fila salga del área visible y se reconstruya.
class MochyReveal extends StatefulWidget {
  const MochyReveal({
    super.key,
    required this.child,
    required this.animate,
    this.order = 0,
  });

  final Widget child;
  final bool animate;
  final int order;

  @override
  State<MochyReveal> createState() => _MochyRevealState();
}

class _MochyRevealState extends State<MochyReveal>
    with SingleTickerProviderStateMixin {
  Timer? _startTimer;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MochyMotion.reveal,
    value: widget.animate ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _startTimer = Timer(
        Duration(milliseconds: widget.order.clamp(0, 8) * 55),
        () {
          if (mounted) _controller.forward();
        },
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MochyMotion.reduced(context)) {
      _startTimer?.cancel();
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final value = MochyMotion.revealCurve.transform(_controller.value);
      return Opacity(
        opacity: value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: child,
        ),
      );
    },
  );
}

/// Feedback de presión con una escala corta que vuelve al soltar el dedo.
class MochyPress extends StatefulWidget {
  const MochyPress({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<MochyPress> createState() => _MochyPressState();
}

class _MochyPressState extends State<MochyPress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => _pressed = true),
    onTapUp: (_) => setState(() => _pressed = false),
    onTapCancel: () => setState(() => _pressed = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _pressed && !MochyMotion.reduced(context) ? 0.965 : 1,
      duration: MochyMotion.tap,
      curve: MochyMotion.settle,
      child: widget.child,
    ),
  );
}
