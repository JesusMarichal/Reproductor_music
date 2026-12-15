import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reproductor_music/theme/app_theme.dart';
import 'package:reproductor_music/widgets/required_update_gate.dart';

const _channel = MethodChannel('de.ffuf.in_app_update/methods');

Map<String, Object?> _playResponse(
  int availability, {
  bool immediate = false,
}) => {
  'updateAvailability': availability,
  'immediateAllowed': immediate,
  'flexibleAllowed': false,
  'availableVersionCode': 3,
  'installStatus': 0,
  'packageName': 'com.example.reproductor_music',
  'clientVersionStalenessDays': 0,
  'updatePriority': 0,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  Future<void> onAndroid(Future<void> Function() testBody) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await testBody();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pumpGate(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppPalettes.midnight),
        home: const RequiredUpdateGate(
          child: Scaffold(body: Text('Contenido de la app')),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'permite entrar cuando Play no ofrece una actualización',
    (tester) => onAndroid(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            if (call.method == 'checkForUpdate') return _playResponse(1);
            return null;
          });

      await pumpGate(tester);

      expect(find.text('Contenido de la app'), findsOneWidget);
      expect(find.text('Actualización necesaria'), findsNothing);
    }),
  );

  testWidgets(
    'bloquea la app cuando Play ofrece una nueva versión',
    (tester) => onAndroid(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            if (call.method == 'checkForUpdate') return _playResponse(2);
            return null;
          });

      await pumpGate(tester);

      expect(find.text('Contenido de la app'), findsNothing);
      expect(find.text('Actualización necesaria'), findsOneWidget);
      expect(find.text('Abrir Google Play'), findsOneWidget);
    }),
  );

  testWidgets(
    'una cancelación mantiene bloqueada la app',
    (tester) => onAndroid(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            if (call.method == 'checkForUpdate') {
              return _playResponse(2, immediate: true);
            }
            if (call.method == 'performImmediateUpdate') {
              throw PlatformException(code: 'USER_DENIED_UPDATE');
            }
            return null;
          });

      await pumpGate(tester);
      await tester.pump();

      expect(find.text('Contenido de la app'), findsNothing);
      expect(find.text('Actualización necesaria'), findsOneWidget);
      expect(find.text('Actualizar ahora'), findsOneWidget);
    }),
  );
}
