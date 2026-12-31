/// Clean domain models consumed by repositories, providers, and UI widgets.
class WalletBalance {
  const WalletBalance({
    required this.id,
    required this.name,
    required this.type,
    required this.initialBalance,
    required this.currentBalance,
    required this.colorHex,
    required this.iconCode,
    required this.isDefaultIncome,
    required this.includeInTotal,
    required this.isArchived,
    required this.sortOrder,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String type;
  final int initialBalance;
  final int currentBalance;
  final int colorHex;
  final String iconCode;
  final bool isDefaultIncome;
  final bool includeInTotal;
  final bool isArchived;
  final int sortOrder;
  final int createdAt;
}

class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.name,
    required this.type,
    required this.iconCode,
    required this.colorHex,
    required this.isArchived,
  });

  final String id;
  final String name;
  final String type;
  final String iconCode;
  final int colorHex;
  final bool isArchived;
}

class TransactionDetail {
  const TransactionDetail({
    required this.id,
    required this.type,
    required this.amount,
    required this.walletId,
    required this.walletName,
    required this.walletColorHex,
    this.toWalletId,
    this.toWalletName,
    this.toWalletColorHex,
    this.categoryId,
    this.categoryName,
    this.categoryIconCode,
    this.categoryColorHex,
    required this.note,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String type;
  final int amount;
  final String walletId;
  final String walletName;
  final int walletColorHex;
  final String? toWalletId;
  final String? toWalletName;
  final int? toWalletColorHex;
  final String? categoryId;
  final String? categoryName;
  final String? categoryIconCode;
  final int? categoryColorHex;
  final String note;
  final int occurredAt;
  final int createdAt;
  final int updatedAt;

  DateTime get occurredAtDateTime =>
      DateTime.fromMillisecondsSinceEpoch(occurredAt).toLocal();
}

class CashflowSummary {
  const CashflowSummary({required this.income, required this.expense});

  final int income;
  final int expense;

  int get net => income - expense;

  static const CashflowSummary empty = CashflowSummary(income: 0, expense: 0);
}

enum HistoryPeriod {
  today('Hari Ini'),
  week('Minggu Ini'),
  month('Bulan Ini'),
  all('Semua');

  const HistoryPeriod(this.label);
  final String label;
}

class HistoryFilter {
  const HistoryFilter({
    this.period = HistoryPeriod.month,
    this.type,
    this.walletId,
    this.query = '',
  });

  final HistoryPeriod period;

  /// Null means all types (`expense` / `income` / `transfer`).
  final String? type;

  /// Null means all wallets.
  final String? walletId;

  final String query;

  HistoryFilter copyWith({
    HistoryPeriod? period,
    String? type,
    bool clearType = false,
    String? walletId,
    bool clearWallet = false,
    String? query,
  }) {
    return HistoryFilter(
      period: period ?? this.period,
      type: clearType ? null : (type ?? this.type),
      walletId: clearWallet ? null : (walletId ?? this.walletId),
      query: query ?? this.query,
    );
  }
}

class DayTransactionGroup {
  const DayTransactionGroup({
    required this.date,
    required this.transactions,
    required this.summary,
  });

  final DateTime date;
  final List<TransactionDetail> transactions;
  final CashflowSummary summary;
}

class BackupPreview {
  const BackupPreview({
    required this.version,
    required this.exportedAt,
    required this.walletCount,
    required this.categoryCount,
    required this.transactionCount,
    required this.rawData,
  });

  final int version;
  final String exportedAt;
  final int walletCount;
  final int categoryCount;
  final int transactionCount;
  final Map<String, dynamic> rawData;
}

/// Summary of transactions referencing a wallet before archival or deletion.
class WalletTransactionImpact {
  const WalletTransactionImpact({
    required this.totalCount,
    required this.directCount,
    required this.transferCount,
  });

  /// All transactions referencing this wallet (including soft-deleted rows).
  final int totalCount;

  /// Direct income/expense transactions belonging to this wallet.
  final int directCount;

  /// Transfer transactions where this wallet is source or destination.
  final int transferCount;

  bool get isEmpty => totalCount == 0;
}
