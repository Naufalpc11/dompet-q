import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../constants/app_constants.dart';

part 'app_database.g.dart';

/// Wallets / bank accounts / e-wallets / cash accounts.
class Wallets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => text()(); // bank | ewallet | cash
  IntColumn get initialBalance => integer().withDefault(const Constant(0))();
  IntColumn get colorHex => integer()();
  TextColumn get iconCode => text()();
  BoolColumn get isDefaultIncome =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get includeInTotal =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Income and expense categories.
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => text()(); // expense | income
  TextColumn get iconCode => text()();
  IntColumn get colorHex => integer()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Append/edit-friendly ledger table.
/// Balances are always derived from `initialBalance` + non-deleted transactions.
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()(); // expense | income | transfer
  IntColumn get amount => integer()(); // Always positive IDR integer
  TextColumn get walletId => text().references(Wallets, #id)();
  TextColumn get toWalletId => text().nullable().references(Wallets, #id)();
  TextColumn get categoryId => text().nullable().references(Categories, #id)();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get occurredAt => integer()(); // Local-friendly epoch ms
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()(); // Soft delete

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Wallets, Categories, Transactions])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'dompetq_db',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedInitialData();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(wallets, wallets.sortOrder);
            // Backfill sort_order sequentially matching the legacy order.
            final existing = await customSelect(
              'SELECT id FROM wallets ORDER BY is_archived ASC, is_default_income DESC, created_at ASC',
            ).get();
            for (var i = 0; i < existing.length; i++) {
              final id = existing[i].read<String>('id');
              await customStatement(
                'UPDATE wallets SET sort_order = ? WHERE id = ?',
                [i, id],
              );
            }
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          // Tune SQLite for fast, low-overhead local mobile reads & writes.
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement('PRAGMA synchronous = NORMAL');
          await customStatement('PRAGMA temp_store = MEMORY');
          await customStatement('PRAGMA cache_size = -8000');
          // Covering indexes for daily summary, history feed, and ledger math.
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_tx_deleted_occurred '
            'ON transactions (deleted_at, occurred_at DESC)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_tx_deleted_type_wallet '
            'ON transactions (deleted_at, type, wallet_id)',
          );
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_tx_to_wallet '
            'ON transactions (to_wallet_id, deleted_at)',
          );
        },
      );

  Future<void> _seedInitialData() async {
    final now = DateTime.now().millisecondsSinceEpoch;

    await batch((batch) {
      batch.insertAllOnConflictUpdate(wallets, [
        WalletsCompanion.insert(
          id: SeedIds.walletBni,
          name: 'BNI',
          type: WalletTypes.bank,
          initialBalance: const Value(0),
          colorHex: 0xFFEA580C,
          iconCode: 'account_balance',
          isDefaultIncome: const Value(true),
          includeInTotal: const Value(true),
          isArchived: const Value(false),
          sortOrder: const Value(0),
          createdAt: now,
        ),
        WalletsCompanion.insert(
          id: SeedIds.walletBca,
          name: 'BCA',
          type: WalletTypes.bank,
          initialBalance: const Value(0),
          colorHex: 0xFF00529B,
          iconCode: 'account_balance',
          isDefaultIncome: const Value(false),
          includeInTotal: const Value(true),
          isArchived: const Value(false),
          sortOrder: const Value(1),
          createdAt: now + 1,
        ),
      ]);

      batch.insertAllOnConflictUpdate(categories, [
        // Expense categories
        CategoriesCompanion.insert(
          id: SeedIds.catFood,
          name: 'Makan & Minum',
          type: CategoryTypes.expense,
          iconCode: 'restaurant',
          colorHex: 0xFFEA580C,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catSnack,
          name: 'Jajan & Kopi',
          type: CategoryTypes.expense,
          iconCode: 'local_cafe',
          colorHex: 0xFF92400E,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catTransport,
          name: 'Transport',
          type: CategoryTypes.expense,
          iconCode: 'directions_car',
          colorHex: 0xFF0284C7,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catShopping,
          name: 'Belanja',
          type: CategoryTypes.expense,
          iconCode: 'shopping_bag',
          colorHex: 0xFFDB2777,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catAdmin,
          name: 'Admin Bank',
          type: CategoryTypes.expense,
          iconCode: 'receipt_long',
          colorHex: 0xFF475569,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catAdjustmentExp,
          name: 'Penyesuaian',
          type: CategoryTypes.expense,
          iconCode: 'tune',
          colorHex: 0xFF64748B,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catExpenseOther,
          name: 'Lainnya',
          type: CategoryTypes.expense,
          iconCode: 'more_horiz',
          colorHex: 0xFF6B7280,
        ),
        // Income categories
        CategoriesCompanion.insert(
          id: SeedIds.catSalary,
          name: 'Gaji / Uang Saku',
          type: CategoryTypes.income,
          iconCode: 'work',
          colorHex: 0xFF16A34A,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catBonus,
          name: 'Bonus / Tambahan',
          type: CategoryTypes.income,
          iconCode: 'card_giftcard',
          colorHex: 0xFF0F766E,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catRefund,
          name: 'Refund',
          type: CategoryTypes.income,
          iconCode: 'replay',
          colorHex: 0xFF0284C7,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catAdjustmentInc,
          name: 'Penyesuaian',
          type: CategoryTypes.income,
          iconCode: 'tune',
          colorHex: 0xFF64748B,
        ),
        CategoriesCompanion.insert(
          id: SeedIds.catIncomeOther,
          name: 'Lainnya',
          type: CategoryTypes.income,
          iconCode: 'more_horiz',
          colorHex: 0xFF6B7280,
        ),
      ]);
    });
  }
}
