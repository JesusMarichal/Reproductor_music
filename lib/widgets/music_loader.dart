import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Indicador discreto para las pantallas que esperan contenido.
class MusicLoader extends StatelessWidget {
  const MusicLoader({
    super.key,
    this.label = 'Leyendo tu biblioteca…',
    this.size = 52,
  });

  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: colors.primary,
            backgroundColor: colors.border,
          ),
        ),
        if (label != null) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            label!,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall?.copyWith(
              color: colors.textTertiary,
            ),
          ),
        ],
      ],
    );
  }
}
