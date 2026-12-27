import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:reproductor_music/controllers/download_controller.dart';
import 'package:reproductor_music/theme/app_theme.dart';
import 'package:reproductor_music/views/downloads_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('usa el servidor fijo aunque haya una URL anterior guardada', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'kiss_panel_url_v1': 'https://kiss.77-113-73-21.sslip.io',
    });
    final controller = DownloadController(onSaved: () async {});

    await controller.init();
    expect(controller.baseUrl, 'https://kiss.18-188-63-125.sslip.io');
    expect(
      (await SharedPreferences.getInstance()).getString('kiss_panel_url_v1'),
      isNull,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(AppPalettes.midnight),
          home: const DownloadsView(),
        ),
      ),
    );

    expect(find.text('Descargas'), findsOneWidget);
    expect(find.byTooltip('Actualizar descargas'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Configurar'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
