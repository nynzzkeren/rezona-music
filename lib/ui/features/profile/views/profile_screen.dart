import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/global_chat_service.dart';
import '../../../../data/services/rewarded_ad_service.dart';
import '../../../../data/services/system_pip_island_service.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../chat/views/global_chat_sheet.dart';

/// Upgraded Liquid Glass Profile Screen:
/// - Custom Gallery Profile Photo (supports JPG/PNG/GIF)
/// - Custom Animated GIF / Image Banner that SEAMLESSLY MELTS & BLEEDS its living colors into the Profile UI!
/// - Global Chat button at the top of Profile
/// - Email/Password & Google Sign-In + Frosted Key Pass
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.authRepo,
    required this.keyVault,
    required this.animeRepo,
    required this.pipIslandService,
    required this.globalChatService,
  });

  final AuthRepository authRepo;
  final KeyVaultRepository keyVault;
  final AnimeRepository animeRepo;
  final SystemPipIslandService pipIslandService;
  final GlobalChatService globalChatService;

  Future<void> _watchAdAndClaim(
    BuildContext context, {
    required int adCount,
    required int rewardKeys,
  }) async {
    final ok = await RewardedAdService.showRewardedAds(
      context: context,
      adCount: adCount,
      rewardKeys: rewardKeys,
    );
    if (!ok || !context.mounted) return;

    if (adCount == 1) {
      await keyVault.claimSingleAdReward();
    } else {
      await keyVault.claimDoubleAdReward();
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          '+$rewardKeys Key ditambahkan ke Key Pass kamu.',
          style: const TextStyle(color: LiquidGlassColors.pureWhite, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        authRepo,
        keyVault,
        animeRepo,
        pipIslandService,
        globalChatService,
      ]),
      builder: (context, _) {
        final user = authRepo.user;
        final bannerPath = authRepo.bannerPath;
        final avatarPath = authRepo.avatarPath;
        final c1 = authRepo.bannerPrimaryColor;
        final c2 = authRepo.bannerSecondaryColor;

        final levelStats = authRepo.computeLevelStats(
          watchedCount: animeRepo.history.length,
          unlockedCount: keyVault.unlockedCount,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            // =================================================================
            // 1. AMBIENT GIF / COLOR BLEED LAYER (Fuses Banner into Entire UI!)
            // =================================================================
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    c2.withValues(alpha: 0.55),
                    c1.withValues(alpha: 0.36),
                    c1.withValues(alpha: 0.12),
                    LiquidGlassColors.obsidianBlack,
                  ],
                  stops: const [0.0, 0.32, 0.65, 1.0],
                ),
              ),
            ),

            // Softly blurred living ambient echo of the animated GIF behind the glass cards!
            if (bannerPath != null)
              Positioned(
                top: 0,
                left: -30,
                right: -30,
                height: 520,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0.34,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 46, sigmaY: 46),
                      child: Image.file(
                        File(bannerPath),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),

            // =================================================================
            // 2. SCROLLABLE PROFILE CONTENT WITH SEAMLESS MELTING GIF HEADER
            // =================================================================
            ListView(
              padding: const EdgeInsets.only(bottom: 126),
              children: [
                // Top Banner Stage (250px) + Overlapping Avatar + Top Global Chat & Edit Banner Pills
                SizedBox(
                  height: 292,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Crisp Animated GIF / Image Banner melting seamlessly at the bottom via ShaderMask!
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 238,
                        child: ShaderMask(
                          shaderCallback: (rect) {
                            return const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white,
                                Colors.white,
                                Color(0x88FFFFFF),
                                Colors.transparent,
                              ],
                              stops: [0.0, 0.48, 0.78, 1.0],
                            ).createShader(rect);
                          },
                          blendMode: BlendMode.dstIn,
                          child: bannerPath != null
                              ? Image.file(
                                  File(bannerPath),
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                )
                              : Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        c2,
                                        c1,
                                        const Color(0xFF0A1224),
                                      ],
                                    ),
                                  ),
                                ),
                        ),
                      ),

                      // Top Action Bar OVER Banner: Global Chat Button (di atasnya Profile!) + Ganti Banner GIF
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Row(
                            children: [
                              // Global Chat Liquid Glass Pill at Top of Profile!
                              LiquidGlassPill(
                                isActive: true,
                                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                                onTap: () => showGlobalChatBottomSheet(
                                  context: context,
                                  globalChatService: globalChatService,
                                  authRepo: authRepo,
                                  animeRepo: animeRepo,
                                  keyVault: keyVault,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.forum_rounded,
                                      size: 16,
                                      color: LiquidGlassColors.cyanPrism,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Global Chat',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (globalChatService.unreadCount > 0) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: LiquidGlassColors.roseAlert,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          '${globalChatService.unreadCount}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const Spacer(),

                              // Pick Banner / Animated GIF Button
                              LiquidGlassPill(
                                isActive: true,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                onTap: () async {
                                  final ok = await authRepo.pickBannerFromGallery();
                                  if (!ok || !context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: LiquidGlassColors.slateSurface,
                                      content: Text(
                                        authRepo.isBannerGif
                                            ? 'Banner GIF aktif & warna otomatis menyatu dengan UI!'
                                            : 'Banner profil diperbarui & warna menyatu dengan UI!',
                                        style: const TextStyle(
                                          color: LiquidGlassColors.emeraldBonus,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.gif_box_rounded, size: 17, color: Colors.white),
                                    const SizedBox(width: 5),
                                    Text(
                                      bannerPath == null ? 'Pasang Banner / GIF' : 'Ganti GIF',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Overlapping Gallery Avatar + Name + Level Badge
                      Positioned(
                        left: 18,
                        right: 18,
                        bottom: 0,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Tappable Circular Avatar (opens Gallery!)
                            GestureDetector(
                              onTap: () async {
                                final ok = await authRepo.pickAvatarFromGallery();
                                if (!ok || !context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: LiquidGlassColors.slateSurface,
                                    content: Text(
                                      'Foto profil berhasil diganti dari Galeri!',
                                      style: TextStyle(
                                        color: LiquidGlassColors.emeraldBonus,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              child: Stack(
                                children: [
                                  Container(
                                    width: 88,
                                    height: 88,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(colors: [c1, c2]),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        width: 2.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: c1.withValues(alpha: 0.45),
                                          blurRadius: 20,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: avatarPath != null
                                          ? Image.file(
                                              File(avatarPath),
                                              fit: BoxFit.cover,
                                              gaplessPlayback: true,
                                            )
                                          : Center(
                                              child: Text(
                                                authRepo.effectiveInitials,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 30,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: LiquidGlassColors.pureWhite,
                                        border: Border.all(color: Colors.black, width: 1.5),
                                      ),
                                      child: const Icon(
                                        Icons.photo_library_rounded,
                                        size: 14,
                                        color: LiquidGlassColors.obsidianBlack,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),

                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GestureDetector(
                                      onTap: () => _showEditNameDialog(
                                        context,
                                        authRepo.effectiveDisplayName,
                                      ),
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              authRepo.effectiveDisplayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: LiquidGlassColors.pureWhite,
                                                fontSize: 21,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          const Icon(
                                            Icons.edit_outlined,
                                            size: 15,
                                            color: LiquidGlassColors.pearlWhite,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c1.withValues(alpha: 0.35),
                                            borderRadius: BorderRadius.circular(99),
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.38),
                                            ),
                                          ),
                                          child: Text(
                                            'Lvl. ${levelStats.level} · ${levelStats.currentExp}/${levelStats.maxExp} EXP',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (authRepo.isBannerGif) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.18),
                                              borderRadius: BorderRadius.circular(99),
                                            ),
                                            child: const Text(
                                              'GIF',
                                              style: TextStyle(
                                                color: LiquidGlassColors.cyanPrism,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            if (user != null)
                              IconButton(
                                onPressed: () => authRepo.signOut(),
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  color: LiquidGlassColors.pearlWhite,
                                  size: 20,
                                ),
                                tooltip: 'Keluar Akun',
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Quick Media Customize Row (Ganti Foto Galeri / Ganti Banner GIF)
                      LiquidGlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.all(14),
                        tintColor: c1,
                        child: Row(
                          children: [
                            Expanded(
                              child: LiquidGlassPill(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                onTap: () => authRepo.pickAvatarFromGallery(),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.account_circle_outlined, size: 17, color: Colors.white),
                                    SizedBox(width: 6),
                                    Text(
                                      'Foto Galeri',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: LiquidGlassPill(
                                isActive: authRepo.hasCustomBanner,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                onTap: () => authRepo.pickBannerFromGallery(),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.gif_box_outlined, size: 17, color: Colors.white),
                                    SizedBox(width: 6),
                                    Text(
                                      'Banner / GIF',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (authRepo.hasCustomBanner) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Reset Banner',
                                onPressed: () => authRepo.clearBanner(),
                                icon: const Icon(
                                  Icons.restart_alt_rounded,
                                  color: LiquidGlassColors.softSilver,
                                  size: 19,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Stats Strip (Ditonton, Bookmark, Ep Terbuka)
                      LiquidGlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                        tintColor: c1,
                        child: Row(
                          children: [
                            _MiniProfileStat(label: 'Ditonton', value: '${animeRepo.history.length}'),
                            _MiniProfileStat(label: 'Subscribed', value: '${animeRepo.bookmarks.length}'),
                            _MiniProfileStat(label: 'Ep Terbuka', value: '${keyVault.unlockedCount}'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Sign-In Card if still Guest
                      if (user == null) ...[
                        _GuestAuthCard(
                          tintColor: c1,
                          onOpenEmailAuth: () => showAuthBottomSheet(context: context, authRepo: authRepo),
                          onGoogleSignIn: () => _showGooglePickerSheet(context),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Frosted Liquid Glass Key Pass (Tinted dynamically by Banner GIF color!)
                      _BannerTintedKeyPassCard(
                        keys: keyVault.keys,
                        bonusEpisodes: keyVault.totalBonusEpisodes,
                        activeSeriesCount: keyVault.activeBonusSeriesCount,
                        unlockedCount: keyVault.unlockedCount,
                        bannerTint: c1,
                      ),
                      const SizedBox(height: 16),

                      // Key Refill Tiles (1 Iklan = 5 Key, 2 Iklan = 7 Key)
                      Row(
                        children: [
                          Expanded(
                            child: _KeyRefillTile(
                              adLabel: '1 Iklan',
                              keyAmount: '+5',
                              sublabel: 'Hingga 20 Ep',
                              accent: LiquidGlassColors.pearlWhite,
                              tintColor: c1,
                              onTap: () => _watchAdAndClaim(
                                context,
                                adCount: 1,
                                rewardKeys: KeyVaultRepository.rewardOneAdKeys,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _KeyRefillTile(
                              adLabel: '2 Iklan · Combo',
                              keyAmount: '+7',
                              sublabel: 'Hingga 28 Ep',
                              accent: LiquidGlassColors.amberKey,
                              tintColor: c1,
                              onTap: () => _watchAdAndClaim(
                                context,
                                adCount: 2,
                                rewardKeys: KeyVaultRepository.rewardTwoAdsKeys,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Settings & Info Card
                      LiquidGlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        tintColor: c1,
                        child: Column(
                          children: [
                            _ProfileMenuRow(
                              icon: Icons.verified_user_outlined,
                              title: 'Akun',
                              trailing: user == null
                                  ? 'Tamu (Tap Masuk)'
                                  : '${user.email} (${user.provider})',
                              onTap: user == null
                                  ? () => showAuthBottomSheet(context: context, authRepo: authRepo)
                                  : null,
                            ),
                            Divider(height: 1, color: Colors.white.withValues(alpha: 0.10), indent: 52),
                            const _ProfileMenuRow(
                              icon: Icons.auto_awesome_outlined,
                              title: 'Aturan Bonus Key',
                              trailing: '1 Key → +3 Ep (1 Anime)',
                            ),
                            Divider(height: 1, color: Colors.white.withValues(alpha: 0.10), indent: 52),
                            _ProfileMenuRow(
                              icon: Icons.picture_in_picture_alt_rounded,
                              title: 'Dynamic Island Luar APK',
                              trailing: pipIslandService.hasOverlayPermission
                                  ? 'Aktif'
                                  : 'Tap Aktifkan Izin',
                              onTap: () => pipIslandService.requestOverlayPermission(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _showEditNameDialog(BuildContext context, String currentName) {
    final ctrl = TextEditingController(text: currentName);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LiquidGlassColors.slateSurface,
        title: const Text('Ubah Nama Profil', style: TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: 'Nama panggilan kamu'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          TextButton(
            onPressed: () {
              authRepo.updateDisplayName(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _showGooglePickerSheet(BuildContext context) {
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LiquidGlassColors.deepSapphire,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(22, 20, 22, MediaQuery.of(ctx).viewInsets.bottom + 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.g_mobiledata_rounded, color: Colors.white, size: 32),
                SizedBox(width: 8),
                Text(
                  'Masuk dengan Google',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Sinkronkan profil, foto galeri, banner GIF, & Key Pass kamu.',
              style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Nama Lengkap Google',
                hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'nama@gmail.com',
                hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () async {
                  final mail = emailCtrl.text.trim();
                  if (!mail.contains('@')) return;
                  await authRepo.signInWithGoogle(
                    googleEmail: mail,
                    googleName: nameCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: LiquidGlassColors.pureWhite,
                  foregroundColor: LiquidGlassColors.obsidianBlack,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: const Text('Lanjutkan dengan Google', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showAuthBottomSheet({
  required BuildContext context,
  required AuthRepository authRepo,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _EmailAuthModal(authRepo: authRepo),
  );
}

class _EmailAuthModal extends StatefulWidget {
  const _EmailAuthModal({required this.authRepo});

  final AuthRepository authRepo;

  @override
  State<_EmailAuthModal> createState() => _EmailAuthModalState();
}

class _EmailAuthModalState extends State<_EmailAuthModal> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isRegister = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final err = await widget.authRepo.signInWithEmail(
      email: _emailCtrl.text,
      password: _passCtrl.text,
      displayName: _nameCtrl.text,
      isRegister: _isRegister,
    );
    if (!mounted) return;
    if (err != null) {
      setState(() => _error = err);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          color: const Color(0xF00B0E16),
          padding: EdgeInsets.fromLTRB(22, 16, 22, MediaQuery.of(context).viewInsets.bottom + 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _isRegister ? 'Buat Akun Baru' : 'Masuk dengan Email',
                style: const TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              if (_isRegister) ...[
                _AuthInput(controller: _nameCtrl, hint: 'Nama panggilan'),
                const SizedBox(height: 10),
              ],
              _AuthInput(
                controller: _emailCtrl,
                hint: 'Alamat Email',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 10),
              _AuthInput(
                controller: _passCtrl,
                hint: 'Password (min. 6 karakter)',
                obscure: true,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: Color(0xFFFF7A7A), fontSize: 12.5)),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: LiquidGlassColors.pureWhite,
                    foregroundColor: LiquidGlassColors.obsidianBlack,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                  ),
                  child: Text(
                    _isRegister ? 'Daftar Sekarang' : 'Masuk',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => setState(() {
                  _isRegister = !_isRegister;
                  _error = null;
                }),
                child: Text(
                  _isRegister ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
                  style: const TextStyle(color: LiquidGlassColors.softSilver, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthInput extends StatelessWidget {
  const _AuthInput({
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 13.5),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
      ),
    );
  }
}

class _GuestAuthCard extends StatelessWidget {
  const _GuestAuthCard({
    required this.tintColor,
    required this.onOpenEmailAuth,
    required this.onGoogleSignIn,
  });

  final Color tintColor;
  final VoidCallback onOpenEmailAuth;
  final VoidCallback onGoogleSignIn;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      tintColor: tintColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hubungkan Akun Kamu',
            style: TextStyle(
              color: LiquidGlassColors.pureWhite,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            'Simpan profil, foto galeri, banner GIF & Key Pass secara permanen.',
            style: TextStyle(color: LiquidGlassColors.pearlWhite, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: onGoogleSignIn,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                    label: const Text('Google', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: LiquidGlassColors.pureWhite,
                      foregroundColor: LiquidGlassColors.obsidianBlack,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: onOpenEmailAuth,
                    icon: const Icon(Icons.mail_outline_rounded, size: 17),
                    label: const Text('Email', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LiquidGlassColors.pureWhite,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniProfileStat extends StatelessWidget {
  const _MiniProfileStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: LiquidGlassColors.pureWhite,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: LiquidGlassColors.pearlWhite, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _BannerTintedKeyPassCard extends StatelessWidget {
  const _BannerTintedKeyPassCard({
    required this.keys,
    required this.bonusEpisodes,
    required this.activeSeriesCount,
    required this.unlockedCount,
    required this.bannerTint,
  });

  final int keys;
  final int bonusEpisodes;
  final int activeSeriesCount;
  final int unlockedCount;
  final Color bannerTint;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.all(20),
      tintColor: bannerTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Access Key Pass',
                style: TextStyle(
                  color: LiquidGlassColors.pearlWhite,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$unlockedCount Ep Terbuka',
                  style: const TextStyle(
                    color: LiquidGlassColors.pureWhite,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$keys',
                style: const TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  'Key',
                  style: TextStyle(
                    color: LiquidGlassColors.amberKey,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    bonusEpisodes > 0
                        ? '$bonusEpisodes Bonus ($activeSeriesCount Anime)'
                        : 'Bonus +3 Ep / Anime',
                    style: TextStyle(
                      color: bonusEpisodes > 0
                          ? LiquidGlassColors.emeraldBonus
                          : LiquidGlassColors.pearlWhite,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: List.generate(3, (idx) {
                      final active = idx < bonusEpisodes;
                      return Container(
                        width: 24,
                        height: 6,
                        margin: EdgeInsets.only(left: idx == 0 ? 0 : 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: active
                              ? LiquidGlassColors.emeraldBonus
                              : Colors.white.withValues(alpha: 0.18),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeyRefillTile extends StatelessWidget {
  const _KeyRefillTile({
    required this.adLabel,
    required this.keyAmount,
    required this.sublabel,
    required this.accent,
    required this.tintColor,
    required this.onTap,
  });

  final String adLabel;
  final String keyAmount;
  final String sublabel;
  final Color accent;
  final Color tintColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(15),
      tintColor: tintColor,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            adLabel,
            style: const TextStyle(
              color: LiquidGlassColors.pearlWhite,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                keyAmount,
                style: TextStyle(
                  color: accent,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              const Text(
                'Key',
                style: TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Text(
            sublabel,
            style: const TextStyle(color: LiquidGlassColors.pearlWhite, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Text(
              'Tonton Iklan',
              style: TextStyle(
                color: LiquidGlassColors.pureWhite,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    required this.icon,
    required this.title,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: LiquidGlassColors.pearlWhite, size: 20),
      title: Text(
        title,
        style: const TextStyle(
          color: LiquidGlassColors.pureWhite,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Text(
        trailing,
        style: const TextStyle(
          color: LiquidGlassColors.pearlWhite,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
