import 'package:flutter/material.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../profile/views/profile_screen.dart' show showAuthBottomSheet;

/// Entry screen shown on first launch (and after sign-out):
/// Google, Email, Guest, or Tester account.
class AuthGateScreen extends StatelessWidget {
  const AuthGateScreen({
    super.key,
    required this.authRepo,
    required this.keyVault,
  });

  final AuthRepository authRepo;
  final KeyVaultRepository keyVault;

  void _showGoogleSheet(BuildContext context) {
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
            const Text(
              'Masuk dengan Google',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'Masukkan nama dan akun Google kamu.',
              style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Nama',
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
                child: const Text('Lanjutkan', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LiquidGlassColors.obsidianBlack,
      body: LiquidGlassAmbientBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(flex: 2),
                Center(
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF3B82F6), Color(0xFF1E3A8A)],
                      ),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1.6),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'R',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'AetherAni',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: LiquidGlassColors.pureWhite,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Masuk untuk menyimpan riwayat, Key, dan profil kamu.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 13.5),
                ),
                const Spacer(flex: 2),
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () => _showGoogleSheet(context),
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                    label: const Text(
                      'Masuk dengan Google',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: LiquidGlassColors.pureWhite,
                      foregroundColor: LiquidGlassColors.obsidianBlack,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: LiquidGlassCard(
                    borderRadius: 26,
                    onTap: () => showAuthBottomSheet(context: context, authRepo: authRepo),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.mail_outline_rounded, color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Masuk dengan Email',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: LiquidGlassPill(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onTap: () => authRepo.continueAsGuest(),
                        child: const Center(
                          child: Text(
                            'Masuk sebagai Tamu',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LiquidGlassPill(
                        isActive: true,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onTap: () async {
                          await keyVault.grantTesterKeys();
                          await authRepo.continueAsTester();
                        },
                        child: const Center(
                          child: Text(
                            'Akun Tester (+20 Key)',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
