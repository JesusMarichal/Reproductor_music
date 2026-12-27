import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor_music/controllers/theme_controller.dart';
import 'package:reproductor_music/models/player_style.dart';
import 'package:reproductor_music/widgets/mixing_note.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PlayerStyle (Mochy Music)', () {
    test('selectorColumns contiene los 9 estilos en 7 columnas', () {
      final flat = PlayerStyle.selectorColumns.expand((c) => c).toList();
      expect(PlayerStyle.selectorColumns.length, 7);
      expect(flat.length, PlayerStyle.values.length);
      expect(flat.toSet(), PlayerStyle.values.toSet());
    });

    test('StyleTones extrae tonos played/remaining consistentes', () {
      final tones = StyleTones.fromSeed(const Color(0xFFE53935));
      expect(tones.ink, const Color(0xFFF1ECEC));
      expect(tones.played.computeLuminance(), greaterThan(tones.remaining.computeLuminance()));
    });

    test('ThemeController persiste playerStyle seleccionado', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = ThemeController(initialPlayerStyleKey: 'IPOD');
      expect(ctrl.playerStyle, PlayerStyle.ipod);

      await ctrl.setPlayerStyle(PlayerStyle.turntable);
      expect(ctrl.playerStyle, PlayerStyle.turntable);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('player_style_key'), 'TURNTABLE');
    });
  });

  group('MixingNote', () {
    testWidgets('se muestra cuando visible es true y se oculta si es false', (
      tester,
    ) async {
      final isMixing = ValueNotifier<bool>(false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MixingNoteBanner(isMixing: isMixing),
          ),
        ),
      );
      final customPaintInNote = find.descendant(
        of: find.byType(MixingNote),
        matching: find.byType(CustomPaint),
      );
      expect(find.byType(MixingNote), findsOneWidget);
      expect(customPaintInNote, findsNothing);

      isMixing.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(customPaintInNote, findsOneWidget);

      isMixing.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(customPaintInNote, findsNothing);
    });
  });
}
