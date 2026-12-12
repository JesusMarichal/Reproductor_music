import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../theme/app_theme.dart';

/// Presentación que se muestra una sola vez, después de la pantalla de inicio.
class IntroView extends StatefulWidget {
  const IntroView({super.key});

  @override
  State<IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends State<IntroView> {
  bool _opening = false;

  Future<void> _continue() async {
    if (_opening) return;
    setState(() => _opening = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_intro_v1', true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const ReproductorHome()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: SizedBox(
            height: math.max(constraints.maxHeight, 680.0),
            width: screen.width,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/intro_woman.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x33000000),
                        Color(0x22000000),
                        Color(0xCC000000),
                        Colors.black,
                      ],
                      stops: [0, 0.3, 0.65, 1],
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 34),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/kiss_lips.png',
                              width: 36,
                              height: 30,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            const Text(
                              'KISS',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2,
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        const Text(
                          'Tu música, a tu manera.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            height: 1.08,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        const Text(
                          'KISS es un reproductor gratuito creado para darte '
                          'la mejor experiencia al escuchar tus canciones.',
                          style: TextStyle(
                            color: Color(0xFFE8E8E8),
                            fontSize: 16,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        const Text(
                          'Próximamente podrás conectar con personas que '
                          'escuchan la misma música que tú y compartir lo que te gusta.',
                          style: TextStyle(
                            color: Color(0xFFBCBCBC),
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: _opening ? null : _continue,
                            child: const Text('Empezar a escuchar'),
                          ),
                        ),
                      ],
                    ),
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
