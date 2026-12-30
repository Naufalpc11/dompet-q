import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/app_models.dart';
import '../../../core/widgets/transaction_tile.dart';
import '../../transaction/views/transaction_sheet.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    if (value.isEmpty) {
      ref.read(historyFilterProvider.notifier).setQuery('');
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) {
        ref.read(historyFilterProvider.notifier).setQuery(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final filter = ref.watch(historyFilterProvider);
    final filterNotifier = ref.read(historyFilterProvider.notifier);
    final wallets = ref.watch(activeWalletsProvider).value ?? const [];
    final hide = ref.watch(
      appPreferencesProvider.select((p) => p.hideBalance),
    );
    final groupedAsync = ref.watch(groupedHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: [
          if (filter.type != null ||
              filter.walletId != null ||
              filter.query.isNotEmpty ||
              filter.period != HistoryPeriod.month)
            TextButton(
              onPressed: () {
                _searchDebounce?.cancel();
                _searchController.clear();
                filterNotifier.resetFilters();
              },
              child: const Text('Reset'),
            ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Cari catatan, kategori, atau bank...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: filter.query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _searchController.clear();
                          filterNotifier.setQuery('');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      )
                    : null,
              ),
            ),
          ),
          // Period Chips
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: HistoryPeriod.values.map((period) {
                final selected = filter.period == period;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    selected: selected,
                    label: Text(period.label),
                    onSelected: (_) => filterNotifier.setPeriod(period),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          // Type & Wallet Filter Row
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _buildTypeChip(
                  label: 'Semua Tipe',
                  selected: filter.type == null,
                  onSelected: () => filterNotifier.setType(null),
                ),
                _buildTypeChip(
                  label: 'Keluar',
                  selected: filter.type == TransactionTypes.expense,
                  onSelected: () =>
                      filterNotifier.setType(TransactionTypes.expense),
                ),
                _buildTypeChip(
                  label: 'Masuk',
                  selected: filter.type == TransactionTypes.income,
                  onSelected: () =>
                      filterNotifier.setType(TransactionTypes.income),
                ),
                _buildTypeChip(
                  label: 'Transfer',
                  selected: filter.type == TransactionTypes.transfer,
                  onSelected: () =>
                      filterNotifier.setType(TransactionTypes.transfer),
                ),
                if (wallets.isNotEmpty) ...[
                  const VerticalDivider(width: 16, indent: 8, endIndent: 8),
                  for (final w in wallets)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: filter.walletId == w.id,
                        label: Text(w.name),
                        onSelected: (val) =>
                            filterNotifier.setWallet(val ? w.id : null),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Grouped History List
          Expanded(
            child: groupedAsync.when(
              data: (data) {
                final totalIncome = data.summary.income;
                final totalExpense = data.summary.expense;
                final groups = data.groups;

                return Column(
                  children: [
                    // Filtered Period Summary Strip
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _MiniTotal(
                                label: 'Masuk',
                                amount: totalIncome,
                                color: AppPalette.income,
                                hide: hide,
                              ),
                            ),
                            Expanded(
                              child: _MiniTotal(
                                label: 'Keluar',
                                amount: totalExpense,
                                color: AppPalette.expense,
                                hide: hide,
                              ),
                            ),
                            Expanded(
                              child: _MiniTotal(
                                label: 'Selisih',
                                amount: totalIncome - totalExpense,
                                color: (totalIncome - totalExpense) >= 0
                                    ? AppPalette.income
                                    : AppPalette.expense,
                                hide: hide,
                                showSign: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: groups.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_off_rounded,
                                      size: 46,
                                      color: colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.45),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Tidak ada transaksi ditemukan',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Coba ubah filter periode atau kata kunci pencarian.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                              itemCount: groups.length,
                              itemBuilder: (context, index) {
                                final group = groups[index];
                                final dayNet = group.summary.net;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                AppDateUtils.formatDayHeader(
                                                  group.date,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            if (group.summary.income > 0 ||
                                                group.summary.expense > 0) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                hide
                                                    ? '••••'
                                                    : CurrencyFormatter.format(
                                                        dayNet,
                                                        showSign: true,
                                                      ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: dayNet >= 0
                                                      ? AppPalette.income
                                                      : AppPalette.expense,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      Card(
                                        child: Column(
                                          children: [
                                            for (var i = 0;
                                                i < group.transactions.length;
                                                i++) ...[
                                              TransactionTile(
                                                transaction:
                                                    group.transactions[i],
                                                hideAmount: hide,
                                                onTap: () =>
                                                    TransactionSheet.show(
                                                  context,
                                                  editingTransaction:
                                                      group.transactions[i],
                                                ),
                                              ),
                                              if (i <
                                                  group.transactions.length - 1)
                                                Divider(
                                                  height: 1,
                                                  indent: 68,
                                                  color: colorScheme
                                                      .outlineVariant,
                                                ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Gagal memuat riwayat: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        label: Text(label),
        onSelected: (_) => onSelected(),
      ),
    );
  }
}

class _MiniTotal extends StatelessWidget {
  const _MiniTotal({
    required this.label,
    required this.amount,
    required this.color,
    required this.hide,
    this.showSign = false,
  });

  final String label;
  final int amount;
  final Color color;
  final bool hide;
  final bool showSign;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          hide
              ? '••••'
              : CurrencyFormatter.format(amount, showSign: showSign),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
