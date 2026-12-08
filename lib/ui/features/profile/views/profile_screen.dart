import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/rewarded_ad_service.dart';
import '../../../../data/services/system_pip_island_service.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';

/// Unified Profile, Account (Email + Google Login), and Frosted Metal Key Pass Screen.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.authRepo,
    required this.keyVault,
    required this.animeRepo,
    required this.pipIslandService,
  });

  final AuthRepository authRepo;
  final KeyVaultRepository keyVault;
  final AnimeRepository animeRepo;
  final SystemPipIslandService pipIslandService;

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
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([authRepo, keyVault, animeRepo, pipIslandService]),
        builder: (context, _) {
          final user = authRepo.user;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 118),
            children: [
              // 1. Account Header Card (Signed-in Profile OR Sign-In CTA)
              if (user != null)
                _SignedInProfileCard(
                  user: user,
                  watchedCount: animeRepo.history.length,
                  bookmarkCount: animeRepo.bookmarks.length,
                  unlockedCount: keyVault.unlockedCount,
                  onEditName: () => _showEditNameDialog(context, user.displayName),
                  onSignOut: () => authRepo.signOut(),
                )
              else
                _GuestAuthCard(
                  onOpenEmailAuth: () => showAuthBottomSheet(context: context, authRepo: authRepo),
                  onGoogleSignIn: () => _showGooglePickerSheet(context),
                ),

              const SizedBox(height: 20),

              // 2. Bespoke Frosted Metal Key Pass (Apple Wallet / Platinum Obsidian Aesthetic)
              _PlatinumKeyPassCard(
                keys: keyVault.keys,
                bonusEpisodes: keyVault.totalBonusEpisodes,
                activeSeriesCount: keyVault.activeBonusSeriesCount,
                unlockedCount: keyVault.unlockedCount,
              ),

              const SizedBox(height: 18),

              // 3. Key Refill Actions (1 Iklan = 5 Key, 2 Iklan = 7 Key)
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 10),
                child: Text(
                  'ISI ULANG KEY',
                  style: TextStyle(
                    color: LiquidGlassColors.smokySilver,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _KeyRefillTile(
                      adLabel: '1 IKLAN',
                      keyAmount: '+5',
                      sublabel: 'Hingga 20 Ep',
                      accent: LiquidGlassColors.pearlWhite,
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
                      adLabel: '2 IKLAN · COMBO',
                      keyAmount: '+7',
                      sublabel: 'Hingga 28 Ep',
                      accent: LiquidGlassColors.amberKey,
                      onTap: () => _watchAdAndClaim(
                        context,
                        adCount: 2,
                        rewardKeys: KeyVaultRepository.rewardTwoAdsKeys,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),

              // 4. Clean Account & App Info List
              LiquidGlassCard(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _ProfileMenuRow(
                      icon: Icons.verified_user_outlined,
                      title: 'Metode Login',
                      trailing: user == null
                          ? 'Tamu (Lokal)'
                          : (user.provider == 'google' ? 'Google Account' : 'Email & Password'),
                      onTap: user == null
                          ? () => showAuthBottomSheet(context: context, authRepo: authRepo)
                          : null,
                    ),
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.08), indent: 52),
                    const _ProfileMenuRow(
                      icon: Icons.auto_awesome_outlined,
                      title: 'Aturan Bonus Episode',
                      trailing: '1 Key → +3 Ep (1 Anime)',
                    ),
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.08), indent: 52),
                    _ProfileMenuRow(
                      icon: Icons.picture_in_picture_alt_rounded,
                      title: 'Dynamic Island Luar APK',
                      trailing: pipIslandService.hasOverlayPermission
                          ? 'Aktif'
                          : 'Tap Aktifkan Izin',
                      onTap: () => pipIslandService.requestOverlayPermission(),
                    ),
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.08), indent: 52),
                    const _ProfileMenuRow(
                      icon: Icons.high_quality_outlined,
                      title: 'Default Resolusi Video',
                      trailing: '720p / 480p Fast',
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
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
              'Pilih atau masukkan akun Google untuk menyinkronkan profil & bookmark kamu.',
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

/// Modal Bottom Sheet for Email & Password Login / Register.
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
    required this.onOpenEmailAuth,
    required this.onGoogleSignIn,
  });

  final VoidCallback onOpenEmailAuth;
  final VoidCallback onGoogleSignIn;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.1),
                  border: Border.all(color: LiquidGlassColors.borderSpecular),
                ),
                child: const Icon(Icons.person_outline_rounded, color: LiquidGlassColors.pureWhite, size: 24),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Masuk ke Akun Kamu',
                      style: TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Simpan riwayat tontonan, bookmark, & Key Pass',
                      style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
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
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: onOpenEmailAuth,
                    icon: const Icon(Icons.mail_outline_rounded, size: 17),
                    label: const Text('Email', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LiquidGlassColors.pureWhite,
                      side: const BorderSide(color: LiquidGlassColors.borderSpecular),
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

class _SignedInProfileCard extends StatelessWidget {
  const _SignedInProfileCard({
    required this.user,
    required this.watchedCount,
    required this.bookmarkCount,
    required this.unlockedCount,
    required this.onEditName,
    required this.onSignOut,
  });

  final AetherUser user;
  final int watchedCount;
  final int bookmarkCount;
  final int unlockedCount;
  final VoidCallback onEditName;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF394B6A), Color(0xFF1A2233)],
                  ),
                  border: Border.all(color: LiquidGlassColors.borderSpecular, width: 1.2),
                ),
                alignment: Alignment.center,
                child: Text(
                  user.initials,
                  style: const TextStyle(
                    color: LiquidGlassColors.pureWhite,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: onEditName,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LiquidGlassColors.pureWhite,
                                fontSize: 17.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Icon(Icons.edit_outlined, size: 14, color: LiquidGlassColors.smokySilver),
                        ],
                      ),
                    ),
                    Text(
                      user.email,
                      style: const TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onSignOut,
                icon: const Icon(Icons.logout_rounded, color: LiquidGlassColors.smokySilver, size: 20),
                tooltip: 'Keluar',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _MiniProfileStat(label: 'Ditonton', value: '$watchedCount'),
              _MiniProfileStat(label: 'Bookmark', value: '$bookmarkCount'),
              _MiniProfileStat(label: 'Ep Terbuka', value: '$unlockedCount'),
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
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Bespoke Brushed-Platinum Obsidian Key Pass (Replaces generic stat boxes).
class _PlatinumKeyPassCard extends StatelessWidget {
  const _PlatinumKeyPassCard({
    required this.keys,
    required this.bonusEpisodes,
    required this.activeSeriesCount,
    required this.unlockedCount,
  });

  final int keys;
  final int bonusEpisodes;
  final int activeSeriesCount;
  final int unlockedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E2636),
            Color(0xFF10141E),
            Color(0xFF0A0D14),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.24), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ACCESS KEY PASS',
                style: TextStyle(
                  color: LiquidGlassColors.softSilver,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                ),
                child: Text(
                  '$unlockedCount EP TERBUKA',
                  style: const TextStyle(
                    color: LiquidGlassColors.pearlWhite,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$keys',
                style: const TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 44,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 7),
                child: Text(
                  'KEYS',
                  style: TextStyle(
                    color: LiquidGlassColors.amberKey,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const Spacer(),
              // Bonus 3-Episode Visual Slots (3 physical pill indicators)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    bonusEpisodes > 0
                        ? 'BONUS AKTIF ($bonusEpisodes EP · $activeSeriesCount ANIME)'
                        : 'BONUS 3 EP / ANIME',
                    style: TextStyle(
                      color: bonusEpisodes > 0
                          ? LiquidGlassColors.emeraldBonus
                          : LiquidGlassColors.smokySilver,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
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
                              : Colors.white.withValues(alpha: 0.12),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            bonusEpisodes > 0
                ? 'Kamu punya $bonusEpisodes bonus episode aktif (berlaku khusus di masing-masing anime yang dibuka).'
                : 'Setiap 1 Key dipakai membuka 1 episode, otomatis gratis 3 episode berikutnya khusus di anime tersebut.',
            style: const TextStyle(
              color: LiquidGlassColors.softSilver,
              fontSize: 12,
              height: 1.4,
            ),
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
    required this.onTap,
  });

  final String adLabel;
  final String keyAmount;
  final String sublabel;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      borderRadius: 22,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            adLabel,
            style: const TextStyle(
              color: LiquidGlassColors.smokySilver,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                keyAmount,
                style: TextStyle(
                  color: accent,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              const Text(
                'Key',
                style: TextStyle(
                  color: LiquidGlassColors.pearlWhite,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            sublabel,
            style: const TextStyle(color: LiquidGlassColors.softSilver, fontSize: 11.5),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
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
      leading: Icon(icon, color: LiquidGlassColors.softSilver, size: 20),
      title: Text(
        title,
        style: const TextStyle(
          color: LiquidGlassColors.pearlWhite,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Text(
        trailing,
        style: const TextStyle(
          color: LiquidGlassColors.smokySilver,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
