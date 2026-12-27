import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor_music/widgets/mochy_moods.dart';
import 'package:reproductor_music/widgets/mochy_motion.dart';

void main() {
  testWidgets('el explorador muestra estados y entrega la búsqueda elegida', (
    tester,
  ) async {
    MoodChoice? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MochyMoods(onSelected: (mood) => selected = mood)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Estados de ánimo y momentos'), findsOneWidget);
    expect(find.text('Chill'), findsOneWidget);
    await tester.tap(find.text('Chill'));
    expect(selected?.query, 'chill');
  });

  testWidgets('la entrada respeta la preferencia de reducir animaciones', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: MochyReveal(animate: true, child: Text('Sección')),
          ),
        ),
      ),
    );

    final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(opacity.opacity, 1);
    expect(find.text('Sección'), findsOneWidget);
  });
}
