import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/database/app_database.dart';
import '../models/app_models.dart';

class WalletRepository {
  WalletRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  static const String _balanceQuery = '''
    SELECT
      w.id,
      w.name,
      w.type,
      w.initial_balance,
      w.color_hex,
      w.icon_code,
      w.is_default_income,
      w.include_in_total,
      w.is_archived,
      w.sort_order,
      w.created_at,
      w.initial_balance + COALESCE(ledger.net_delta, 0) AS current_balance
    FROM wallets w
    LEFT JOIN (
      SELECT wallet_id, SUM(delta) AS net_delta
      FROM (
        SELECT
          wallet_id,
          CASE WHEN type = 'income' THEN amount ELSE -amount END AS delta
        FROM transactions
        WHERE deleted_at IS NULL
        UNION ALL
        SELECT
          to_wallet_id AS wallet_id,
          amount AS delta
        FROM transactions
        WHERE deleted_at IS NULL
          AND type = 'transfer'
          AND to_wallet_id IS NOT NULL
      )
      GROUP BY wallet_id
    ) ledger ON ledger.wallet_id = w.id
  ''';

  Stream<List<WalletBalance>> watchWallets({bool includeArchived = false}) {
    final whereClause = includeArchived ? '' : 'WHERE w.is_archived = 0';
    final sql = '''
      $_balanceQuery
      $whereClause
      ORDER BY w.is_archived ASC, w.sort_order ASC, w.created_at ASC
    ''';

    return _db
        .customSelect(sql, readsFrom: {_db.wallets, _db.transactions})
        .watch()
        .map((rows) => rows.map(_mapRow).toList());
  }

  Future<WalletBalance?> getWalletById(String id) async {
    final sql = '''
      $_balanceQuery
      WHERE w.id = ?
      LIMIT 1
    ''';
    final row = await _db
        .customSelect(
          sql,
          variables: [Variable.withString(id)],
          readsFrom: {_db.wallets, _db.transactions},
        )
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  Future<bool> existsByName({
    required String name,
    String? excludeId,
  }) async {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final rows = await _db.select(_db.wallets).get();
    return rows.any(
      (w) => w.id != excludeId && w.name.trim().toLowerCase() == normalized,
    );
  }

  Future<String> createWallet({
    required String name,
    required String type,
    required int initialBalance,
    required int colorHex,
    required String iconCode,
    bool isDefaultIncome = false,
    bool includeInTotal = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Nama dompet tidak boleh kosong.');
    }
    if (await existsByName(name: trimmed)) {
      throw StateError('Dompet "$trimmed" sudah ada.');
    }

    final id = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;

    await _db.transaction(() async {
      final maxRow = await _db.customSelect(
        'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM wallets',
      ).getSingle();
      final nextOrder = maxRow.read<int>('max_order') + 1;

      if (isDefaultIncome) {
        await _db.update(_db.wallets).write(
              const WalletsCompanion(isDefaultIncome: Value(false)),
            );
      }

      await _db.into(_db.wallets).insert(
            WalletsCompanion.insert(
              id: id,
              name: trimmed,
              type: type,
              initialBalance: Value(initialBalance),
              colorHex: colorHex,
              iconCode: iconCode,
              isDefaultIncome: Value(isDefaultIncome),
              includeInTotal: Value(includeInTotal),
              isArchived: const Value(false),
              sortOrder: Value(nextOrder),
              createdAt: now,
            ),
          );
    });

    return id;
  }

  Future<void> updateWallet({
    required String id,
    required String name,
    required String type,
    required int initialBalance,
    required int colorHex,
    required String iconCode,
    required bool isDefaultIncome,
    required bool includeInTotal,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Nama dompet tidak boleh kosong.');
    }
    if (await existsByName(name: trimmed, excludeId: id)) {
      throw StateError('Dompet "$trimmed" sudah ada.');
    }

    await _db.transaction(() async {
      if (isDefaultIncome) {
        await _db.update(_db.wallets).write(
              const WalletsCompanion(isDefaultIncome: Value(false)),
            );
      }

      await (_db.update(_db.wallets)..where((w) => w.id.equals(id))).write(
        WalletsCompanion(
          name: Value(trimmed),
          type: Value(type),
          initialBalance: Value(initialBalance),
          colorHex: Value(colorHex),
          iconCode: Value(iconCode),
          isDefaultIncome: Value(isDefaultIncome),
          includeInTotal: Value(includeInTotal),
        ),
      );
    });
  }

  Future<void> setDefaultIncome(String walletId) async {
    await _db.transaction(() async {
      await _db.update(_db.wallets).write(
            const WalletsCompanion(isDefaultIncome: Value(false)),
          );
      await (_db.update(_db.wallets)..where((w) => w.id.equals(walletId)))
          .write(const WalletsCompanion(isDefaultIncome: Value(true)));
    });
  }

  /// Persists custom display order across Dashboard, Manage Wallets, Input Sheet,
  /// and History filter dropdowns.
  Future<void> reorderWallets(List<String> orderedWalletIds) async {
    if (orderedWalletIds.isEmpty) return;
    await _db.transaction(() async {
      for (var i = 0; i < orderedWalletIds.length; i++) {
        await (_db.update(_db.wallets)
              ..where((w) => w.id.equals(orderedWalletIds[i])))
            .write(WalletsCompanion(sortOrder: Value(i)));
      }
    });
  }

  Future<void> archiveWallet(
    String walletId, {
    String? moveRemainingBalanceToWalletId,
  }) async {
    await _db.transaction(() async {
      final activeWallets = await (_db.select(_db.wallets)
            ..where((w) => w.isArchived.equals(false))
            ..orderBy([(w) => OrderingTerm.asc(w.createdAt)]))
          .get();

      if (activeWallets.length <= 1) {
        throw StateError('Minimal harus ada 1 dompet aktif.');
      }

      final target = activeWallets.where((w) => w.id == walletId).firstOrNull;
      if (target == null) return;

      if (moveRemainingBalanceToWalletId != null) {
        if (moveRemainingBalanceToWalletId == walletId) {
          throw ArgumentError('Dompet tujuan harus berbeda.');
        }
        final destination = activeWallets
            .where((w) => w.id == moveRemainingBalanceToWalletId)
            .firstOrNull;
        if (destination == null) {
          throw StateError('Dompet tujuan tidak ditemukan atau sudah diarsip.');
        }

        final currentWallet = await getWalletById(walletId);
        final remaining = currentWallet?.currentBalance ?? 0;
        if (remaining > 0) {
          final now = DateTime.now().millisecondsSinceEpoch;
          await _db.into(_db.transactions).insert(
                TransactionsCompanion.insert(
                  id: _uuid.v4(),
                  type: TransactionTypes.transfer,
                  amount: remaining,
                  walletId: walletId,
                  toWalletId: Value(moveRemainingBalanceToWalletId),
                  categoryId: const Value(null),
                  note: Value(
                    'Pindah sisa saldo sebelum arsip (${target.name})',
                  ),
                  occurredAt: now,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }

      await (_db.update(_db.wallets)..where((w) => w.id.equals(walletId)))
          .write(
        const WalletsCompanion(
          isArchived: Value(true),
          isDefaultIncome: Value(false),
        ),
      );

      if (target.isDefaultIncome) {
        final fallback = activeWallets.firstWhere((w) => w.id != walletId);
        await (_db.update(_db.wallets)..where((w) => w.id.equals(fallback.id)))
            .write(const WalletsCompanion(isDefaultIncome: Value(true)));
      }
    });
  }

  Future<void> restoreWallet(String walletId) async {
    await (_db.update(_db.wallets)..where((w) => w.id.equals(walletId))).write(
      const WalletsCompanion(isArchived: Value(false)),
    );
  }

  /// Counts direct vs transfer transactions referencing [walletId]
  /// (including soft-deleted rows) so deletion never violates foreign keys.
  Future<WalletTransactionImpact> getWalletTransactionImpact(
    String walletId,
  ) async {
    final row = await _db.customSelect(
      '''
      SELECT
        COUNT(*) AS total_cnt,
        COALESCE(SUM(CASE WHEN type = 'transfer' THEN 1 ELSE 0 END), 0) AS transfer_cnt
      FROM transactions
      WHERE wallet_id = ? OR to_wallet_id = ?
      ''',
      variables: [
        Variable.withString(walletId),
        Variable.withString(walletId),
      ],
      readsFrom: {_db.transactions},
    ).getSingle();

    final total = row.read<int>('total_cnt');
    final transfers = row.read<int>('transfer_cnt');
    return WalletTransactionImpact(
      totalCount: total,
      directCount: total - transfers,
      transferCount: transfers,
    );
  }

  /// Counts all transactions referencing [walletId] (including soft-deleted rows).
  Future<int> countTransactionsForWallet(String walletId) async {
    final impact = await getWalletTransactionImpact(walletId);
    return impact.totalCount;
  }

  /// Permanently deletes a wallet inside a single atomic DB transaction.
  ///
  /// - When [moveRemainingBalanceToWalletId] is set and the wallet has a
  ///   positive balance, an income transaction is recorded on the destination
  ///   wallet so total money is conserved after deletion.
  /// - When [preserveOtherWalletsOnTransfer] is true (fintech best practice),
  ///   transfers involving this wallet are converted to regular income/expense
  ///   entries on the surviving wallet so the surviving wallet's balance stays
  ///   100% consistent with real bank statements.
  Future<void> deleteWalletPermanently(
    String walletId, {
    bool deleteTransactions = false,
    bool preserveOtherWalletsOnTransfer = true,
    String? moveRemainingBalanceToWalletId,
  }) async {
    await _db.transaction(() async {
      final target = await (_db.select(_db.wallets)
            ..where((w) => w.id.equals(walletId)))
          .getSingleOrNull();
      if (target == null) return;

      final activeWallets = await (_db.select(_db.wallets)
            ..where((w) => w.isArchived.equals(false))
            ..orderBy([(w) => OrderingTerm.asc(w.createdAt)]))
          .get();

      if (!target.isArchived && activeWallets.length <= 1) {
        throw StateError('Minimal harus ada 1 dompet aktif.');
      }

      final impact = await getWalletTransactionImpact(walletId);
      if (impact.totalCount > 0 && !deleteTransactions) {
        throw StateError(
          'Dompet masih memiliki ${impact.totalCount} transaksi. Arsipkan saja atau hapus beserta transaksinya.',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;

      // Step 1: Optionally move remaining positive balance to another wallet.
      if (moveRemainingBalanceToWalletId != null) {
        if (moveRemainingBalanceToWalletId == walletId) {
          throw ArgumentError('Dompet tujuan harus berbeda.');
        }
        final destination = await (_db.select(_db.wallets)
              ..where((w) => w.id.equals(moveRemainingBalanceToWalletId)))
            .getSingleOrNull();
        if (destination == null) {
          throw StateError('Dompet tujuan tidak ditemukan.');
        }

        final currentWallet = await getWalletById(walletId);
        final remaining = currentWallet?.currentBalance ?? 0;
        if (remaining > 0) {
          final incOther = await (_db.select(_db.categories)
                ..where((c) => c.id.equals(SeedIds.catIncomeOther)))
              .getSingleOrNull();
          await _db.into(_db.transactions).insert(
                TransactionsCompanion.insert(
                  id: _uuid.v4(),
                  type: TransactionTypes.income,
                  amount: remaining,
                  walletId: moveRemainingBalanceToWalletId,
                  categoryId: Value(incOther?.id),
                  note: Value('Sisa saldo dari ${target.name} (dihapus)'),
                  occurredAt: now,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }

      // Step 2: Handle transfers involving this wallet.
      final transfers = await (_db.select(_db.transactions)
            ..where(
              (t) =>
                  t.type.equals(TransactionTypes.transfer) &
                  (t.walletId.equals(walletId) |
                      t.toWalletId.equals(walletId)),
            ))
          .get();

      if (transfers.isNotEmpty) {
        if (preserveOtherWalletsOnTransfer) {
          final incOther = await (_db.select(_db.categories)
                ..where((c) => c.id.equals(SeedIds.catIncomeOther)))
              .getSingleOrNull();
          final expOther = await (_db.select(_db.categories)
                ..where((c) => c.id.equals(SeedIds.catExpenseOther)))
              .getSingleOrNull();

          for (final tx in transfers) {
            final isOutgoing = tx.walletId == walletId;
            final otherWalletId = isOutgoing ? tx.toWalletId : tx.walletId;

            if (otherWalletId == null || otherWalletId == walletId) {
              await (_db.delete(_db.transactions)
                    ..where((t) => t.id.equals(tx.id)))
                  .go();
              continue;
            }

            final baseLabel = isOutgoing
                ? 'Transfer dari ${target.name} (dihapus)'
                : 'Transfer ke ${target.name} (dihapus)';
            final trimmedNote = tx.note.trim();
            final newNote =
                trimmedNote.isEmpty ? baseLabel : '$trimmedNote · $baseLabel';

            await (_db.update(_db.transactions)
                  ..where((t) => t.id.equals(tx.id)))
                .write(
              TransactionsCompanion(
                type: Value(
                  isOutgoing
                      ? TransactionTypes.income
                      : TransactionTypes.expense,
                ),
                walletId: Value(otherWalletId),
                toWalletId: const Value(null),
                categoryId: Value(
                  isOutgoing ? incOther?.id : expOther?.id,
                ),
                note: Value(newNote),
                updatedAt: Value(now),
              ),
            );
          }
        } else {
          await (_db.delete(_db.transactions)
                ..where(
                  (t) =>
                      t.type.equals(TransactionTypes.transfer) &
                      (t.walletId.equals(walletId) |
                          t.toWalletId.equals(walletId)),
                ))
              .go();
        }
      }

      // Step 3: Delete direct income/expense transactions owned by this wallet.
      await (_db.delete(_db.transactions)
            ..where(
              (t) =>
                  t.walletId.equals(walletId) | t.toWalletId.equals(walletId),
            ))
          .go();

      // Step 4: Delete the wallet row.
      await (_db.delete(_db.wallets)..where((w) => w.id.equals(walletId))).go();

      // Step 5: Promote another active wallet if default income was deleted.
      if (target.isDefaultIncome) {
        final fallback =
            activeWallets.where((w) => w.id != walletId).firstOrNull;
        if (fallback != null) {
          await (_db.update(_db.wallets)
                ..where((w) => w.id.equals(fallback.id)))
              .write(const WalletsCompanion(isDefaultIncome: Value(true)));
        }
      }
    });
  }

  /// Creates an adjustment transaction so `currentBalance` matches [targetBalance].
  /// Returns the created transaction ID, or `null` if no difference exists.
  Future<String?> reconcileBalance({
    required String walletId,
    required int targetBalance,
    String note = 'Penyesuaian saldo',
  }) async {
    return _db.transaction(() async {
      final wallet = await getWalletById(walletId);
      if (wallet == null) {
        throw StateError('Dompet tidak ditemukan.');
      }

      final diff = targetBalance - wallet.currentBalance;
      if (diff == 0) return null;

      final isIncome = diff > 0;
      final categoryId =
          isIncome ? SeedIds.catAdjustmentInc : SeedIds.catAdjustmentExp;
      final categoryExists = await (_db.select(_db.categories)
            ..where((c) => c.id.equals(categoryId)))
          .getSingleOrNull();

      final txId = _uuid.v4();
      final now = DateTime.now().millisecondsSinceEpoch;

      await _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              id: txId,
              type: isIncome
                  ? TransactionTypes.income
                  : TransactionTypes.expense,
              amount: diff.abs(),
              walletId: walletId,
              categoryId: Value(categoryExists == null ? null : categoryId),
              note: Value(note.trim().isEmpty ? 'Penyesuaian saldo' : note.trim()),
              occurredAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      return txId;
    });
  }

  WalletBalance _mapRow(QueryRow row) {
    return WalletBalance(
      id: row.read<String>('id'),
      name: row.read<String>('name'),
      type: row.read<String>('type'),
      initialBalance: row.read<int>('initial_balance'),
      currentBalance: row.read<int>('current_balance'),
      colorHex: row.read<int>('color_hex'),
      iconCode: row.read<String>('icon_code'),
      isDefaultIncome: row.read<bool>('is_default_income'),
      includeInTotal: row.read<bool>('include_in_total'),
      isArchived: row.read<bool>('is_archived'),
      sortOrder: row.read<int>('sort_order'),
      createdAt: row.read<int>('created_at'),
    );
  }
}
