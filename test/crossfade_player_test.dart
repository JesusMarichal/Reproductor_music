import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor_music/services/crossfade_player.dart';

void main() {
  group('curvas de mezcla (potencia constante)', () {
    test('extremos: la saliente va de 1 a 0 y la entrante de 0 a 1', () {
      expect(crossfadeOutGain(0), closeTo(1, 1e-9));
      expect(crossfadeOutGain(1), closeTo(0, 1e-9));
      expect(crossfadeInGain(0), closeTo(0, 1e-9));
      expect(crossfadeInGain(1), closeTo(1, 1e-9));
    });

    test('la suma de cuadrados se mantiene en 1 durante toda la mezcla', () {
      for (var i = 0; i <= 100; i++) {
        final p = i / 100;
        final out = crossfadeOutGain(p);
        final inc = crossfadeInGain(p);
        expect(out * out + inc * inc, closeTo(1, 1e-9));
      }
    });

    test('en el punto medio ambas ganancias son iguales (raíz de 0.5)', () {
      expect(crossfadeOutGain(0.5), closeTo(0.70710678, 1e-6));
      expect(crossfadeInGain(0.5), closeTo(0.70710678, 1e-6));
    });

    test('progreso fuera de rango se satura', () {
      expect(crossfadeOutGain(-1), closeTo(1, 1e-9));
      expect(crossfadeInGain(2), closeTo(1, 1e-9));
    });
  });

  group('FixedShuffleOrder', () {
    test('insert(0, n) tras clear usa el orden deseado', () {
      final order = FixedShuffleOrder([2, 0, 3, 1]);
      order.clear();
      order.insert(0, 4);
      expect(order.indices, [2, 0, 3, 1]);

      // shuffle() no debe alterar el orden copiado del reproductor activo.
      order.shuffle(initialIndex: 0);
      expect(order.indices, [2, 0, 3, 1]);
    });

    test('removeRange ajusta los índices restantes', () {
      final order = FixedShuffleOrder([2, 0, 3, 1]);
      order.clear();
      order.insert(0, 4);
      order.removeRange(1, 3);
      expect(order.indices, [0, 1]);
    });
  });
}
