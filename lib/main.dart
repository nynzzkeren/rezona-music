import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/repositories/anime_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/key_vault_repository.dart';
import 'data/services/active_playback_manager.dart';
import 'data/services/animelovers_api_service.dart';
import 'data/services/offline_download_service.dart';
import 'ui/core/theme/liquid_glass_theme.dart';
import 'ui/core/widgets/dynamic_island_floating_player.dart';
import 'ui/core/widgets/liquid_glass_widgets.dart';
import 'ui/features/explore/views/explore_screen.dart';
import 'ui/features/home/views/home_screen.dart';
import 'ui/features/library/views/library_screen.dart';
import 'ui/features/player/views/anime_player_screen.dart';
import 'ui/features/profile/views/profile_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: LiquidGlassColors.obsidianBlack,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final apiService = AnimeloversApiService();
  final animeRepo = AnimeRepository(apiService: apiService);
  final keyVault = KeyVaultRepository();
  final authRepo = AuthRepository();
  final downloadService = OfflineDownloadService();
  final playbackManager = ActivePlaybackManager(
    animeRepo: animeRepo,
    downloadService: downloadService,
  );

  await Future.wait([
    animeRepo.initLocalState(),
    keyVault.init(),
    authRepo.init(),
    downloadService.init(),
  ]);

  runApp(
    AetherAniApp(
      animeRepo: animeRepo,
      keyVault: keyVault,
      authRepo: authRepo,
      downloadService: downloadService,
      playbackManager: playbackManager,
    ),
  );
}

class AetherAniApp extends StatelessWidget {
  const AetherAniApp({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.authRepo,
    required this.downloadService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final ActivePlaybackManager playbackManager;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AetherAni',
      debugShowCheckedModeBanner: false,
      theme: buildLiquidGlassTheme(),
      home: AetherAniRootShell(
        animeRepo: animeRepo,
        keyVault: keyVault,
        authRepo: authRepo,
        downloadService: downloadService,
        playbackManager: playbackManager,
      ),
    );
  }
}

class AetherAniRootShell extends StatefulWidget {
  const AetherAniRootShell({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.authRepo,
    required this.downloadService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final ActivePlaybackManager playbackManager;

  @override
  State<AetherAniRootShell> createState() => _AetherAniRootShellState();
}

class _AetherAniRootShellState extends State<AetherAniRootShell> {
  final GlobalKey<NavigatorState> _innerNavKey = GlobalKey<NavigatorState>();
  final ValueNotifier<int> _tabNotifier = ValueNotifier<int>(0);

  static const _navItems = [
    LiquidGlassNavItem(label: 'Home', icon: Icons.home_rounded),
    LiquidGlassNavItem(label: 'Jelajah', icon: Icons.search_rounded),
    LiquidGlassNavItem(label: 'Koleksi', icon: Icons.bookmarks_rounded),
    LiquidGlassNavItem(label: 'Profil', icon: Icons.person_rounded),
  ];

  @override
  void dispose() {
    _tabNotifier.dispose();
    super.dispose();
  }

  Widget _buildTabsScaffold() {
    return ValueListenableBuilder<int>(
      valueListenable: _tabNotifier,
      builder: (context, tabIndex, _) {
        return Scaffold(
          extendBody: true,
          body: LiquidGlassAmbientBackdrop(
            child: Stack(
              children: [
                IndexedStack(
                  index: tabIndex,
                  children: [
                    HomeScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      onOpenVaultTab: () => _tabNotifier.value = 3,
                    ),
                    ExploreScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                    ),
                    LibraryScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                    ),
                    ProfileScreen(
                      authRepo: widget.authRepo,
                      keyVault: widget.keyVault,
                      animeRepo: widget.animeRepo,
                    ),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: SlidingGlassLensBottomNav(
                      items: _navItems,
                      currentIndex: tabIndex,
                      onSelect: (idx) => _tabNotifier.value = idx,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // 1. If Full Watch Screen is open -> minimize to Floating Video Window + Dynamic Island!
        if (widget.playbackManager.isFullWatchOpen) {
          widget.playbackManager.minimizeToFloatingWindow();
          return;
        }
        // 2. If a pushed screen (like AnimeDetailScreen) is open -> pop it
        final innerNav = _innerNavKey.currentState;
        if (innerNav != null && innerNav.canPop()) {
          innerNav.pop();
          return;
        }
        // 3. If not on Home tab -> switch to Home tab
        if (_tabNotifier.value != 0) {
          _tabNotifier.value = 0;
          return;
        }
        // 4. Otherwise exit app cleanly
        SystemNavigator.pop();
      },
      child: Stack(
        children: [
          // Nested Navigator holds Tabs + Detail Screens so Dynamic Island & Floating Video stay on top!
          Navigator(
            key: _innerNavKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => _buildTabsScaffold(),
            ),
          ),

          // Top Dynamic Island Live Video Capsule (tap to toggle Draggable Floating Window)
          DynamicIslandVideoCapsule(playbackManager: widget.playbackManager),

          // Draggable 16:9 Floating Mini-Video Window
          DraggableFloatingVideoWindow(playbackManager: widget.playbackManager),

          // Full YouTube-Style Watch Screen Overlay
          AnimePlayerOverlay(
            playbackManager: widget.playbackManager,
            animeRepo: widget.animeRepo,
            keyVault: widget.keyVault,
            downloadService: widget.downloadService,
          ),
        ],
      ),
    );
  }
}
