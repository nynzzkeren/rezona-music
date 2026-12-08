import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/repositories/anime_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/key_vault_repository.dart';
import 'data/services/active_playback_manager.dart';
import 'data/services/animelovers_api_service.dart';
import 'data/services/offline_download_service.dart';
import 'data/services/system_pip_island_service.dart';
import 'data/services/watch_party_service.dart';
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
  final watchPartyService = WatchPartyService();
  final pipIslandService = SystemPipIslandService();

  await Future.wait([
    animeRepo.initLocalState(),
    keyVault.init(),
    authRepo.init(),
    downloadService.init(),
    pipIslandService.init(),
  ]);

  final playbackManager = ActivePlaybackManager(
    animeRepo: animeRepo,
    downloadService: downloadService,
    watchPartyService: watchPartyService,
    pipIslandService: pipIslandService,
  );

  runApp(
    AetherAniApp(
      animeRepo: animeRepo,
      keyVault: keyVault,
      authRepo: authRepo,
      downloadService: downloadService,
      watchPartyService: watchPartyService,
      pipIslandService: pipIslandService,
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
    required this.watchPartyService,
    required this.pipIslandService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;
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
        watchPartyService: watchPartyService,
        pipIslandService: pipIslandService,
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
    required this.watchPartyService,
    required this.pipIslandService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;
  final ActivePlaybackManager playbackManager;

  @override
  State<AetherAniRootShell> createState() => _AetherAniRootShellState();
}

class _AetherAniRootShellState extends State<AetherAniRootShell> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _innerNavKey = GlobalKey<NavigatorState>();
  final ValueNotifier<int> _tabNotifier = ValueNotifier<int>(0);

  static const _navItems = [
    LiquidGlassNavItem(label: 'Home', icon: Icons.home_rounded),
    LiquidGlassNavItem(label: 'Jelajah', icon: Icons.search_rounded),
    LiquidGlassNavItem(label: 'Koleksi', icon: Icons.bookmarks_rounded),
    LiquidGlassNavItem(label: 'Profil', icon: Icons.person_rounded),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabNotifier.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.pipIslandService.refreshOverlayPermission();
    } else if (state == AppLifecycleState.paused) {
      widget.playbackManager.pauseForOutsideOverlayHandoff();
    }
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
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                      onOpenVaultTab: () => _tabNotifier.value = 3,
                    ),
                    ExploreScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                    ),
                    LibraryScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                    ),
                    ProfileScreen(
                      authRepo: widget.authRepo,
                      keyVault: widget.keyVault,
                      animeRepo: widget.animeRepo,
                      pipIslandService: widget.pipIslandService,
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
        // 1. If Full Watch Screen is open -> minimize to in-app floating video window!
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
          // Nested Navigator holds Tabs + Detail Screens
          Navigator(
            key: _innerNavKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => _buildTabsScaffold(),
            ),
          ),

          // In-app corner Draggable 16:9 Mini-Video Window (when browsing Home inside APK)
          // Note: Top Dynamic Island is intentionally NOT rendered inside the APK —
          // it appears OUTSIDE the APK via Native Android DynamicIslandOverlayService when exiting!
          DraggableFloatingVideoWindow(playbackManager: widget.playbackManager),

          // Full YouTube-Style Watch Screen Overlay (also handles clean System PiP rendering)
          AnimePlayerOverlay(
            playbackManager: widget.playbackManager,
            animeRepo: widget.animeRepo,
            keyVault: widget.keyVault,
            downloadService: widget.downloadService,
            watchPartyService: widget.watchPartyService,
            pipIslandService: widget.pipIslandService,
            authRepo: widget.authRepo,
          ),
        ],
      ),
    );
  }
}
