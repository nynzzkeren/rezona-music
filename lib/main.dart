import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/repositories/anime_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/key_vault_repository.dart';
import 'data/services/active_playback_manager.dart';
import 'data/services/animelovers_api_service.dart';
import 'data/services/global_chat_service.dart';
import 'data/services/offline_download_service.dart';
import 'data/services/system_pip_island_service.dart';
import 'data/services/watch_party_service.dart';
import 'ui/core/theme/liquid_glass_theme.dart';
import 'ui/core/widgets/dynamic_island_floating_player.dart';
import 'ui/core/widgets/liquid_glass_widgets.dart';
import 'ui/features/auth/views/auth_gate_screen.dart';
import 'ui/features/chat/views/global_chat_sheet.dart';
import 'ui/features/history/views/history_screen.dart';
import 'ui/features/home/views/home_screen.dart';
import 'ui/features/library/views/library_screen.dart';
import 'ui/features/player/views/anime_player_screen.dart';
import 'ui/features/profile/views/profile_screen.dart';
import 'ui/features/schedule/views/schedule_screen.dart';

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
  final globalChatService = GlobalChatService();

  await Future.wait([
    animeRepo.initLocalState(),
    keyVault.init(),
    authRepo.init(),
    downloadService.init(),
    pipIslandService.init(),
    globalChatService.init(),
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
      globalChatService: globalChatService,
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
    required this.globalChatService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;
  final GlobalChatService globalChatService;
  final ActivePlaybackManager playbackManager;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AetherAni',
      debugShowCheckedModeBanner: false,
      theme: buildLiquidGlassTheme(),
      home: ListenableBuilder(
        listenable: authRepo,
        builder: (context, _) {
          if (!authRepo.gatePassed) {
            return AuthGateScreen(authRepo: authRepo, keyVault: keyVault);
          }
          return AetherAniRootShell(
            animeRepo: animeRepo,
            keyVault: keyVault,
            authRepo: authRepo,
            downloadService: downloadService,
            watchPartyService: watchPartyService,
            pipIslandService: pipIslandService,
            globalChatService: globalChatService,
            playbackManager: playbackManager,
          );
        },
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
    required this.globalChatService,
    required this.playbackManager,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;
  final GlobalChatService globalChatService;
  final ActivePlaybackManager playbackManager;

  @override
  State<AetherAniRootShell> createState() => _AetherAniRootShellState();
}

class _AetherAniRootShellState extends State<AetherAniRootShell> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _innerNavKey = GlobalKey<NavigatorState>();
  final ValueNotifier<int> _tabNotifier = ValueNotifier<int>(0);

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
    return ListenableBuilder(
      listenable: Listenable.merge([_tabNotifier, widget.authRepo, widget.globalChatService]),
      builder: (context, _) {
        final tabIndex = _tabNotifier.value;
        final navItems = [
          const LiquidGlassNavItem(label: 'Home', icon: Icons.home_rounded),
          const LiquidGlassNavItem(label: 'Jadwal', icon: Icons.calendar_month_rounded),
          const LiquidGlassNavItem(label: 'History', icon: Icons.access_time_rounded),
          const LiquidGlassNavItem(label: 'Koleksi', icon: Icons.video_library_rounded),
          LiquidGlassNavItem(
            label: 'Profil',
            icon: Icons.person_rounded,
            avatarFilePath: widget.authRepo.avatarPath,
          ),
        ];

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
                      globalChatService: widget.globalChatService,
                      onOpenScheduleTab: () => _tabNotifier.value = 1,
                      onOpenHistoryTab: () => _tabNotifier.value = 2,
                      onOpenProfileTab: () => _tabNotifier.value = 4,
                    ),
                    ScheduleScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                      globalChatService: widget.globalChatService,
                    ),
                    HistoryScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                      globalChatService: widget.globalChatService,
                    ),
                    LibraryScreen(
                      animeRepo: widget.animeRepo,
                      keyVault: widget.keyVault,
                      authRepo: widget.authRepo,
                      playbackManager: widget.playbackManager,
                      downloadService: widget.downloadService,
                      watchPartyService: widget.watchPartyService,
                      globalChatService: widget.globalChatService,
                    ),
                    ProfileScreen(
                      authRepo: widget.authRepo,
                      keyVault: widget.keyVault,
                      animeRepo: widget.animeRepo,
                      pipIslandService: widget.pipIslandService,
                      globalChatService: widget.globalChatService,
                    ),
                  ],
                ),

                // Floating Liquid Glass Global Chat Button positioned right ABOVE the Profile Tab!
                Positioned(
                  right: 18,
                  bottom: 94,
                  child: SafeArea(
                    top: false,
                    child: _FloatingGlobalChatButton(
                      unreadCount: widget.globalChatService.unreadCount,
                      onTap: () => showGlobalChatBottomSheet(
                        context: context,
                        globalChatService: widget.globalChatService,
                        authRepo: widget.authRepo,
                        animeRepo: widget.animeRepo,
                        keyVault: widget.keyVault,
                      ),
                    ),
                  ),
                ),

                // 5-Tab Sliding Liquid Glass Bottom Navbar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: SlidingGlassLensBottomNav(
                      items: navItems,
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
        if (widget.playbackManager.isFullWatchOpen) {
          widget.playbackManager.minimizeToFloatingWindow();
          return;
        }
        final innerNav = _innerNavKey.currentState;
        if (innerNav != null && innerNav.canPop()) {
          innerNav.pop();
          return;
        }
        if (_tabNotifier.value != 0) {
          _tabNotifier.value = 0;
          return;
        }
        SystemNavigator.pop();
      },
      child: Stack(
        children: [
          Navigator(
            key: _innerNavKey,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => _buildTabsScaffold(),
            ),
          ),

          // In-app Draggable & Resizable ±10s Floating Video Window
          DraggableFloatingVideoWindow(playbackManager: widget.playbackManager),

          // Full Watch Screen Overlay (+ Live Episode Comments)
          AnimePlayerOverlay(
            playbackManager: widget.playbackManager,
            animeRepo: widget.animeRepo,
            keyVault: widget.keyVault,
            downloadService: widget.downloadService,
            watchPartyService: widget.watchPartyService,
            pipIslandService: widget.pipIslandService,
            globalChatService: widget.globalChatService,
            authRepo: widget.authRepo,
          ),
        ],
      ),
    );
  }
}

/// Sleek Frosted Liquid Glass Global Chat Button hovering right ABOVE the Profile Tab!
class _FloatingGlobalChatButton extends StatelessWidget {
  const _FloatingGlobalChatButton({
    required this.unreadCount,
    required this.onTap,
  });

  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.32),
                      const Color(0xFF38BDF8).withValues(alpha: 0.24),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.65),
                    width: 1.35,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                    BoxShadow(
                      color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.25),
                      blurRadius: 14,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.forum_rounded,
                  color: LiquidGlassColors.pureWhite,
                  size: 24,
                ),
              ),
            ),
          ),
          if (unreadCount > 0)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Text(
                  unreadCount > 99 ? '99+' : '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
