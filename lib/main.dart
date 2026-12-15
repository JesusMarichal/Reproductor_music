import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'controllers/home_controller.dart';
import 'controllers/download_controller.dart';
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
import 'widgets/mini_player.dart';
import 'widgets/profile_avatar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // El reproductor y su servicio Android deben existir antes de construir
  // cualquier vista que pueda solicitar AudioService().
  await AudioService.initForNotifications();

  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('theme_key');
  final savedAccent = prefs.getString('accent_key');
  final hasSeenIntro = prefs.getBool('has_seen_intro_v1') ?? false;

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeController(
        initialKey: savedTheme,
        initialAccentKey: savedAccent,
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
        ChangeNotifierProvider(
          lazy: false,
          create: (ctx) => DownloadController(
            onSaved: ctx.read<HomeController>().refreshDownloadedSongs,
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (ctx) =>
              PlaylistController(homeController: ctx.read<HomeController>()),
        ),
        ChangeNotifierProvider(create: (_) => ProfileController()..load()),
      ],
      child: MaterialApp(
        title: 'Kiss Music',
        debugShowCheckedModeBanner: false,
        theme: theme,
        routes: {'/discovery': (_) => const SpotifyDiscoveryView()},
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
  bool _discoverOnInternet = false;
  int _searchKey = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _tab == AppTab.songs
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/kiss_lips.png', width: 34, height: 28),
                  const SizedBox(width: AppSpacing.sm),
                  Text(_tab.title),
                ],
              )
            : Text(_tab.title),
        actions: [
          IconButton(
            onPressed: _showOnlineUsers,
            tooltip: 'Usuarios en línea',
            icon: const Icon(Icons.person_rounded, color: Color(0xFF44F08E)),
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
      body: IndexedStack(
        index: _tab.index,
        children: [
          HomeView(onDiscover: _openDiscovery),
          SearchView(
            key: ValueKey(_searchKey),
            initialOnCloud: _discoverOnInternet,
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
            onSelected: (i) => setState(() => _tab = AppTab.values[i]),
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
        title: const Text('Usuarios en línea: 14'),
        content: const Text(
          'Aquí podrás conocer qué escuchan los usuarios. Próximamente...',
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

  void _openDiscovery() => setState(() {
    _discoverOnInternet = true;
    _searchKey++;
    _tab = AppTab.search;
  });
}
