import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/app_models.dart';
import '../../../core/widgets/budget_dialog.dart';
import '../../../core/widgets/transaction_tile.dart';
import '../../transaction/views/transaction_sheet.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final ScrollController _scrollController = ScrollController();
  final ScrollController _walletsScrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    _walletsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TabResetEvent>(tabResetProvider, (_, event) {
      if (event.tabIndex == 0) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        if (_walletsScrollController.hasClients) {
          _walletsScrollController.jumpTo(0);
        }
      }
    });

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final hide = ref.watch(
      appPreferencesProvider.select((p) => p.hideBalance),
    );
    final dailyBudget = ref.watch(
      appPreferencesProvider.select((p) => p.dailyBudget),
    );
    final walletsAsync = ref.watch(activeWalletsProvider);
    final totalBalance = ref.watch(totalBalanceProvider);
    final todaySummary =
        ref.watch(todaySummaryProvider).value ?? CashflowSummary.empty;
    final recentAsync = ref.watch(recentTransactionsProvider);
    final today = ref.watch(currentDayProvider);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DompetQ',
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            AppDateUtils.formatDayHeader(today),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: hide ? 'Tampilkan saldo' : 'Sembunyikan saldo',
                      onPressed: () => ref
                          .read(appPreferencesProvider.notifier)
                          .toggleHideBalance(),
                      icon: Icon(
                        hide
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Total Balance Hero Card
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              sliver: SliverToBoxAdapter(
                child: _TotalBalanceCard(
                  totalBalance: totalBalance,
                  hideBalance: hide,
                  onQuickExpense: () => TransactionSheet.show(
                    context,
                    initialType: TransactionTypes.expense,
                  ),
                  onQuickIncome: () => TransactionSheet.show(
                    context,
                    initialType: TransactionTypes.income,
                  ),
                  onQuickTransfer: () => TransactionSheet.show(
                    context,
                    initialType: TransactionTypes.transfer,
                  ),
                ),
              ),
            ),
            // Horizontal Wallets Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Dompet & Bank',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => context.push('/settings/wallets'),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Kelola'),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 112,
                child: walletsAsync.when(
                  data: (wallets) {
                    return ListView.builder(
                      controller: _walletsScrollController,
                      padding: const EdgeInsets.only(left: 20, right: 8),
                      scrollDirection: Axis.horizontal,
                      itemExtent: 180,
                      itemCount: wallets.length,
                      itemBuilder: (context, index) {
                        final w = wallets[index];
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: _WalletChipCard(
                            wallet: w,
                            hideBalance: hide,
                            onTap: () => TransactionSheet.show(
                              context,
                              initialType: TransactionTypes.expense,
                              initialWalletId: w.id,
                            ),
                          ),
                        );
                      },
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Gagal memuat: $e')),
                ),
              ),
            ),
            // Today Summary Card
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              sliver: SliverToBoxAdapter(
                child: _TodaySummaryCard(
                  summary: todaySummary,
                  hideBalance: hide,
                ),
              ),
            ),
            // Daily Spending Budget Card
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              sliver: SliverToBoxAdapter(
                child: _DailyBudgetCard(
                  dailyBudget: dailyBudget,
                  todayExpense: todaySummary.expense,
                  hideBalance: hide,
                  onEditBudget: () => showDailyBudgetDialog(context, ref),
                ),
              ),
            ),
            // Recent Transactions
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Transaksi Terakhir',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/history'),
                      child: const Text('Lihat semua'),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
              sliver: SliverToBoxAdapter(
                child: recentAsync.when(
                  data: (items) {
                    if (items.isEmpty) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 40,
                                color: colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Belum ada transaksi tercatat',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tekan tombol + Catat untuk mulai mencatat pengeluaran atau pemasukan hari ini.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            TransactionTile(
                              transaction: items[i],
                              hideAmount: hide,
                              showDate: !AppDateUtils.isSameDay(
                                items[i].occurredAtDateTime,
                                today,
                              ),
                              onTap: () => TransactionSheet.show(
                                context,
                                editingTransaction: items[i],
                              ),
                            ),
                            if (i < items.length - 1)
                              Divider(
                                height: 1,
                                indent: 68,
                                color: colorScheme.outlineVariant,
                              ),
                          ],
                        ],
                      ),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Gagal memuat transaksi: $e'),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalBalanceCard extends StatelessWidget {
  const _TotalBalanceCard({
    required this.totalBalance,
    required this.hideBalance,
    required this.onQuickExpense,
    required this.onQuickIncome,
    required this.onQuickTransfer,
  });

  final int totalBalance;
  final bool hideBalance;
  final VoidCallback onQuickExpense;
  final VoidCallback onQuickIncome;
  final VoidCallback onQuickTransfer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF115E59)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Total Saldo Aktif',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hideBalance
                ? 'Rp ••••••••'
                : CurrencyFormatter.format(totalBalance),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _QuickHeroAction(
                  icon: Icons.arrow_upward_rounded,
                  label: 'Keluar',
                  onTap: onQuickExpense,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickHeroAction(
                  icon: Icons.arrow_downward_rounded,
                  label: 'Masuk',
                  onTap: onQuickIncome,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickHeroAction(
                  icon: Icons.swap_horiz_rounded,
                  label: 'Transfer',
                  onTap: onQuickTransfer,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickHeroAction extends StatelessWidget {
  const _QuickHeroAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 16),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletChipCard extends StatelessWidget {
  const _WalletChipCard({
    required this.wallet,
    required this.hideBalance,
    required this.onTap,
  });

  final WalletBalance wallet;
  final bool hideBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(wallet.colorHex);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SizedBox(
      width: 168,
      child: Material(
        color: colorScheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        AppPalette.iconFor(wallet.iconCode),
                        color: color,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        wallet.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  hideBalance
                      ? 'Rp ••••••'
                      : CurrencyFormatter.format(wallet.currentBalance),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: wallet.currentBalance < 0
                        ? AppPalette.expense
                        : colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  wallet.isDefaultIncome
                      ? 'Default masuk'
                      : WalletTypes.label(wallet.type),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: wallet.isDefaultIncome
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: wallet.isDefaultIncome
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TodaySummaryCard extends StatelessWidget {
  const _TodaySummaryCard({
    required this.summary,
    required this.hideBalance,
  });

  final CashflowSummary summary;
  final bool hideBalance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final netColor =
        summary.net >= 0 ? AppPalette.income : AppPalette.expense;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Ringkasan Hari Ini',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: netColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      hideBalance
                          ? 'Net •••'
                          : 'Net ${CurrencyFormatter.format(summary.net, showSign: true)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: netColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _SummaryMetricBox(
                    label: 'Masuk',
                    amount: summary.income,
                    color: AppPalette.income,
                    icon: Icons.arrow_downward_rounded,
                    hide: hideBalance,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryMetricBox(
                    label: 'Keluar',
                    amount: summary.expense,
                    color: AppPalette.expense,
                    icon: Icons.arrow_upward_rounded,
                    hide: hideBalance,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetricBox extends StatelessWidget {
  const _SummaryMetricBox({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
    required this.hide,
  });

  final String label;
  final int amount;
  final Color color;
  final IconData icon;
  final bool hide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    hide ? '••••••' : CurrencyFormatter.format(amount),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyBudgetCard extends StatelessWidget {
  const _DailyBudgetCard({
    required this.dailyBudget,
    required this.todayExpense,
    required this.hideBalance,
    required this.onEditBudget,
  });

  final int dailyBudget;
  final int todayExpense;
  final bool hideBalance;
  final VoidCallback onEditBudget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (dailyBudget <= 0) {
      return Card(
        child: InkWell(
          onTap: onEditBudget,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.track_changes_rounded,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Atur Budget Jajan Harian',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Pantau sisa jatah jajanmu setiap hari',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final remaining = dailyBudget - todayExpense;
    final ratio = (todayExpense / dailyBudget).clamp(0.0, 1.0);
    final isOver = remaining < 0;
    final barColor = isOver
        ? AppPalette.expense
        : ratio >= 0.8
            ? AppPalette.warning
            : AppPalette.income;

    return Card(
      child: InkWell(
        onTap: onEditBudget,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Budget Jajan Harian',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hideBalance
                        ? '••••'
                        : 'Target ${CurrencyFormatter.formatCompact(dailyBudget)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 10,
                  backgroundColor: colorScheme.surfaceContainerLow,
                  color: barColor,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      hideBalance
                          ? 'Terpakai •••'
                          : 'Terpakai ${CurrencyFormatter.format(todayExpense)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hideBalance
                        ? '••••'
                        : isOver
                            ? 'Lewat ${CurrencyFormatter.format(remaining.abs())}'
                            : 'Sisa ${CurrencyFormatter.format(remaining)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: barColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
