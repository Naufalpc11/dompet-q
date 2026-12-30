import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_utils.dart';
import '../models/app_models.dart';

class TransactionRepository {
  TransactionRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  static const String _baseSelect = '''
    SELECT
      t.id,
      t.type,
      t.amount,
      t.wallet_id,
      w.name AS wallet_name,
      w.color_hex AS wallet_color_hex,
      t.to_wallet_id,
      tw.name AS to_wallet_name,
      tw.color_hex AS to_wallet_color_hex,
      t.category_id,
      c.name AS category_name,
      c.icon_code AS category_icon_code,
      c.color_hex AS category_color_hex,
      t.note,
      t.occurred_at,
      t.created_at,
      t.updated_at
    FROM transactions t
    INNER JOIN wallets w ON w.id = t.wallet_id
    LEFT JOIN wallets tw ON tw.id = t.to_wallet_id
    LEFT JOIN categories c ON c.id = t.category_id
  ''';

  Stream<List<TransactionDetail>> watchRecent({int limit = 5}) {
    final sql = '''
      $_baseSelect
      WHERE t.deleted_at IS NULL
      ORDER BY t.occurred_at DESC, t.created_at DESC
      LIMIT ?
    ''';

    return _db
        .customSelect(
          sql,
          variables: [Variable.withInt(limit)],
          readsFrom: {_db.transactions, _db.wallets, _db.categories},
        )
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  Stream<List<TransactionDetail>> watchFiltered(HistoryFilter filter) {
    final conditions = <String>['t.deleted_at IS NULL'];
    final variables = <Variable<Object>>[];

    final now = DateTime.now();
    switch (filter.period) {
      case HistoryPeriod.today:
        conditions.add('t.occurred_at >= ? AND t.occurred_at < ?');
        variables.add(Variable.withInt(AppDateUtils.startOfDayMs(now)));
        variables.add(Variable.withInt(AppDateUtils.endOfDayExclusiveMs(now)));
      case HistoryPeriod.week:
        conditions.add('t.occurred_at >= ? AND t.occurred_at < ?');
        variables.add(Variable.withInt(AppDateUtils.startOfWeekMs(now)));
        variables.add(Variable.withInt(AppDateUtils.endOfDayExclusiveMs(now)));
      case HistoryPeriod.month:
        conditions.add('t.occurred_at >= ? AND t.occurred_at < ?');
        variables.add(Variable.withInt(AppDateUtils.startOfMonthMs(now)));
        variables
            .add(Variable.withInt(AppDateUtils.endOfMonthExclusiveMs(now)));
      case HistoryPeriod.all:
        break;
    }

    if (filter.type != null && filter.type!.isNotEmpty) {
      conditions.add('t.type = ?');
      variables.add(Variable.withString(filter.type!));
    }

    if (filter.walletId != null && filter.walletId!.isNotEmpty) {
      conditions.add('(t.wallet_id = ? OR t.to_wallet_id = ?)');
      variables.add(Variable.withString(filter.walletId!));
      variables.add(Variable.withString(filter.walletId!));
    }

    final queryText = filter.query.trim().toLowerCase();
    if (queryText.isNotEmpty) {
      final likePattern = '%$queryText%';
      conditions.add(
        '(LOWER(t.note) LIKE ? OR LOWER(w.name) LIKE ? OR LOWER(COALESCE(tw.name, \'\')) LIKE ? OR LOWER(COALESCE(c.name, \'\')) LIKE ?)',
      );
      variables.add(Variable.withString(likePattern));
      variables.add(Variable.withString(likePattern));
      variables.add(Variable.withString(likePattern));
      variables.add(Variable.withString(likePattern));
    }

    final sql = '''
      $_baseSelect
      WHERE ${conditions.join(' AND ')}
      ORDER BY t.occurred_at DESC, t.created_at DESC
    ''';

    return _db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: {_db.transactions, _db.wallets, _db.categories},
        )
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  /// Cashflow summary excludes `transfer` transactions so inter-bank moves
  /// never inflate income or expense metrics.
  Stream<CashflowSummary> watchSummaryForRange({
    required int startMs,
    required int endMsExclusive,
  }) {
    const sql = '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS total_income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS total_expense
      FROM transactions
      WHERE deleted_at IS NULL
        AND occurred_at >= ?
        AND occurred_at < ?
    ''';

    return _db
        .customSelect(
          sql,
          variables: [
            Variable.withInt(startMs),
            Variable.withInt(endMsExclusive),
          ],
          readsFrom: {_db.transactions},
        )
        .watchSingle()
        .map(
          (row) => CashflowSummary(
            income: row.read<int>('total_income'),
            expense: row.read<int>('total_expense'),
          ),
        );
  }

  /// Inserts a transaction (and optional admin fee expense for transfers).
  /// Returns all created transaction IDs so Undo can revert them atomically.
  Future<List<String>> addTransaction({
    required String type,
    required int amount,
    required String walletId,
    String? toWalletId,
    String? categoryId,
    String note = '',
    required DateTime occurredAt,
    int transferAdminFee = 0,
  }) async {
    _validate(
      type: type,
      amount: amount,
      walletId: walletId,
      toWalletId: toWalletId,
    );
    if (transferAdminFee < 0) {
      throw ArgumentError('Biaya admin tidak boleh negatif.');
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final occurredMs = occurredAt.millisecondsSinceEpoch;
    final isTransfer = type == TransactionTypes.transfer;
    final createdIds = <String>[];

    await _db.transaction(() async {
      final mainId = _uuid.v4();
      await _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              id: mainId,
              type: type,
              amount: amount,
              walletId: walletId,
              toWalletId: Value(isTransfer ? toWalletId : null),
              categoryId: Value(isTransfer ? null : categoryId),
              note: Value(note.trim()),
              occurredAt: occurredMs,
              createdAt: now,
              updatedAt: now,
            ),
          );
      createdIds.add(mainId);

      if (isTransfer && transferAdminFee > 0) {
        final adminCategory = await (_db.select(_db.categories)
              ..where((c) => c.id.equals(SeedIds.catAdmin)))
            .getSingleOrNull();
        final feeId = _uuid.v4();
        final feeNote = note.trim().isEmpty
            ? 'Biaya admin transfer'
            : 'Admin transfer (${note.trim()})';

        await _db.into(_db.transactions).insert(
              TransactionsCompanion.insert(
                id: feeId,
                type: TransactionTypes.expense,
                amount: transferAdminFee,
                walletId: walletId,
                categoryId: Value(adminCategory?.id),
                note: Value(feeNote),
                occurredAt: occurredMs,
                createdAt: now + 1,
                updatedAt: now + 1,
              ),
            );
        createdIds.add(feeId);
      }
    });

    return createdIds;
  }

  Future<void> updateTransaction({
    required String id,
    required String type,
    required int amount,
    required String walletId,
    String? toWalletId,
    String? categoryId,
    String note = '',
    required DateTime occurredAt,
  }) async {
    _validate(
      type: type,
      amount: amount,
      walletId: walletId,
      toWalletId: toWalletId,
    );

    final isTransfer = type == TransactionTypes.transfer;
    final now = DateTime.now().millisecondsSinceEpoch;

    await (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        type: Value(type),
        amount: Value(amount),
        walletId: Value(walletId),
        toWalletId: Value(isTransfer ? toWalletId : null),
        categoryId: Value(isTransfer ? null : categoryId),
        note: Value(note.trim()),
        occurredAt: Value(occurredAt.millisecondsSinceEpoch),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> softDeleteMany(List<String> ids) async {
    if (ids.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.transactions)..where((t) => t.id.isIn(ids))).write(
      TransactionsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> restoreMany(List<String> ids) async {
    if (ids.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.transactions)..where((t) => t.id.isIn(ids))).write(
      TransactionsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(now),
      ),
    );
  }

  void _validate({
    required String type,
    required int amount,
    required String walletId,
    String? toWalletId,
  }) {
    if (!TransactionTypes.all.contains(type)) {
      throw ArgumentError('Tipe transaksi tidak valid.');
    }
    if (amount <= 0) {
      throw ArgumentError('Nominal harus lebih dari 0.');
    }
    if (type == TransactionTypes.transfer) {
      if (toWalletId == null || toWalletId.isEmpty) {
        throw ArgumentError('Pilih dompet tujuan transfer.');
      }
      if (toWalletId == walletId) {
        throw ArgumentError('Dompet asal dan tujuan tidak boleh sama.');
      }
    }
  }

  TransactionDetail _mapRow(QueryRow row) {
    return TransactionDetail(
      id: row.read<String>('id'),
      type: row.read<String>('type'),
      amount: row.read<int>('amount'),
      walletId: row.read<String>('wallet_id'),
      walletName: row.read<String>('wallet_name'),
      walletColorHex: row.read<int>('wallet_color_hex'),
      toWalletId: row.readNullable<String>('to_wallet_id'),
      toWalletName: row.readNullable<String>('to_wallet_name'),
      toWalletColorHex: row.readNullable<int>('to_wallet_color_hex'),
      categoryId: row.readNullable<String>('category_id'),
      categoryName: row.readNullable<String>('category_name'),
      categoryIconCode: row.readNullable<String>('category_icon_code'),
      categoryColorHex: row.readNullable<int>('category_color_hex'),
      note: row.read<String>('note'),
      occurredAt: row.read<int>('occurred_at'),
      createdAt: row.read<int>('created_at'),
      updatedAt: row.read<int>('updated_at'),
    );
  }

  /// Groups flat transactions (already sorted DESC) by local calendar day.
  static List<DayTransactionGroup> groupByDay(List<TransactionDetail> items) {
    final map = <DateTime, List<TransactionDetail>>{};
    for (final item in items) {
      final key = AppDateUtils.dateOnly(item.occurredAtDateTime);
      map.putIfAbsent(key, () => []).add(item);
    }

    final sortedKeys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return sortedKeys.map((date) {
      final dayItems = map[date]!;
      var income = 0;
      var expense = 0;
      for (final tx in dayItems) {
        if (tx.type == TransactionTypes.income) {
          income += tx.amount;
        } else if (tx.type == TransactionTypes.expense) {
          expense += tx.amount;
        }
      }
      return DayTransactionGroup(
        date: date,
        transactions: dayItems,
        summary: CashflowSummary(income: income, expense: expense),
      );
    }).toList();
  }
}
