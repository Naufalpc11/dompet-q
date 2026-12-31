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
  final ScrollController _scrollController = ScrollController();
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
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
    ref.listen<TabResetEvent>(tabResetProvider, (_, event) {
      if (event.tabIndex == 1 && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });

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
                hintText: 'Cari catatan, kategori, bank...',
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
          // Compact Filter Dropdown Row (Periode · Tipe · Dompet)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _FilterDropdown<HistoryPeriod>(
                    value: filter.period,
                    isActive: filter.period != HistoryPeriod.month,
                    items: HistoryPeriod.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) filterNotifier.setPeriod(val);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterDropdown<String>(
                    value: filter.type ?? '__all__',
                    isActive: filter.type != null,
                    items: const [
                      DropdownMenuItem(
                        value: '__all__',
                        child: Text(
                          'Semua Tipe',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: TransactionTypes.expense,
                        child: Text(
                          'Keluar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: TransactionTypes.income,
                        child: Text(
                          'Masuk',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: TransactionTypes.transfer,
                        child: Text(
                          'Transfer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val == null || val == '__all__') {
                        filterNotifier.setType(null);
                      } else {
                        filterNotifier.setType(val);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FilterDropdown<String>(
                    value: wallets.any((w) => w.id == filter.walletId)
                        ? filter.walletId!
                        : '__all__',
                    isActive: filter.walletId != null,
                    items: [
                      const DropdownMenuItem(
                        value: '__all__',
                        child: Text(
                          'Semua Bank',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ...wallets.map(
                        (w) => DropdownMenuItem(
                          value: w.id,
                          child: Text(
                            w.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val == null || val == '__all__') {
                        filterNotifier.setWallet(null);
                      } else {
                        filterNotifier.setWallet(val);
                      }
                    },
                  ),
                ),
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
                              controller: _scrollController,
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
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    this.isActive = false,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isActive
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? colorScheme.primary : colorScheme.outlineVariant,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          borderRadius: BorderRadius.circular(14),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color:
                isActive ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? colorScheme.primary : colorScheme.onSurface,
          ),
          items: items,
          onChanged: onChanged,
        ),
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
