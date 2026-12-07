import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../ui/core/theme/liquid_glass_theme.dart';

/// Rewarded Ad presenter for the Key Vault:
/// - Package 1: Watch 1 Ad  -> +5 Keys
/// - Package 2: Watch 2 Ads -> +7 Keys
///
/// Built with a clean Liquid Glass interactive rewarded ad screen so it works immediately
/// out-of-the-box, and ready to connect directly to Google AdMob / AppLovin MAX rewarded unit IDs.
class RewardedAdService {
  static const String androidRewardedAdUnitId = 'ca-app-pub-3940256099942544/5224354917';

  /// Shows [adCount] rewarded ad(s) sequentially (1 ad for +5 Key, 2 ads for +7 Key).
  /// Returns true only when the user completes watching all required ads.
  static Future<bool> showRewardedAds({
    required BuildContext context,
    required int adCount,
    required int rewardKeys,
  }) async {
    final completed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, __) {
        return _LiquidGlassRewardedAdDialog(
          totalAds: adCount,
          rewardKeys: rewardKeys,
        );
      },
    );
    return completed ?? false;
  }
}

class _LiquidGlassRewardedAdDialog extends StatefulWidget {
  const _LiquidGlassRewardedAdDialog({
    required this.totalAds,
    required this.rewardKeys,
  });

  final int totalAds;
  final int rewardKeys;

  @override
  State<_LiquidGlassRewardedAdDialog> createState() => _LiquidGlassRewardedAdDialogState();
}

class _LiquidGlassRewardedAdDialogState extends State<_LiquidGlassRewardedAdDialog> {
  static const int _secondsPerAd = 5;

  int _currentAdIndex = 1;
  int _remainingSeconds = _secondsPerAd;
  Timer? _timer;
  bool _adCompleted = false;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = _secondsPerAd;
      _adCompleted = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        if (_currentAdIndex < widget.totalAds) {
          setState(() {
            _currentAdIndex += 1;
          });
          _startCountdown();
        } else {
          setState(() {
            _remainingSeconds = 0;
            _adCompleted = true;
          });
        }
      } else {
        setState(() {
          _remainingSeconds -= 1;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _adCompleted
        ? 1.0
        : (((_currentAdIndex - 1) * _secondsPerAd) + (_secondsPerAd - _remainingSeconds)) /
            (widget.totalAds * _secondsPerAd);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Top Status Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: LiquidGlassColors.glassElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: LiquidGlassColors.borderSpecular),
                    ),
                    child: Text(
                      'IKLAN $_currentAdIndex/${widget.totalAds} · REWARD +${widget.rewardKeys} KEY',
                      style: const TextStyle(
                        color: LiquidGlassColors.cyanPrism,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text(
                      'Batal',
                      style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const Spacer(),

              // Frosted Sponsor Preview Card
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xCC162033), Color(0xE60B0F18)],
                      ),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: LiquidGlassColors.borderSpecular, width: 1.2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.16),
                            border: Border.all(color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.5)),
                          ),
                          child: Icon(
                            _adCompleted ? Icons.vpn_key_rounded : Icons.play_circle_fill_rounded,
                            color: LiquidGlassColors.cyanPrism,
                            size: 36,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _adCompleted
                              ? '+${widget.rewardKeys} Key Siap Diklaim!'
                              : 'Sponsor AetherAni · Iklan $_currentAdIndex dari ${widget.totalAds}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: LiquidGlassColors.pureWhite,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _adCompleted
                              ? 'Terima kasih sudah mendukung AetherAni! Ingat: setiap 1 Key yang dipakai otomatis kasih Bonus 3 Episode Gratis.'
                              : 'Tunggu $_remainingSeconds detik lagi untuk menyelesaikan iklan ini dan mendapatkan +${widget.rewardKeys} Key.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: LiquidGlassColors.softSilver,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress.clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: Colors.white.withValues(alpha: 0.12),
                            valueColor: const AlwaysStoppedAnimation<Color>(LiquidGlassColors.cyanPrism),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _adCompleted ? () => Navigator.of(context).pop(true) : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: LiquidGlassColors.pureWhite,
                              foregroundColor: LiquidGlassColors.obsidianBlack,
                              disabledBackgroundColor: Colors.white.withValues(alpha: 0.14),
                              disabledForegroundColor: LiquidGlassColors.smokySilver,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(25),
                              ),
                            ),
                            child: Text(
                              _adCompleted
                                  ? 'Klaim +${widget.rewardKeys} Key Sekarang'
                                  : 'Menonton Iklan ($_remainingSeconds dtk)...',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
