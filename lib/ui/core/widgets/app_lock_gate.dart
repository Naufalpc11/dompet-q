import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/services/app_lock_service.dart';

/// Shared helper to display the device-security recommendation dialog.
Future<void> showSetupDeviceLockDialog(
  BuildContext context,
  AppLockService lockService, {
  bool showDontAsk = false,
  VoidCallback? onDontAsk,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Layar Kunci HP Belum Aktif'),
      content: const Text(
        'HP kamu belum menggunakan PIN, Pola, Sandi, atau Sidik Jari. Aktifkan layar kunci di Pengaturan HP supaya DompetQ bisa dikunci untuk menjaga privasi data keuanganmu.',
      ),
      actions: [
        if (showDontAsk)
          TextButton(
            onPressed: () {
              onDontAsk?.call();
              Navigator.of(ctx).pop();
            },
            child: const Text('Jangan Tanya'),
          ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Nanti'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 42)),
          onPressed: () {
            Navigator.of(ctx).pop();
            lockService.suppressNextBackgroundLock();
            lockService.openSecuritySettings();
          },
          child: const Text('Buka Pengaturan HP'),
        ),
      ],
    ),
  );
}

/// Wraps the entire app to enforce biometric / device screen lock when enabled
/// and gently prompt users to enable it on first launch when disabled.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _showPrivacyCover = false;
  bool _isAuthenticating = false;
  bool _deviceSecured = true;
  bool _startupHandled = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final lockEnabled = ref.read(appPreferencesProvider).appLockEnabled;
    _isLocked = lockEnabled;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleStartup();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lockService = ref.read(appLockServiceProvider);
    final lockEnabled = ref.read(appPreferencesProvider).appLockEnabled;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      // Mask sensitive balances immediately when opening App Switcher / Recents.
      if (lockEnabled && !_isAuthenticating && !_showPrivacyCover && mounted) {
        setState(() => _showPrivacyCover = true);
      }
      return;
    }

    if (state == AppLifecycleState.paused) {
      if (lockEnabled &&
          !_isAuthenticating &&
          !lockService.consumeSuppressNextBackgroundLock()) {
        if ((!_isLocked || !_showPrivacyCover) && mounted) {
          setState(() {
            _isLocked = true;
            _showPrivacyCover = true;
            _statusMessage = null;
          });
        }
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (_showPrivacyCover && mounted) {
        setState(() => _showPrivacyCover = false);
      }
      if (_isLocked && !_isAuthenticating) {
        _checkAndPromptUnlock();
      }
    }
  }

  Future<void> _handleStartup() async {
    if (_startupHandled || !mounted) return;
    _startupHandled = true;

    final prefs = ref.read(appPreferencesProvider);
    final lockService = ref.read(appLockServiceProvider);
    await lockService.setPrivacyScreenEnabled(prefs.appLockEnabled);
    final isSecure = await lockService.isDeviceSecure();
    if (!mounted) return;

    setState(() => _deviceSecured = isSecure);

    if (prefs.appLockEnabled) {
      if (isSecure) {
        await _authenticateToUnlock();
      }
      return;
    }

    if (!prefs.appLockPromptDismissed) {
      await _showStartupPrompt(isSecure: isSecure);
    }
  }

  Future<void> _checkAndPromptUnlock() async {
    final lockService = ref.read(appLockServiceProvider);
    final isSecure = await lockService.isDeviceSecure();
    if (!mounted) return;

    setState(() => _deviceSecured = isSecure);
    if (isSecure && _isLocked) {
      await _authenticateToUnlock();
    }
  }

  Future<void> _authenticateToUnlock() async {
    if (_isAuthenticating || !mounted) return;
    final lockService = ref.read(appLockServiceProvider);

    setState(() {
      _isAuthenticating = true;
      _statusMessage = null;
    });

    final result = await lockService.authenticate(
      reason: 'Verifikasi identitas untuk membuka DompetQ',
    );
    if (!mounted) return;

    setState(() {
      _isAuthenticating = false;
      if (result.isSuccess) {
        _isLocked = false;
        _statusMessage = null;
      } else if (result.status == AppAuthStatus.noCredentialsSet) {
        _deviceSecured = false;
        _statusMessage = result.message;
      } else if (result.message != null) {
        _statusMessage = result.message;
      }
    });
  }

  Future<void> _disableLockWithoutAuth() async {
    await ref.read(appPreferencesProvider.notifier).setAppLockEnabled(false);
    if (!mounted) return;
    setState(() {
      _isLocked = false;
      _statusMessage = null;
    });
  }

  Future<void> _showStartupPrompt({required bool isSecure}) async {
    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null || !mounted) return;

    final lockService = ref.read(appLockServiceProvider);
    final prefsNotifier = ref.read(appPreferencesProvider.notifier);

    if (!isSecure) {
      await showSetupDeviceLockDialog(
        navContext,
        lockService,
        showDontAsk: true,
        onDontAsk: () => prefsNotifier.setAppLockPromptDismissed(true),
      );
      return;
    }

    final action = await showDialog<String>(
      context: navContext,
      builder: (ctx) => AlertDialog(
        title: const Text('Aktifkan Kunci DompetQ?'),
        content: const Text(
          'Gunakan sidik jari atau kunci layar HP kamu agar catatan saldo dan riwayat transaksi lebih aman.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('never'),
            child: const Text('Jangan Tanya'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('later'),
            child: const Text('Nanti'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(104, 42)),
            onPressed: () => Navigator.of(ctx).pop('enable'),
            child: const Text('Aktifkan'),
          ),
        ],
      ),
    );

    if (!mounted) return;

    if (action == 'never') {
      await prefsNotifier.setAppLockPromptDismissed(true);
    } else if (action == 'enable') {
      setState(() => _isAuthenticating = true);
      final result = await lockService.authenticate(
        reason: 'Verifikasi untuk mengaktifkan kunci DompetQ',
      );
      if (!mounted) return;
      setState(() => _isAuthenticating = false);

      if (result.isSuccess) {
        await prefsNotifier.setAppLockEnabled(true);
        if (navContext.mounted) {
          ScaffoldMessenger.maybeOf(navContext)?.showSnackBar(
            const SnackBar(
              persist: false,
              duration: Duration(seconds: 3),
              content: Text('Kunci aplikasi berhasil diaktifkan'),
            ),
          );
        }
      } else if (result.status == AppAuthStatus.noCredentialsSet &&
          navContext.mounted) {
        await showSetupDeviceLockDialog(navContext, lockService);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep native Android Recents shield synced whenever the toggle changes.
    ref.listen<bool>(
      appPreferencesProvider.select((p) => p.appLockEnabled),
      (_, enabled) {
        ref.read(appLockServiceProvider).setPrivacyScreenEnabled(enabled);
      },
    );

    return Stack(
      children: [
        widget.child,
        if (_isLocked)
          Positioned.fill(
            child: _LockOverlay(
              deviceSecured: _deviceSecured,
              isAuthenticating: _isAuthenticating,
              statusMessage: _statusMessage,
              onUnlock: _authenticateToUnlock,
              onOpenSecuritySettings: () {
                ref.read(appLockServiceProvider).suppressNextBackgroundLock();
                ref.read(appLockServiceProvider).openSecuritySettings();
              },
              onDisableLock: _disableLockWithoutAuth,
            ),
          ),
        if (_showPrivacyCover)
          const Positioned.fill(child: _PrivacyCover()),
      ],
    );
  }
}

/// Branded full-screen shield shown in App Switcher / Recents (like banking apps)
/// so balances and history are never leaked while switching apps.
class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppPalette.primary,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.asset(
                'assets/icon/dompetq_icon.png',
                width: 92,
                height: 92,
                errorBuilder: (_, _, _) => Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'DompetQ',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LockOverlay extends StatelessWidget {
  const _LockOverlay({
    required this.deviceSecured,
    required this.isAuthenticating,
    required this.statusMessage,
    required this.onUnlock,
    required this.onOpenSecuritySettings,
    required this.onDisableLock,
  });

  final bool deviceSecured;
  final bool isAuthenticating;
  final String? statusMessage;
  final VoidCallback onUnlock;
  final VoidCallback onOpenSecuritySettings;
  final VoidCallback onDisableLock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(
                  deviceSecured
                      ? Icons.fingerprint_rounded
                      : Icons.lock_open_rounded,
                  size: 44,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'DompetQ Terkunci',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 24),
              ),
              const SizedBox(height: 8),
              Text(
                deviceSecured
                    ? 'Verifikasi dengan biometrik atau layar kunci HP kamu untuk melanjutkan.'
                    : 'Layar kunci HP saat ini tidak aktif. Kamu bisa mengaktifkannya lagi di Pengaturan HP atau menonaktifkan kunci DompetQ.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (statusMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.warning,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              if (deviceSecured)
                FilledButton.icon(
                  onPressed: isAuthenticating ? null : onUnlock,
                  icon: isAuthenticating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.lock_open_rounded),
                  label: Text(
                    isAuthenticating ? 'Memverifikasi...' : 'Buka Kunci',
                  ),
                )
              else ...[
                FilledButton.icon(
                  onPressed: onOpenSecuritySettings,
                  icon: const Icon(Icons.settings_rounded),
                  label: const Text('Buka Pengaturan HP'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: onDisableLock,
                  child: const Text('Nonaktifkan Kunci DompetQ'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
