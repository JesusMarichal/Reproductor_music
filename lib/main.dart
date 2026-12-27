import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'controllers/home_controller.dart';
import 'controllers/download_controller.dart';
import 'controllers/lyrics_controller.dart';
import 'controllers/playlist_controller.dart';
import 'controllers/profile_controller.dart';
import 'controllers/theme_controller.dart';
import 'services/audio_service.dart';
import 'theme/app_theme.dart';
import 'views/favorites_view.dart';
import 'views/downloads_view.dart';
import 'views/home_view.dart';
import 'views/playlists_view.dart';
import 'views/profile_view.dart';
import 'views/search_view.dart';
import 'views/splash_view.dart';
import 'views/spotify_discovery_view.dart';
import 'widgets/app_nav_bar.dart';
import 'widgets/download_activity_icon.dart';
import 'widgets/mochy_motion.dart';
import 'widgets/mini_player.dart';
import 'widgets/profile_avatar.dart';
import 'widgets/required_update_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // El reproductor y su servicio Android deben existir antes de construir
  // cualquier vista que pueda solicitar AudioService().
  await AudioService.initForNotifications();

  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('theme_key');
  final savedAccent = prefs.getString('accent_key');
  final savedPlayerStyle = prefs.getString('player_style_key');
  final savedFlagshipBg = prefs.getString('flagship_bg_style_key');
  final savedIpodTheme = prefs.getString('ipod_theme_key');
  final savedBedsideTint = prefs.getString('bedside_tint_key');
  final savedBedsideClock = prefs.getString('bedside_clock_face_key');
  final savedDiscLabel = prefs.getString('disc_label_mode_key');
  final savedPosterViz = prefs.getBool('poster_visualizer_key');
  final savedVideoFit = prefs.getBool('video_whole_fit_key');
  final savedBedsideTurned = prefs.getBool('bedside_tiles_turned_key');
  final hasSeenIntro = prefs.getBool('has_seen_intro_v1') ?? false;

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeController(
        initialKey: savedTheme,
        initialAccentKey: savedAccent,
        initialPlayerStyleKey: savedPlayerStyle,
        initialFlagshipBgKey: savedFlagshipBg,
        initialIpodThemeKey: savedIpodTheme,
        initialBedsideTintKey: savedBedsideTint,
        initialBedsideClockKey: savedBedsideClock,
        initialDiscLabelKey: savedDiscLabel,
        initialPosterVisualizer: savedPosterViz,
        initialVideoWholeFit: savedVideoFit,
        initialBedsideTurned: savedBedsideTurned,
      ),
      child: KissMusicApp(hasSeenIntro: hasSeenIntro),
    ),
  );

  // El permiso necesita una Activity visible; el servicio ya está registrado.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _ensureNotificationPermission();
  });
}

/// Solicita el permiso de notificaciones en Android 13+. En el resto de
/// plataformas la llamada es inocua.
Future<void> _ensureNotificationPermission() async {
  try {
    final status = await Permission.notification.status;
    if (status.isDenied || status.isRestricted) {
      await Permission.notification.request();
    }
  } catch (e) {
    debugPrint('Permiso de notificaciones no disponible: $e');
  }
}

class KissMusicApp extends StatelessWidget {
  const KissMusicApp({super.key, required this.hasSeenIntro});

  final bool hasSeenIntro;

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>().theme;

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => HomeController()),
        ChangeNotifierProvider(create: (_) => LyricsController()),
        ChangeNotifierProvider(
          lazy: false,
          create: (ctx) => DownloadController(
            onSaved: ctx.read<HomeController>().refreshDownloadedSongs,
          )..init(),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (ctx) =>
              PlaylistController(homeController: ctx.read<HomeController>())
                ..init(),
        ),
        ChangeNotifierProvider(create: (_) => ProfileController()..load()),
      ],
      child: MaterialApp(
        title: 'Kiss Music',
        debugShowCheckedModeBanner: false,
        theme: theme,
        routes: {'/discovery': (_) => const SpotifyDiscoveryView()},
        builder: (context, child) =>
            RequiredUpdateGate(child: child ?? const SizedBox.shrink()),
        home: SplashView(showIntro: !hasSeenIntro),
      ),
    );
  }
}

/// Destinos de la app. El botón central de la barra no es un destino: abre el
/// perfil, desde donde se llega a los ajustes.
enum AppTab {
  songs(Icons.library_music_outlined, Icons.library_music, 'Canciones', 'KISS'),
  search(
    Icons.search_rounded,
    Icons.search_rounded,
    'Descubrir',
    'Descubrir Canciones',
  ),
  playlists(
    Icons.queue_music_outlined,
    Icons.queue_music,
    'Listas',
    'Tus listas',
  ),
  favorites(Icons.favorite_border, Icons.favorite, 'Favoritos', 'Favoritos');

  const AppTab(this.icon, this.selectedIcon, this.label, this.title);

  final IconData icon;
  final IconData selectedIcon;

  /// Etiqueta de accesibilidad en la barra.
  final String label;

  /// Título mostrado en la barra superior.
  final String title;
}

/// Contenedor principal: barra superior, contenido, mini reproductor y barra
/// de navegación.
///
/// El mini reproductor vive aquí y no dentro de cada vista, de modo que sigue
/// visible al cambiar de pestaña y sólo existe una instancia.
class ReproductorHome extends StatefulWidget {
  const ReproductorHome({super.key});

  @override
  State<ReproductorHome> createState() => _ReproductorHomeState();
}

class _ReproductorHomeState extends State<ReproductorHome> {
  AppTab _tab = AppTab.songs;
  final PageController _pages = PageController();
  bool _discoverOnInternet = true;
  int _searchKey = 0;
  final Random _random = Random();
  late final ValueNotifier<int> _simulatedOnlineUsers = ValueNotifier(
    _random.nextInt(20) + 1,
  );
  Timer? _onlineUsersTimer;

  @override
  void initState() {
    super.initState();
    _onlineUsersTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      final current = _simulatedOnlineUsers.value;
      _simulatedOnlineUsers.value = ((current + _random.nextInt(19)) % 20) + 1;
    });
  }

  @override
  void dispose() {
    _onlineUsersTimer?.cancel();
    _simulatedOnlineUsers.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _tab == AppTab.songs || _tab == AppTab.search
          ? null
          : AppBar(
              title: Text(_tab.title),
              actions: [
                IconButton(
                  onPressed: _showOnlineUsers,
                  tooltip: 'Usuarios en línea',
                  icon: const Icon(
                    Icons.person_rounded,
                    color: Color(0xFF44F08E),
                  ),
                ),
                Consumer<DownloadController>(
                  builder: (context, downloads, _) => IconButton(
                    onPressed: _openDownloads,
                    icon: downloads.hasActiveDownloads
                        ? DownloadActivityIcon(color: context.colors.primary)
                        : const Icon(Icons.download_rounded),
                    tooltip: downloads.hasActiveDownloads
                        ? 'Descargando música'
                        : 'Descargas',
                  ),
                ),
              ],
            ),
      body: PageView(
        controller: _pages,
        onPageChanged: (index) => setState(() => _tab = AppTab.values[index]),
        children: [
          HomeView(
            onDiscover: _openDiscovery,
            onProfile: _openProfile,
            onDownloads: _openDownloads,
          ),
          SearchView(
            key: ValueKey(_searchKey),
            initialOnCloud: _discoverOnInternet,
            internetSearchEnabled: true,
            onSwipePastLibrary: () => _selectTab(AppTab.songs.index),
            onSwipePastInternet: () => _selectTab(AppTab.playlists.index),
            onProfile: _openProfile,
            onDownloads: _openDownloads,
          ),
          const PlaylistsView(),
          const FavoritesView(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: MiniPlayer(),
          ),
          AppNavBar(
            currentIndex: _tab.index,
            onSelected: _selectTab,
            items: [
              for (final tab in AppTab.values)
                NavItem(
                  icon: tab.icon,
                  selectedIcon: tab.selectedIcon,
                  label: tab.label,
                ),
            ],
            centerTooltip: 'Tu perfil',
            // Mismo tamaño que el botón y sin aro: la foto llena el círculo.
            centerChild: const ProfileAvatar(size: 60),
            onCenterPressed: _openProfile,
          ),
        ],
      ),
    );
  }

  void _openProfile() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ProfileView()));
  }

  void _openDownloads() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DownloadsView()));
  }

  void _showOnlineUsers() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Usuarios en línea'),
        content: ValueListenableBuilder<int>(
          valueListenable: _simulatedOnlineUsers,
          builder: (context, count, _) => Text(
            '$count usuarios en Linea\n\n'
            'Aquí podrás conocer qué escuchan los usuarios. Próximamente...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  void _selectTab(int index) {
    if (index == _tab.index) return;
    setState(() => _tab = AppTab.values[index]);
    _pages.animateToPage(
      index,
      duration: MochyMotion.page,
      curve: MochyMotion.settle,
    );
  }

  void _openDiscovery() {
    setState(() {
      _discoverOnInternet = true;
      _searchKey++;
    });
    _selectTab(AppTab.search.index);
  }
}
