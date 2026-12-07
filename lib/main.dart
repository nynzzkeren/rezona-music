import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/repositories/anime_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/key_vault_repository.dart';
import 'data/services/animelovers_api_service.dart';
import 'ui/core/theme/liquid_glass_theme.dart';
import 'ui/core/widgets/liquid_glass_widgets.dart';
import 'ui/features/explore/views/explore_screen.dart';
import 'ui/features/home/views/home_screen.dart';
import 'ui/features/library/views/library_screen.dart';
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

  await Future.wait([
    animeRepo.initLocalState(),
    keyVault.init(),
    authRepo.init(),
  ]);

  runApp(
    AetherAniApp(
      animeRepo: animeRepo,
      keyVault: keyVault,
      authRepo: authRepo,
    ),
  );
}

class AetherAniApp extends StatelessWidget {
  const AetherAniApp({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.authRepo,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;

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
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;

  @override
  State<AetherAniRootShell> createState() => _AetherAniRootShellState();
}

class _AetherAniRootShellState extends State<AetherAniRootShell> {
  int _tabIndex = 0;

  static const _navItems = [
    LiquidGlassNavItem(label: 'Home', icon: Icons.home_rounded),
    LiquidGlassNavItem(label: 'Jelajah', icon: Icons.search_rounded),
    LiquidGlassNavItem(label: 'Koleksi', icon: Icons.bookmarks_rounded),
    LiquidGlassNavItem(label: 'Profil', icon: Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: LiquidGlassAmbientBackdrop(
        child: Stack(
          children: [
            IndexedStack(
              index: _tabIndex,
              children: [
                HomeScreen(
                  animeRepo: widget.animeRepo,
                  keyVault: widget.keyVault,
                  onOpenVaultTab: () => setState(() => _tabIndex = 3),
                ),
                ExploreScreen(
                  animeRepo: widget.animeRepo,
                  keyVault: widget.keyVault,
                ),
                LibraryScreen(
                  animeRepo: widget.animeRepo,
                  keyVault: widget.keyVault,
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
                  currentIndex: _tabIndex,
                  onSelect: (idx) => setState(() => _tabIndex = idx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
