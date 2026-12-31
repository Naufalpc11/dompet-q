import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/database/app_database.dart';
import '../core/utils/date_utils.dart';
import '../data/models/app_models.dart';
import '../data/models/preferences_state.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/preferences_repository.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/repositories/wallet_repository.dart';
import '../data/services/app_lock_service.dart';
import '../data/services/backup_service.dart';

/// Overridden in `main()` after `SharedPreferences.getInstance()`.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  return PreferencesRepository(ref.watch(sharedPreferencesProvider));
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return WalletRepository(ref.watch(appDatabaseProvider));
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(appDatabaseProvider));
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(ref.watch(appDatabaseProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(appDatabaseProvider),
    ref.watch(preferencesRepositoryProvider),
  );
});

final appLockServiceProvider = Provider<AppLockService>((ref) {
  return AppLockService();
});

/// Tracks the current local calendar day so summaries stay accurate if the app
/// remains open across midnight and resumes on the next day.
class CurrentDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => AppDateUtils.dateOnly(DateTime.now());

  void refresh() {
    final today = AppDateUtils.dateOnly(DateTime.now());
    if (today != state) {
      state = today;
    }
  }
}

final currentDayProvider = NotifierProvider<CurrentDayNotifier, DateTime>(
  CurrentDayNotifier.new,
);

/// Mutable user preferences backed by SharedPreferences.
class AppPreferencesNotifier extends Notifier<AppPreferencesState> {
  @override
  AppPreferencesState build() {
    return ref.watch(preferencesRepositoryProvider).load();
  }

  void reload() {
    state = ref.read(preferencesRepositoryProvider).load();
  }

  Future<void> setDailyBudget(int amount) async {
    final sanitized = amount < 0 ? 0 : amount;
    await ref.read(preferencesRepositoryProvider).setDailyBudget(sanitized);
    state = state.copyWith(dailyBudget: sanitized);
  }

  Future<void> toggleHideBalance() async {
    final next = !state.hideBalance;
    await ref.read(preferencesRepositoryProvider).setHideBalance(next);
    state = state.copyWith(hideBalance: next);
  }

  Future<void> setLastExpenseWalletId(String walletId) async {
    await ref
        .read(preferencesRepositoryProvider)
        .setLastExpenseWalletId(walletId);
    state = state.copyWith(lastExpenseWalletId: walletId);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(preferencesRepositoryProvider).setThemeMode(mode);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setAppLockEnabled(bool value) async {
    await ref.read(preferencesRepositoryProvider).setAppLockEnabled(value);
    state = state.copyWith(
      appLockEnabled: value,
      appLockPromptDismissed: value ? true : state.appLockPromptDismissed,
    );
    if (value) {
      await ref
          .read(preferencesRepositoryProvider)
          .setAppLockPromptDismissed(true);
    }
  }

  Future<void> setAppLockPromptDismissed(bool value) async {
    await ref
        .read(preferencesRepositoryProvider)
        .setAppLockPromptDismissed(value);
    state = state.copyWith(appLockPromptDismissed: value);
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferencesState>(
  AppPreferencesNotifier.new,
);

/// Active wallets with live calculated balances.
final activeWalletsProvider = StreamProvider<List<WalletBalance>>((ref) {
  return ref.watch(walletRepositoryProvider).watchWallets();
});

/// All wallets including archived ones (used on Wallet Management screen).
final allWalletsProvider = StreamProvider<List<WalletBalance>>((ref) {
  return ref
      .watch(walletRepositoryProvider)
      .watchWallets(includeArchived: true);
});

/// Total balance across active wallets where `includeInTotal` is true.
final totalBalanceProvider = Provider<int>((ref) {
  final wallets = ref.watch(activeWalletsProvider).value ?? const [];
  return wallets
      .where((w) => w.includeInTotal)
      .fold<int>(0, (sum, w) => sum + w.currentBalance);
});

/// Active categories.
final activeCategoriesProvider = StreamProvider<List<CategoryModel>>((ref) {
  return ref.watch(categoryRepositoryProvider).watchCategories();
});

/// All categories including archived ones.
final allCategoriesProvider = StreamProvider<List<CategoryModel>>((ref) {
  return ref
      .watch(categoryRepositoryProvider)
      .watchCategories(includeArchived: true);
});

/// Today's local income & expense summary (transfers excluded).
final todaySummaryProvider = StreamProvider<CashflowSummary>((ref) {
  final today = ref.watch(currentDayProvider);
  return ref.watch(transactionRepositoryProvider).watchSummaryForRange(
        startMs: AppDateUtils.startOfDayMs(today),
        endMsExclusive: AppDateUtils.endOfDayExclusiveMs(today),
      );
});

/// Recent transactions shown on the dashboard.
final recentTransactionsProvider =
    StreamProvider<List<TransactionDetail>>((ref) {
  return ref.watch(transactionRepositoryProvider).watchRecent(limit: 5);
});

/// Filter state for the History tab.
class HistoryFilterNotifier extends Notifier<HistoryFilter> {
  @override
  HistoryFilter build() => const HistoryFilter();

  void setPeriod(HistoryPeriod period) => state = state.copyWith(period: period);

  void setType(String? type) => state =
      type == null ? state.copyWith(clearType: true) : state.copyWith(type: type);

  void setWallet(String? walletId) => state = walletId == null
      ? state.copyWith(clearWallet: true)
      : state.copyWith(walletId: walletId);

  void setQuery(String query) => state = state.copyWith(query: query);

  void resetFilters() => state = const HistoryFilter();
}

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, HistoryFilter>(
  HistoryFilterNotifier.new,
);

/// Pre-grouped and summed history snapshot so UI rebuilds (e.g. toggling
/// balance visibility) never recompute grouping or totals.
class GroupedHistoryData {
  const GroupedHistoryData({
    required this.groups,
    required this.summary,
  });

  final List<DayTransactionGroup> groups;
  final CashflowSummary summary;
}

/// Filtered transaction stream for the History tab.
final filteredTransactionsProvider =
    StreamProvider<List<TransactionDetail>>((ref) {
  final filter = ref.watch(historyFilterProvider);
  return ref.watch(transactionRepositoryProvider).watchFiltered(filter);
});

/// Memoized grouped history derived from [filteredTransactionsProvider].
final groupedHistoryProvider = Provider<AsyncValue<GroupedHistoryData>>((ref) {
  final asyncItems = ref.watch(filteredTransactionsProvider);
  return asyncItems.whenData((items) {
    var totalIncome = 0;
    var totalExpense = 0;
    for (final tx in items) {
      if (tx.type == TransactionTypes.income) {
        totalIncome += tx.amount;
      } else if (tx.type == TransactionTypes.expense) {
        totalExpense += tx.amount;
      }
    }
    return GroupedHistoryData(
      groups: TransactionRepository.groupByDay(items),
      summary: CashflowSummary(income: totalIncome, expense: totalExpense),
    );
  });
});

/// Emits a monotonic tick whenever the user switches to (or re-taps) a
/// bottom navigation tab so each screen cleanly resets to top/default position.
class TabResetEvent {
  const TabResetEvent({required this.tabIndex, required this.tick});
  final int tabIndex;
  final int tick;
}

class TabResetNotifier extends Notifier<TabResetEvent> {
  @override
  TabResetEvent build() => const TabResetEvent(tabIndex: 0, tick: 0);

  void trigger(int tabIndex) {
    state = TabResetEvent(tabIndex: tabIndex, tick: state.tick + 1);
  }
}

final tabResetProvider = NotifierProvider<TabResetNotifier, TabResetEvent>(
  TabResetNotifier.new,
);
