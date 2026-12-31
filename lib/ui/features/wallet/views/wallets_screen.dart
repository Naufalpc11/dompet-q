import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/models/app_models.dart';

class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({super.key});

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  /// Optimistic local ID ordering to prevent a 1-frame snap-back after drag drop.
  List<String>? _pendingOrderIds;

  List<WalletBalance> _applyOrder(List<WalletBalance> active) {
    final pending = _pendingOrderIds;
    if (pending == null || pending.length != active.length) return active;

    final map = {for (final w in active) w.id: w};
    final ordered = <WalletBalance>[];
    for (final id in pending) {
      final wallet = map[id];
      if (wallet == null) return active;
      ordered.add(wallet);
    }
    return ordered;
  }

  Future<void> _onReorder(
    List<WalletBalance> currentActive,
    int oldIndex,
    int newIndex,
  ) async {
    if (newIndex == oldIndex) return;

    final reordered = [...currentActive];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    final newIds = reordered.map((w) => w.id).toList();

    setState(() => _pendingOrderIds = newIds);
    try {
      await ref.read(walletRepositoryProvider).reorderWallets(newIds);
    } finally {
      if (mounted) {
        setState(() => _pendingOrderIds = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final walletsAsync = ref.watch(allWalletsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Dompet & Bank'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_wallet',
        onPressed: () => _WalletFormSheet.show(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Tambah Dompet',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: walletsAsync.when(
        data: (wallets) {
          final activeRaw = wallets.where((w) => !w.isArchived).toList();
          final active = _applyOrder(activeRaw);
          final archived = wallets.where((w) => w.isArchived).toList();

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dompet Aktif (${active.length})',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tahan ≡ untuk atur urutan · ★ default masuk',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverReorderableList(
                  itemCount: active.length,
                  onReorderItem: (oldIndex, newIndex) =>
                      _onReorder(active, oldIndex, newIndex),
                  proxyDecorator: (child, index, animation) {
                    return Material(
                      elevation: 6,
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      child: child,
                    );
                  },
                  itemBuilder: (context, index) {
                    final wallet = active[index];
                    return Padding(
                      key: ValueKey(wallet.id),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CompactWalletCard(
                        wallet: wallet,
                        index: index,
                        onTap: () => _WalletDetailSheet.show(context, wallet),
                        onToggleDefault: () async {
                          if (wallet.isDefaultIncome) return;
                          await ref
                              .read(walletRepositoryProvider)
                              .setDefaultIncome(wallet.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                persist: false,
                                duration: const Duration(seconds: 3),
                                content: Text(
                                  '${wallet.name} dijadikan default pemasukan',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
              if (archived.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'Diarsipkan (${archived.length})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: archived.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final wallet = archived[index];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: colorScheme.surfaceContainerLow,
                            child: Icon(
                              AppPalette.iconFor(wallet.iconCode),
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          title: Text(
                            wallet.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Saldo: ${CurrencyFormatter.format(wallet.currentBalance)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(walletRepositoryProvider)
                                      .restoreWallet(wallet.id);
                                },
                                child: const Text('Pulihkan'),
                              ),
                              IconButton(
                                tooltip: 'Hapus permanen',
                                onPressed: () =>
                                    _confirmDeleteWallet(context, ref, wallet),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppPalette.expense,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 104)),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Gagal memuat dompet: $e')),
      ),
    );
  }
}

class _CompactWalletCard extends StatelessWidget {
  const _CompactWalletCard({
    required this.wallet,
    required this.index,
    required this.onTap,
    required this.onToggleDefault,
  });

  final WalletBalance wallet;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onToggleDefault;

  @override
  Widget build(BuildContext context) {
    final color = Color(wallet.colorHex);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 6, 12),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    size: 20,
                  ),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  AppPalette.iconFor(wallet.iconCode),
                  color: color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            wallet.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (wallet.isDefaultIncome) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Default',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${WalletTypes.label(wallet.type)}${wallet.includeInTotal ? '' : ' · Di luar total'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.format(wallet.currentBalance),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: wallet.currentBalance < 0
                          ? AppPalette.expense
                          : colorScheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: wallet.isDefaultIncome
                    ? 'Default pemasukan'
                    : 'Jadikan default pemasukan',
                onPressed: onToggleDefault,
                icon: Icon(
                  wallet.isDefaultIncome
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: wallet.isDefaultIncome
                      ? AppPalette.warning
                      : colorScheme.onSurfaceVariant,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletDetailSheet extends ConsumerWidget {
  const _WalletDetailSheet({required this.wallet});

  final WalletBalance wallet;

  static Future<void> show(BuildContext context, WalletBalance wallet) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _WalletDetailSheet(wallet: wallet),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = Color(wallet.colorHex);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Header
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    AppPalette.iconFor(wallet.iconCode),
                    color: color,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(wallet.name, style: theme.textTheme.titleLarge),
                      Text(
                        '${WalletTypes.label(wallet.type)}${wallet.isDefaultIncome ? ' · Default Masuk' : ''}${wallet.includeInTotal ? '' : ' · Di luar total'}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Saldo Saat Ini', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.format(wallet.currentBalance),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: wallet.currentBalance < 0
                              ? AppPalette.expense
                              : colorScheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Saldo Awal', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        CurrencyFormatter.format(wallet.initialBalance),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: Icon(Icons.sync_alt_rounded, color: colorScheme.primary),
              title: const Text(
                'Sesuaikan Saldo',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Cocokkan dengan saldo asli di m-banking'),
              onTap: () {
                Navigator.of(context).pop();
                _showReconcileDialog(context, ref, wallet);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: Icon(Icons.edit_outlined, color: colorScheme.onSurface),
              title: const Text(
                'Edit Dompet',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Ubah nama, saldo awal, warna, atau ikon'),
              onTap: () {
                Navigator.of(context).pop();
                _WalletFormSheet.show(context, editing: wallet);
              },
            ),
            if (!wallet.isDefaultIncome)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: const Icon(
                  Icons.star_outline_rounded,
                  color: AppPalette.warning,
                ),
                title: const Text(
                  'Jadikan Default Masuk',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  Navigator.of(context).pop();
                  await ref
                      .read(walletRepositoryProvider)
                      .setDefaultIncome(wallet.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        persist: false,
                        duration: const Duration(seconds: 3),
                        content: Text(
                          '${wallet.name} dijadikan default pemasukan',
                        ),
                      ),
                    );
                  }
                },
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(
                Icons.archive_outlined,
                color: AppPalette.warning,
              ),
              title: const Text(
                'Arsipkan Dompet',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppPalette.warning,
                ),
              ),
              onTap: () {
                Navigator.of(context).pop();
                _confirmArchive(context, ref, wallet);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: AppPalette.expense,
              ),
              title: const Text(
                'Hapus Permanen',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppPalette.expense,
                ),
              ),
              onTap: () {
                Navigator.of(context).pop();
                _confirmDeleteWallet(context, ref, wallet);
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showReconcileDialog(
  BuildContext context,
  WidgetRef ref,
  WalletBalance wallet,
) async {
  final controller = TextEditingController(
    text: CurrencyFormatter.formatPlain(wallet.currentBalance),
  );
  String? errorText;

  final target = await showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text('Sesuaikan Saldo ${wallet.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Saldo saat ini di aplikasi: ${CurrencyFormatter.format(wallet.currentBalance)}. Masukkan saldo asli di M-Banking agar otomatis dibuat transaksi penyesuaian.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [RupiahInputFormatter(allowNegative: true)],
              onChanged: (_) {
                if (errorText != null) {
                  setDialogState(() => errorText = null);
                }
              },
              decoration: InputDecoration(
                prefixText: 'Rp ',
                labelText: 'Saldo Asli Saat Ini',
                errorText: errorText,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 42)),
            onPressed: () {
              final raw = controller.text.trim();
              if (raw.isEmpty || raw == '-') {
                setDialogState(() => errorText = 'Masukkan angka saldo asli');
                return;
              }
              Navigator.of(ctx).pop(CurrencyFormatter.parseSignedDigits(raw));
            },
            child: const Text('Sesuaikan'),
          ),
        ],
      ),
    ),
  );

  controller.dispose();
  if (target == null) return;

  final txId = await ref.read(walletRepositoryProvider).reconcileBalance(
        walletId: wallet.id,
        targetBalance: target,
      );

  if (context.mounted) {
    final msg = txId == null
        ? 'Saldo ${wallet.name} sudah sesuai!'
        : 'Saldo ${wallet.name} disesuaikan ke ${CurrencyFormatter.format(target)}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(msg),
      ),
    );
  }
}

Future<void> _confirmArchive(
  BuildContext context,
  WidgetRef ref,
  WalletBalance wallet,
) async {
  final activeWallets = ref.read(activeWalletsProvider).value ?? const [];
  final otherWallets = activeWallets.where((w) => w.id != wallet.id).toList();
  final hasPositiveBalance =
      wallet.currentBalance > 0 && otherWallets.isNotEmpty;

  var moveBalance = hasPositiveBalance;
  String? destinationId = hasPositiveBalance
      ? (otherWallets.where((w) => w.isDefaultIncome).firstOrNull?.id ??
          otherWallets.first.id)
      : null;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text('Arsipkan ${wallet.name}?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Riwayat transaksi lama tetap aman tersimpan, namun ${wallet.name} akan disembunyikan dari daftar aktif.',
                  style: theme.textTheme.bodyMedium,
                ),
                if (hasPositiveBalance) ...[
                  const SizedBox(height: 14),
                  CheckboxListTile(
                    value: moveBalance,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      'Pindahkan sisa saldo (${CurrencyFormatter.format(wallet.currentBalance)})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Saldo dompet arsip jadi Rp 0 agar tetap rapi.',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (v) =>
                        setDialogState(() => moveBalance = v ?? false),
                  ),
                  if (moveBalance) ...[
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: destinationId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pindahkan ke Dompet',
                        isDense: true,
                      ),
                      items: otherWallets
                          .map(
                            (w) => DropdownMenuItem(
                              value: w.id,
                              child: Text(w.name),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setDialogState(() => destinationId = val),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.warning,
                minimumSize: const Size(96, 42),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Arsipkan'),
            ),
          ],
        );
      },
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  try {
    final moveTo = (hasPositiveBalance && moveBalance) ? destinationId : null;
    await ref.read(walletRepositoryProvider).archiveWallet(
          wallet.id,
          moveRemainingBalanceToWalletId: moveTo,
        );
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(
          moveTo != null
              ? '${wallet.name} diarsipkan & sisa saldo dipindahkan'
              : '${wallet.name} diarsipkan',
        ),
      ),
    );
  } on StateError catch (e) {
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(e.message),
        backgroundColor: AppPalette.expense,
      ),
    );
  }
}

enum _DeleteWalletChoice { cancel, archive, deleteAll }

Future<void> _confirmDeleteWallet(
  BuildContext context,
  WidgetRef ref,
  WalletBalance wallet,
) async {
  final repo = ref.read(walletRepositoryProvider);
  final impact = await repo.getWalletTransactionImpact(wallet.id);
  if (!context.mounted) return;

  final activeWallets = ref.read(activeWalletsProvider).value ?? const [];
  final otherWallets = activeWallets.where((w) => w.id != wallet.id).toList();
  final hasPositiveBalance =
      wallet.currentBalance > 0 && otherWallets.isNotEmpty;

  var preserveTransfers = true;
  var moveBalance = false;
  String? destinationId = hasPositiveBalance
      ? (otherWallets.where((w) => w.isDefaultIncome).firstOrNull?.id ??
          otherWallets.first.id)
      : null;

  final choice = await showDialog<_DeleteWalletChoice>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final theme = Theme.of(ctx);
        final colorScheme = theme.colorScheme;
        return AlertDialog(
          title: Text('Hapus ${wallet.name}?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (impact.isEmpty)
                  Text(
                    wallet.currentBalance > 0
                        ? 'Dompet ini belum memiliki transaksi dan memiliki saldo awal ${CurrencyFormatter.format(wallet.currentBalance)}.'
                        : 'Dompet ini belum memiliki transaksi dan akan dihapus permanen.',
                    style: theme.textTheme.bodyMedium,
                  )
                else ...[
                  Text(
                    'Dompet ini terhubung ke ${impact.totalCount} transaksi:',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (impact.directCount > 0)
                          Text(
                            '• ${impact.directCount} pemasukan/pengeluaran (dihapus)',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        if (impact.transferCount > 0)
                          Text(
                            '• ${impact.transferCount} transfer ke/dari bank lain',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (impact.transferCount > 0) ...[
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: preserveTransfers,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Jaga saldo bank lain',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      preserveTransfers
                          ? 'Transfer otomatis diubah jadi Pemasukan/Pengeluaran di bank pasangan agar saldo m-banking tetap cocok.'
                          : 'Transfer juga akan dihapus (saldo bank pasangan akan ikut berubah!).',
                      style: TextStyle(
                        fontSize: 12,
                        color: preserveTransfers
                            ? colorScheme.onSurfaceVariant
                            : AppPalette.expense,
                      ),
                    ),
                    onChanged: (v) =>
                        setDialogState(() => preserveTransfers = v ?? true),
                  ),
                ],
                if (hasPositiveBalance) ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: moveBalance,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      'Pindahkan sisa saldo (${CurrencyFormatter.format(wallet.currentBalance)})',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Dicatat sebagai pemasukan di dompet tujuan.',
                      style: TextStyle(fontSize: 12),
                    ),
                    onChanged: (v) =>
                        setDialogState(() => moveBalance = v ?? false),
                  ),
                  if (moveBalance) ...[
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: destinationId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pindahkan ke Dompet',
                        isDense: true,
                      ),
                      items: otherWallets
                          .map(
                            (w) => DropdownMenuItem(
                              value: w.id,
                              child: Text(w.name),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setDialogState(() => destinationId = val),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(ctx).pop(_DeleteWalletChoice.cancel),
              child: const Text('Batal'),
            ),
            if (!impact.isEmpty && !wallet.isArchived)
              TextButton(
                onPressed: () =>
                    Navigator.of(ctx).pop(_DeleteWalletChoice.archive),
                child: const Text('Arsipkan Saja'),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.expense,
                minimumSize: const Size(100, 42),
              ),
              onPressed: () =>
                  Navigator.of(ctx).pop(_DeleteWalletChoice.deleteAll),
              child: Text(impact.isEmpty ? 'Hapus' : 'Hapus Permanen'),
            ),
          ],
        );
      },
    ),
  );

  if (choice == null ||
      choice == _DeleteWalletChoice.cancel ||
      !context.mounted) {
    return;
  }

  final messenger = ScaffoldMessenger.of(context);
  final moveTo = (hasPositiveBalance && moveBalance) ? destinationId : null;
  try {
    if (choice == _DeleteWalletChoice.archive) {
      await repo.archiveWallet(
        wallet.id,
        moveRemainingBalanceToWalletId: moveTo,
      );
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(
            moveTo != null
                ? '${wallet.name} diarsipkan & sisa saldo dipindahkan'
                : '${wallet.name} diarsipkan',
          ),
        ),
      );
    } else {
      await repo.deleteWalletPermanently(
        wallet.id,
        deleteTransactions: !impact.isEmpty,
        preserveOtherWalletsOnTransfer: preserveTransfers,
        moveRemainingBalanceToWalletId: moveTo,
      );
      final msg = impact.isEmpty
          ? (moveTo != null
              ? '${wallet.name} dihapus & sisa saldo dipindahkan'
              : '${wallet.name} dihapus permanen')
          : (preserveTransfers && impact.transferCount > 0
              ? '${wallet.name} dihapus · saldo bank lain tetap aman'
              : '${wallet.name} dan ${impact.totalCount} transaksi terkait dihapus');
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(msg),
        ),
      );
    }
  } on StateError catch (e) {
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(e.message),
        backgroundColor: AppPalette.expense,
      ),
    );
  }
}

class _WalletFormSheet extends ConsumerStatefulWidget {
  const _WalletFormSheet({this.editing});

  final WalletBalance? editing;

  static Future<void> show(BuildContext context, {WalletBalance? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _WalletFormSheet(editing: editing),
    );
  }

  @override
  ConsumerState<_WalletFormSheet> createState() => _WalletFormSheetState();
}

class _WalletFormSheetState extends ConsumerState<_WalletFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _initialBalanceController;
  late String _type;
  late int _colorHex;
  late String _iconCode;
  late bool _isDefaultIncome;
  late bool _includeInTotal;
  String? _nameError;
  bool _saving = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _initialBalanceController = TextEditingController(
      text: e != null && e.initialBalance != 0
          ? CurrencyFormatter.formatPlain(e.initialBalance)
          : '',
    );
    _type = e?.type ?? WalletTypes.bank;
    _colorHex = e?.colorHex ?? AppPalette.walletColors.first;
    _iconCode = e?.iconCode ?? 'account_balance';
    _isDefaultIncome = e?.isDefaultIncome ?? false;
    _includeInTotal = e?.includeInTotal ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _initialBalanceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Nama dompet / bank wajib diisi');
      return;
    }

    setState(() {
      _nameError = null;
      _saving = true;
    });
    final initialBalance = CurrencyFormatter.parseSignedDigits(
      _initialBalanceController.text,
    );
    final repo = ref.read(walletRepositoryProvider);

    try {
      if (_isEditing) {
        await repo.updateWallet(
          id: widget.editing!.id,
          name: name,
          type: _type,
          initialBalance: initialBalance,
          colorHex: _colorHex,
          iconCode: _iconCode,
          isDefaultIncome: _isDefaultIncome,
          includeInTotal: _includeInTotal,
        );
      } else {
        await repo.createWallet(
          name: name,
          type: _type,
          initialBalance: initialBalance,
          colorHex: _colorHex,
          iconCode: _iconCode,
          isDefaultIncome: _isDefaultIncome,
          includeInTotal: _includeInTotal,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on StateError catch (e) {
      if (mounted) setState(() => _nameError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? 'Edit Dompet' : 'Tambah Dompet / Bank',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                labelText: 'Nama Bank / Dompet',
                hintText: 'mis. Mandiri, GoPay, Cash',
                errorText: _nameError,
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _initialBalanceController,
              keyboardType:
                  const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [RupiahInputFormatter(allowNegative: true)],
              decoration: const InputDecoration(
                labelText: 'Saldo Awal',
                prefixText: 'Rp ',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 14),
            Text('Tipe', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: WalletTypes.all
                  .map(
                    (t) => ButtonSegment(
                      value: t,
                      label: Text(WalletTypes.label(t)),
                    ),
                  )
                  .toList(),
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 14),
            Text('Warna', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: AppPalette.walletColors.map((hex) {
                final selected = _colorHex == hex;
                return GestureDetector(
                  onTap: () => setState(() => _colorHex = hex),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Color(hex),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(
                              color: theme.colorScheme.onSurface,
                              width: 2.5,
                            )
                          : null,
                    ),
                    child: selected
                        ? const Icon(Icons.check, color: Colors.white, size: 18)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text('Ikon', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: AppPalette.walletIconKeys.map((key) {
                final selected = _iconCode == key;
                final color = Color(_colorHex);
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Icon(
                    AppPalette.iconFor(key),
                    color: selected ? color : theme.colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  onSelected: (_) => setState(() => _iconCode = key),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isDefaultIncome,
              title: const Text('Default untuk Pemasukan'),
              subtitle: const Text(
                'Otomatis terpilih saat mencatat uang masuk',
              ),
              onChanged: (v) => setState(() => _isDefaultIncome = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeInTotal,
              title: const Text('Hitung di Total Saldo'),
              subtitle: const Text(
                'Matikan jika ingin memisahkan dari dana jajan utama',
              ),
              onChanged: (v) => setState(() => _includeInTotal = v),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_isEditing ? 'Simpan Perubahan' : 'Tambah Dompet'),
            ),
          ],
        ),
      ),
    );
  }
}
