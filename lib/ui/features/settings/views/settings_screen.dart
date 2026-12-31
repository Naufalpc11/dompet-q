import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/models/app_models.dart';
import '../../../../data/services/app_lock_service.dart';
import '../../../core/widgets/app_lock_gate.dart';
import '../../../core/widgets/budget_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isBusy = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _exportJson() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final file = await ref.read(backupServiceProvider).createJsonBackupFile();
      ref.read(appLockServiceProvider).suppressNextBackgroundLock();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Backup DompetQ',
          text: 'File backup data DompetQ (JSON)',
        ),
      );
    } catch (e) {
      _showSnack('Gagal membuat backup: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportCsv() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final file = await ref.read(backupServiceProvider).createCsvExportFile();
      ref.read(appLockServiceProvider).suppressNextBackgroundLock();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: 'Laporan Transaksi DompetQ',
          text: 'Export transaksi DompetQ (CSV)',
        ),
      );
    } catch (e) {
      _showSnack('Gagal export CSV: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importJson() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);

    BackupPreview? preview;
    try {
      ref.read(appLockServiceProvider).suppressNextBackgroundLock();
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Pilih Backup DompetQ (.json)',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final content = utf8.decode(bytes);
      preview = ref.read(backupServiceProvider).parseAndValidate(content);
    } on FormatException catch (e) {
      _showSnack(e.message, isError: true);
      return;
    } catch (e) {
      _showSnack('Gagal membaca file backup: $e', isError: true);
      return;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }

    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan Data Backup?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Semua data saat ini di HP akan diganti dengan isi file backup ini:',
            ),
            const SizedBox(height: 12),
            Text('• Dompet: ${preview!.walletCount}'),
            Text('• Kategori: ${preview.categoryCount}'),
            Text('• Transaksi: ${preview.transactionCount}'),
            const SizedBox(height: 8),
            Text(
              'Diekspor: ${preview.exportedAt}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.warning,
              minimumSize: const Size(110, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(backupServiceProvider).restoreBackup(preview);
      ref.read(appPreferencesProvider.notifier).reload();
      _showSnack('Data berhasil dipulihkan!');
    } catch (e) {
      _showSnack('Gagal memulihkan data: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _toggleAppLock(bool enable) async {
    if (_isBusy) return;
    final lockService = ref.read(appLockServiceProvider);
    final prefsNotifier = ref.read(appPreferencesProvider.notifier);

    if (enable) {
      final isSecure = await lockService.isDeviceSecure();
      if (!mounted) return;
      if (!isSecure) {
        await showSetupDeviceLockDialog(context, lockService);
        return;
      }
      final result = await lockService.authenticate(
        reason: 'Verifikasi untuk mengaktifkan kunci DompetQ',
      );
      if (!mounted) return;
      if (result.isSuccess) {
        await prefsNotifier.setAppLockEnabled(true);
        _showSnack('Kunci aplikasi aktif');
      } else if (result.status == AppAuthStatus.noCredentialsSet) {
        await showSetupDeviceLockDialog(context, lockService);
      } else if (result.message != null) {
        _showSnack(result.message!, isError: true);
      }
    } else {
      final isSecure = await lockService.isDeviceSecure();
      if (!mounted) return;
      if (!isSecure) {
        await prefsNotifier.setAppLockEnabled(false);
        _showSnack('Kunci aplikasi dinonaktifkan');
        return;
      }
      final result = await lockService.authenticate(
        reason: 'Verifikasi untuk menonaktifkan kunci DompetQ',
      );
      if (!mounted) return;
      if (result.isSuccess) {
        await prefsNotifier.setAppLockEnabled(false);
        _showSnack('Kunci aplikasi dinonaktifkan');
      } else if (result.message != null) {
        _showSnack(result.message!, isError: true);
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(message),
        backgroundColor: isError ? AppPalette.expense : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TabResetEvent>(tabResetProvider, (_, event) {
      if (event.tabIndex == 2 && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dailyBudget = ref.watch(
      appPreferencesProvider.select((p) => p.dailyBudget),
    );
    final themeMode = ref.watch(
      appPreferencesProvider.select((p) => p.themeMode),
    );
    final hideBalance = ref.watch(
      appPreferencesProvider.select((p) => p.hideBalance),
    );
    final appLockEnabled = ref.watch(
      appPreferencesProvider.select((p) => p.appLockEnabled),
    );
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];
    final defaultIncomeWallet =
        wallets.where((w) => w.isDefaultIncome).firstOrNull;

    final themeLabel = switch (themeMode) {
      ThemeMode.light => 'Terang',
      ThemeMode.dark => 'Gelap',
      ThemeMode.system => 'Ikuti Sistem',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: Stack(
        children: [
          ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _sectionTitle(theme, 'Dompet & Keuangan'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBox(
                        colorScheme.primary,
                        Icons.account_balance_wallet_rounded,
                      ),
                      title: const Text(
                        'Kelola Dompet & Bank',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        wallets.isEmpty
                            ? 'Belum ada dompet'
                            : '${wallets.length} aktif · Masuk: ${defaultIncomeWallet?.name ?? '-'}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/settings/wallets'),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colorScheme.outlineVariant,
                    ),
                    ListTile(
                      leading: _iconBox(
                        AppPalette.transfer,
                        Icons.category_rounded,
                      ),
                      title: const Text(
                        'Kelola Kategori',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Atur kategori pemasukan & pengeluaran',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/settings/categories'),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colorScheme.outlineVariant,
                    ),
                    ListTile(
                      leading: _iconBox(
                        AppPalette.warning,
                        Icons.track_changes_rounded,
                      ),
                      title: const Text(
                        'Budget Jajan Harian',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        dailyBudget > 0
                            ? CurrencyFormatter.format(dailyBudget)
                            : 'Nonaktif',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showDailyBudgetDialog(context, ref),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(theme, 'Keamanan'),
              Card(
                child: SwitchListTile(
                  secondary: _iconBox(
                    colorScheme.primary,
                    Icons.fingerprint_rounded,
                  ),
                  title: const Text(
                    'Kunci Aplikasi',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    appLockEnabled
                        ? 'Aktif (biometrik / kunci layar HP)'
                        : 'Nonaktif',
                  ),
                  value: appLockEnabled,
                  onChanged: _toggleAppLock,
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(theme, 'Tampilan'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBox(
                        const Color(0xFF7C3AED),
                        Icons.brightness_6_rounded,
                      ),
                      title: const Text(
                        'Tema Aplikasi',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(themeLabel),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showThemeDialog(themeMode),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colorScheme.outlineVariant,
                    ),
                    SwitchListTile(
                      secondary: _iconBox(
                        const Color(0xFF475569),
                        Icons.visibility_off_rounded,
                      ),
                      title: const Text(
                        'Sembunyikan Nominal',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Tutup angka saldo di beranda & riwayat',
                      ),
                      value: hideBalance,
                      onChanged: (_) => ref
                          .read(appPreferencesProvider.notifier)
                          .toggleHideBalance(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _sectionTitle(theme, 'Backup & Export Data (Offline)'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: _iconBox(
                        AppPalette.income,
                        Icons.cloud_upload_outlined,
                      ),
                      title: const Text(
                        'Export Backup (.json)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Simpan penuh dompet, kategori & transaksi',
                      ),
                      trailing: const Icon(Icons.share_rounded, size: 20),
                      onTap: _exportJson,
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colorScheme.outlineVariant,
                    ),
                    ListTile(
                      leading: _iconBox(
                        const Color(0xFF0284C7),
                        Icons.table_chart_outlined,
                      ),
                      title: const Text(
                        'Export Laporan (.csv)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Bisa dibuka di Excel / Google Sheets',
                      ),
                      trailing: const Icon(Icons.share_rounded, size: 20),
                      onTap: _exportCsv,
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colorScheme.outlineVariant,
                    ),
                    ListTile(
                      leading: _iconBox(
                        AppPalette.warning,
                        Icons.restore_rounded,
                      ),
                      title: const Text(
                        'Import / Restore Backup (.json)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Pulihkan data dari file backup sebelumnya',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _importJson,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Center(
                child: Text(
                  'DompetQ v1.4.0',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title,
        style: theme.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _iconBox(Color color, IconData icon) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Future<void> _showThemeDialog(ThemeMode current) async {
    final chosen = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Pilih Tema'),
        children: [
          for (final entry in const [
            (ThemeMode.system, 'Ikuti Sistem'),
            (ThemeMode.light, 'Terang'),
            (ThemeMode.dark, 'Gelap'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(entry.$1),
              child: Row(
                children: [
                  Icon(
                    entry.$1 == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: entry.$1 == current
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Text(entry.$2),
                ],
              ),
            ),
        ],
      ),
    );

    if (chosen != null) {
      await ref.read(appPreferencesProvider.notifier).setThemeMode(chosen);
    }
  }
}
