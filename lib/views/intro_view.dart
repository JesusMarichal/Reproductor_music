import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/profile_controller.dart';
import '../main.dart';
import '../theme/app_theme.dart';

/// Presentación y creación del perfil local, solo en el primer inicio.
class IntroView extends StatefulWidget {
  const IntroView({super.key});

  @override
  State<IntroView> createState() => _IntroViewState();
}

class _IntroViewState extends State<IntroView>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  late final AnimationController _backgroundController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat(reverse: true);
  XFile? _photo;
  bool _showProfileForm = false;
  bool _opening = false;

  @override
  void dispose() {
    _backgroundController.dispose();
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 85,
      );
      if (!mounted || photo == null) return;
      setState(() => _photo = photo);
    } catch (error) {
      debugPrint('No se pudo elegir la foto de perfil: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la galería')),
      );
    }
  }

  Future<void> _continue() async {
    if (_opening || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _opening = true);

    try {
      final profile = context.read<ProfileController>();
      if (!profile.loaded) await profile.load();
      await profile.setName(
        [_firstName.text.trim(), _lastName.text.trim()].join(' '),
      );

      final photo = _photo;
      if (photo != null) {
        // El selector devuelve un archivo temporal; guardamos una copia
        // permanente antes de registrar su ruta en el perfil.
        final directory = await getApplicationDocumentsDirectory();
        final destination = File(
          '${directory.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        await File(photo.path).copy(destination.path);
        await profile.setAvatarPath(destination.path);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_seen_intro_v1', true);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const ReproductorHome()),
      );
    } catch (error) {
      debugPrint('No se pudo guardar el perfil inicial: $error');
      if (!mounted) return;
      setState(() => _opening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar tu perfil. Inténtalo de nuevo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Un desplazamiento y acercamiento lentos dan vida al fondo.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedBuilder(
              animation: _backgroundController,
              builder: (context, child) {
                final progress = Curves.easeInOutSine.transform(
                  _backgroundController.value,
                );
                return Transform.translate(
                  offset: Offset(0, -12 * progress),
                  child: Transform.scale(
                    scale: 1.04 + 0.05 * progress,
                    alignment: Alignment.topCenter,
                    child: child,
                  ),
                );
              },
              child: Image.asset(
                'assets/intro_woman.jpg',
                width: screenWidth,
                fit: BoxFit.fitWidth,
                alignment: Alignment.topCenter,
                cacheWidth:
                    (screenWidth * MediaQuery.devicePixelRatioOf(context))
                        .round(),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x33000000),
                    Color(0x55000000),
                    Color(0xE6000000),
                    Colors.black,
                  ],
                  stops: [0, 0.34, 0.60, 0.85],
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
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
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 450),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.06),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: _showProfileForm
                                ? _profileStep()
                                : _welcomeStep(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcomeStep() {
    return Column(
      key: const ValueKey('welcome'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tu música, a tu manera.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 32,
            height: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text(
          'KISS es un reproductor gratuito creado para darte '
          'la mejor experiencia al escuchar tus canciones.',
          style: TextStyle(color: Color(0xFFE8E8E8), fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'Próximamente podrás conectar con personas que '
          'escuchan la misma música que tú.',
          style: TextStyle(color: Color(0xFFBCBCBC), fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: AppSpacing.xl),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: () => setState(() => _showProfileForm = true),
            child: const Text('Continuar'),
          ),
        ),
      ],
    );
  }

  Widget _profileStep() {
    return Column(
      key: const ValueKey('profile'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Crea tu perfil',
          style: TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          'Cuéntanos cómo quieres aparecer en KISS.',
          style: TextStyle(color: Color(0xFFE8E8E8), fontSize: 15),
        ),
        const SizedBox(height: AppSpacing.xl),
        _photoSelector(),
        const SizedBox(height: AppSpacing.md),
        Form(
          key: _formKey,
          child: Column(
            children: [
              _nameField(
                controller: _firstName,
                label: 'Nombre',
                action: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.sm),
              _nameField(
                controller: _lastName,
                label: 'Apellido',
                action: TextInputAction.done,
                onSubmitted: (_) => _continue(),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _opening ? null : _continue,
            child: Text(_opening ? 'Guardando...' : 'Empezar a escuchar'),
          ),
        ),
      ],
    );
  }

  Widget _photoSelector() {
    final photo = _photo;
    return InkWell(
      onTap: _opening ? null : _pickPhoto,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF242428),
            ),
            clipBehavior: Clip.antiAlias,
            child: photo == null
                ? const Icon(Icons.person_rounded, color: Colors.white70)
                : Image.file(
                    File(photo.path),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.person_rounded, color: Colors.white70),
                  ),
          ),
          const SizedBox(width: AppSpacing.md),
          const Expanded(
            child: Text(
              'Foto de perfil (opcional)',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
          const Text(
            'Elegir foto',
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _nameField({
    required TextEditingController controller,
    required String label,
    required TextInputAction action,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      textCapitalization: TextCapitalization.words,
      textInputAction: action,
      onFieldSubmitted: onSubmitted,
      maxLength: 40,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        counterText: '',
        filled: true,
        fillColor: const Color(0xD9161618),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: Color(0x55FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: context.colors.primary, width: 1.5),
        ),
      ),
      validator: (value) => value == null || value.trim().isEmpty
          ? 'Escribe tu ${label.toLowerCase()}'
          : null,
    );
  }
}
