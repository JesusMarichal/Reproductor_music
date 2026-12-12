import 'package:flutter/material.dart';

/// Flecha que baja hacia una bandeja mientras hay una descarga en curso.
class DownloadActivityIcon extends StatefulWidget {
  const DownloadActivityIcon({super.key, required this.color});

  final Color color;

  @override
  State<DownloadActivityIcon> createState() => _DownloadActivityIconState();
}

class _DownloadActivityIconState extends State<DownloadActivityIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat();

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 26,
    child: AnimatedBuilder(
      animation: _motion,
      builder: (context, _) => Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, -5 + 8 * _motion.value),
            child: Opacity(
              opacity: 1 - 0.7 * _motion.value,
              child: Icon(
                Icons.arrow_downward_rounded,
                size: 21,
                color: widget.color,
              ),
            ),
          ),
          Positioned(
            bottom: 3,
            child: Container(
              width: 16,
              height: 2,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
