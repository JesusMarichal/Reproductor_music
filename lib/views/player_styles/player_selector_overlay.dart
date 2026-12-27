import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/theme_controller.dart';
import '../../models/player_style.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import 'player_style_renderer.dart';
import 'style_common.dart';

/// Selector visual de estilos del reproductor copiado de `PlayerSelector.kt`
/// de Mochy Music:
/// - Se abre al mantener presionado sobre el reproductor.
/// - Muestra los 7 carriles horizontales de Mochy (`Flagship`, `Tocadiscos`,
///   `Video completo`, `iPod`, `Mesita / Reloj grande`, `Poster`,
///   `Timeline / Escenario de letras`) con variantes verticales apiladas y
///   puntos indicadores a la izquierda y abajo.
/// - Botones "Editar" y "Establecer" debajo de la tarjeta enfocada.
class PlayerSelectorOverlay extends StatefulWidget {
  const PlayerSelectorOverlay({
    super.key,
    required this.song,
    required this.artworkBytes,
    required this.colors,
    required this.initialStyle,
    required this.onClose,
    required this.onSelectStyle,
  });

  final Song song;
  final Uint8List? artworkBytes;
  final ExtractedArtworkColors colors;
  final PlayerStyle initialStyle;
  final VoidCallback onClose;
  final ValueChanged<PlayerStyle> onSelectStyle;

  @override
  State<PlayerSelectorOverlay> createState() => _PlayerSelectorOverlayState();
}

class _PlayerSelectorOverlayState extends State<PlayerSelectorOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  late final PageController _colController;
  late final List<PageController> _rowControllers;
  late int _focusedCol;
  late final List<int> _focusedRows;

  static const _columns = PlayerStyle.selectorColumns;

  @override
  void initState() {
    super.initState();
    _focusedCol = 0;
    _focusedRows = List<int>.filled(_columns.length, 0);
    for (var c = 0; c < _columns.length; c++) {
      final r = _columns[c].indexOf(widget.initialStyle);
      if (r != -1) {
        _focusedCol = c;
        _focusedRows[c] = r;
        break;
      }
    }
    _colController = PageController(
      initialPage: _focusedCol,
      viewportFraction: 0.72,
    );
    _rowControllers = [
      for (var c = 0; c < _columns.length; c++)
        PageController(initialPage: _focusedRows[c], viewportFraction: 0.88),
    ];
  }

  @override
  void dispose() {
    _enter.dispose();
    _colController.dispose();
    for (final rc in _rowControllers) {
      rc.dispose();
    }
    super.dispose();
  }

  PlayerStyle get _focusedStyle {
    final row = _focusedRows[_focusedCol].clamp(
      0,
      _columns[_focusedCol].length - 1,
    );
    return _columns[_focusedCol][row];
  }

  Future<void> _closeWith(PlayerStyle? picked) async {
    await _enter.reverse();
    if (!mounted) return;
    if (picked != null) {
      widget.onSelectStyle(picked);
    } else {
      widget.onClose();
    }
  }

  void _openEditSheet(BuildContext context, PlayerStyle style) {
    final themeCtrl = context.read<ThemeController>();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Consumer<ThemeController>(
        builder: (ctx, ctrl, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Editar ${style.displayName}',
                  style: ctx.texts.titleLarge,
                ),
                const SizedBox(height: 14),
                if (style == PlayerStyle.flagship) ...[
                  Text('Fondo del reproductor', style: ctx.texts.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final bg in FlagshipBackgroundStyle.values)
                        ChoiceChip(
                          label: Text(bg.label),
                          selected: ctrl.flagshipBgStyle == bg,
                          onSelected: (_) => ctrl.setFlagshipBgStyle(bg),
                        ),
                    ],
                  ),
                ] else if (style == PlayerStyle.turntable) ...[
                  Text('Etiqueta del disco', style: ctx.texts.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in DiscLabelMode.values)
                        ChoiceChip(
                          label: Text(mode.label),
                          selected: ctrl.discLabelMode == mode,
                          onSelected: (_) => ctrl.setDiscLabelMode(mode),
                        ),
                    ],
                  ),
                ] else if (style == PlayerStyle.ipod) ...[
                  Text('Color del iPod', style: ctx.texts.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final theme in IpodThemeStyle.values)
                        ChoiceChip(
                          label: Text(theme.label),
                          selected: ctrl.ipodTheme == theme,
                          onSelected: (_) => ctrl.setIpodTheme(theme),
                        ),
                    ],
                  ),
                ] else if (style.isBedside) ...[
                  Text('Tinte nocturno', style: ctx.texts.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tint in BedsideTintStyle.values)
                        ChoiceChip(
                          label: Text(tint.label),
                          selected: ctrl.bedsideTint == tint,
                          onSelected: (_) => ctrl.setBedsideTint(tint),
                        ),
                    ],
                  ),
                  if (style == PlayerStyle.bedsideTiles) ...[
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Orientación horizontal'),
                      value: ctrl.bedsideTilesTurned,
                      onChanged: ctrl.setBedsideTilesTurned,
                    ),
                  ],
                ] else if (style == PlayerStyle.poster) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Visualizador en el póster'),
                    subtitle: const Text(
                      'Barras alrededor de la portada que se mueven con la música.',
                    ),
                    value: ctrl.posterVisualizer,
                    onChanged: ctrl.setPosterVisualizer,
                  ),
                ] else if (style == PlayerStyle.video) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mostrar la portada completa'),
                    subtitle: const Text(
                      'Desactivado, la portada se amplía para llenar la pantalla.',
                    ),
                    value: ctrl.videoWholeFit,
                    onChanged: ctrl.setVideoWholeFit,
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(sheetCtx),
                    child: const Text('Listo'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Asegurar lectura aunque themeCtrl no cambie aquí.
    themeCtrl.playerStyle;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final focused = _focusedStyle;
    final rowCount = _columns[_focusedCol].length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeWith(null);
      },
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic),
        child: Material(
          color: Colors.black,
          child: Stack(
            children: [
              Column(
                children: [
                  SizedBox(height: padding.top + 10),
                  // Cabecera del selector igual a Mochy (`PlayerSelector.kt`).
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: SizedBox(
                      height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Material(
                              color: Colors.white.withValues(alpha: 0.12),
                              shape: const CircleBorder(),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _closeWith(null),
                                child: const SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                    size: 15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Estilos',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  focused.displayName,
                                  key: ValueKey(focused.key),
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.60),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Carrusel de tarjetas (columnas horizontales + variantes verticales).
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PageView.builder(
                          controller: _colController,
                          itemCount: _columns.length,
                          onPageChanged: (c) {
                            HapticFeedback.selectionClick();
                            setState(() => _focusedCol = c);
                          },
                          itemBuilder: (context, colIndex) {
                            final variants = _columns[colIndex];
                            return AnimatedBuilder(
                              animation: _colController,
                              builder: (context, child) {
                                var page = _focusedCol.toDouble();
                                if (_colController.hasClients &&
                                    _colController.position.hasContentDimensions) {
                                  page = _colController.page ?? page;
                                }
                                final dist = (page - colIndex).abs().clamp(
                                  0.0,
                                  1.0,
                                );
                                final scale = 1.0 - 0.08 * dist;
                                return Transform.scale(
                                  scale: scale,
                                  child: child,
                                );
                              },
                              child: variants.length == 1
                                  ? _buildCardShell(
                                      context: context,
                                      colIndex: colIndex,
                                      rowIndex: 0,
                                      style: variants[0],
                                    )
                                  : PageView.builder(
                                      controller: _rowControllers[colIndex],
                                      scrollDirection: Axis.vertical,
                                      itemCount: variants.length,
                                      onPageChanged: (r) {
                                        HapticFeedback.selectionClick();
                                        setState(
                                          () => _focusedRows[colIndex] = r,
                                        );
                                      },
                                      itemBuilder: (context, rowIndex) =>
                                          _buildCardShell(
                                        context: context,
                                        colIndex: colIndex,
                                        rowIndex: rowIndex,
                                        style: variants[rowIndex],
                                      ),
                                    ),
                            );
                          },
                        ),
                        // Puntos verticales de variantes cuando la columna tiene > 1.
                        if (rowCount > 1)
                          Positioned(
                            left: 16,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var r = 0; r < rowCount; r++)
                                  Container(
                                    width: 7,
                                    height: 7,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withValues(
                                        alpha: r == _focusedRows[_focusedCol]
                                            ? 0.92
                                            : 0.32,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Puntos de columna debajo de las tarjetas.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var c = 0; c < _columns.length; c++)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 3.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(
                              alpha: c == _focusedCol ? 1.0 : 0.32,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Botones "Editar" y "Establecer", idénticos a Mochy.
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      30,
                      0,
                      30,
                      padding.bottom + 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SelectorPillButton(
                              label: 'Editar',
                              enabled: focused.editable,
                              dimmed: !focused.editable,
                              onTap: () => _openEditSheet(context, focused),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SelectorPillButton(
                              label: 'Establecer',
                              enabled: true,
                              dimmed: false,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                _closeWith(focused);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardShell({
    required BuildContext context,
    required int colIndex,
    required int rowIndex,
    required PlayerStyle style,
  }) {
    final screen = MediaQuery.sizeOf(context);
    final isFocused =
        colIndex == _focusedCol && _focusedRows[colIndex] == rowIndex;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: GestureDetector(
        onTap: () {
          if (colIndex != _focusedCol) {
            _colController.animateToPage(
              colIndex,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            );
          } else if (_focusedRows[colIndex] != rowIndex) {
            _rowControllers[colIndex].animateToPage(
              rowIndex,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            );
          } else {
            HapticFeedback.mediumImpact();
            _closeWith(style);
          }
        },
        child: Center(
          child: AspectRatio(
            aspectRatio: (screen.width / screen.height).clamp(0.42, 0.72),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: Colors.white.withValues(alpha: isFocused ? 0.28 : 0.14),
                  width: isFocused ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.55),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: screen.width,
                  height: screen.height,
                  child: IgnorePointer(
                    child: PlayerStyleRenderer(
                      style: style,
                      song: widget.song,
                      artworkBytes: widget.artworkBytes,
                      colors: widget.colors,
                      callbacks: PlayerStyleCallbacks(
                        onClose: () {},
                        onOpenQueue: () {},
                        onOpenDetails: () {},
                        onAddToPlaylist: () {},
                        onOpenMoreSheet: () {},
                        onOpenStyleSelector: () {},
                        preview: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectorPillButton extends StatelessWidget {
  const _SelectorPillButton({
    required this.label,
    required this.enabled,
    required this.dimmed,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: dimmed ? 0.06 : 0.15),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          height: 40,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: dimmed ? 0.35 : 1.0),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
