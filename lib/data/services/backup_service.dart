import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_utils.dart';
import '../models/app_models.dart';
import '../repositories/preferences_repository.dart';

class BackupService {
  BackupService(this._db, this._prefsRepo);

  final AppDatabase _db;
  final PreferencesRepository _prefsRepo;

  static const int currentBackupVersion = 1;

  /// Builds a complete JSON snapshot of DompetQ data.
  Future<String> buildJsonBackup() async {
    final wallets = await _db.select(_db.wallets).get();
    final categories = await _db.select(_db.categories).get();
    final transactions = await (_db.select(_db.transactions)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final prefs = _prefsRepo.load();

    final payload = <String, dynamic>{
      'app': 'DompetQ',
      'version': currentBackupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'preferences': {
        'dailyBudget': prefs.dailyBudget,
        'hideBalance': prefs.hideBalance,
        'lastExpenseWalletId': prefs.lastExpenseWalletId,
      },
      'wallets': wallets
          .map(
            (w) => {
              'id': w.id,
              'name': w.name,
              'type': w.type,
              'initialBalance': w.initialBalance,
              'colorHex': w.colorHex,
              'iconCode': w.iconCode,
              'isDefaultIncome': w.isDefaultIncome,
              'includeInTotal': w.includeInTotal,
              'isArchived': w.isArchived,
              'sortOrder': w.sortOrder,
              'createdAt': w.createdAt,
            },
          )
          .toList(),
      'categories': categories
          .map(
            (c) => {
              'id': c.id,
              'name': c.name,
              'type': c.type,
              'iconCode': c.iconCode,
              'colorHex': c.colorHex,
              'isArchived': c.isArchived,
            },
          )
          .toList(),
      'transactions': transactions
          .map(
            (t) => {
              'id': t.id,
              'type': t.type,
              'amount': t.amount,
              'walletId': t.walletId,
              'toWalletId': t.toWalletId,
              'categoryId': t.categoryId,
              'note': t.note,
              'occurredAt': t.occurredAt,
              'createdAt': t.createdAt,
              'updatedAt': t.updatedAt,
            },
          )
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Writes the JSON backup to a shareable temporary file and returns it.
  Future<File> createJsonBackupFile() async {
    final json = await buildJsonBackup();
    final dir = await getTemporaryDirectory();
    final stamp = AppDateUtils.formatFileTimestamp(DateTime.now());
    final file = File(p.join(dir.path, 'dompetq_backup_$stamp.json'));
    await file.writeAsString(json, encoding: utf8, flush: true);
    return file;
  }

  /// Builds a readable UTF-8 CSV (with BOM for Excel) of non-deleted transactions.
  Future<String> buildCsvExport() async {
    final rows = await _db
        .customSelect(
          '''
          SELECT
            t.occurred_at,
            t.type,
            t.amount,
            w.name AS wallet_name,
            tw.name AS to_wallet_name,
            c.name AS category_name,
            t.note
          FROM transactions t
          INNER JOIN wallets w ON w.id = t.wallet_id
          LEFT JOIN wallets tw ON tw.id = t.to_wallet_id
          LEFT JOIN categories c ON c.id = t.category_id
          WHERE t.deleted_at IS NULL
          ORDER BY t.occurred_at DESC
          ''',
          readsFrom: {_db.transactions, _db.wallets, _db.categories},
        )
        .get();

    final buffer = StringBuffer('\uFEFF');
    buffer.writeln('Tanggal,Jam,Tipe,Nominal,Dompet,Dompet Tujuan,Kategori,Catatan');

    for (final row in rows) {
      final dt =
          DateTime.fromMillisecondsSinceEpoch(row.read<int>('occurred_at'))
              .toLocal();
      final dateStr =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final timeStr =
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      final typeLabel = TransactionTypes.label(row.read<String>('type'));
      final amount = row.read<int>('amount');
      final wallet = _csvEscape(row.read<String>('wallet_name'));
      final toWallet = _csvEscape(row.readNullable<String>('to_wallet_name') ?? '');
      final category = _csvEscape(row.readNullable<String>('category_name') ?? '');
      final note = _csvEscape(row.read<String>('note'));

      buffer.writeln(
        '$dateStr,$timeStr,$typeLabel,$amount,$wallet,$toWallet,$category,$note',
      );
    }

    return buffer.toString();
  }

  Future<File> createCsvExportFile() async {
    final csv = await buildCsvExport();
    final dir = await getTemporaryDirectory();
    final stamp = AppDateUtils.formatFileTimestamp(DateTime.now());
    final file = File(p.join(dir.path, 'dompetq_transaksi_$stamp.csv'));
    await file.writeAsString(csv, encoding: utf8, flush: true);
    return file;
  }

  /// Validates raw backup JSON before prompting user to replace local data.
  BackupPreview parseAndValidate(String rawJson) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const FormatException('File bukan JSON yang valid.');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Struktur file backup tidak valid.');
    }
    if (decoded['app'] != 'DompetQ') {
      throw const FormatException('File ini bukan backup dari DompetQ.');
    }

    final version = decoded['version'];
    if (version is! int || version < 1 || version > currentBackupVersion) {
      throw const FormatException('Versi backup tidak didukung.');
    }

    final wallets = decoded['wallets'];
    final categories = decoded['categories'];
    final transactions = decoded['transactions'];
    if (wallets is! List || categories is! List || transactions is! List) {
      throw const FormatException(
        'Data backup tidak lengkap (wallets/categories/transactions).',
      );
    }
    if (wallets.isEmpty) {
      throw const FormatException('Backup tidak memiliki data dompet.');
    }

    final walletIds = <String>{};
    for (final item in wallets) {
      if (item is! Map<String, dynamic> || item['id'] is! String) {
        throw const FormatException('Format data dompet tidak valid.');
      }
      walletIds.add(item['id'] as String);
    }

    final categoryIds = <String>{};
    for (final item in categories) {
      if (item is! Map<String, dynamic> || item['id'] is! String) {
        throw const FormatException('Format data kategori tidak valid.');
      }
      categoryIds.add(item['id'] as String);
    }

    for (final item in transactions) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Format data transaksi tidak valid.');
      }
      final amount = item['amount'];
      final type = item['type'];
      final walletId = item['walletId'];
      final toWalletId = item['toWalletId'];
      final categoryId = item['categoryId'];

      if (amount is! int || amount <= 0) {
        throw const FormatException('Terdapat nominal transaksi tidak valid.');
      }
      if (type is! String || !TransactionTypes.all.contains(type)) {
        throw const FormatException('Terdapat tipe transaksi tidak valid.');
      }
      if (walletId is! String || !walletIds.contains(walletId)) {
        throw const FormatException(
          'Transaksi merujuk ke dompet yang tidak ditemukan.',
        );
      }
      if (type == TransactionTypes.transfer &&
          (toWalletId is! String || !walletIds.contains(toWalletId))) {
        throw const FormatException(
          'Transaksi transfer merujuk ke dompet tujuan yang tidak valid.',
        );
      }
      if (categoryId != null &&
          (categoryId is! String || !categoryIds.contains(categoryId))) {
        throw const FormatException(
          'Transaksi merujuk ke kategori yang tidak ditemukan.',
        );
      }
    }

    return BackupPreview(
      version: version,
      exportedAt: decoded['exportedAt'] as String? ?? '-',
      walletCount: wallets.length,
      categoryCount: categories.length,
      transactionCount: transactions.length,
      rawData: decoded,
    );
  }

  /// Replaces local data atomically with the validated backup snapshot.
  Future<void> restoreBackup(BackupPreview preview) async {
    final data = preview.rawData;
    final walletsRaw = (data['wallets'] as List).cast<Map<String, dynamic>>();
    final categoriesRaw =
        (data['categories'] as List).cast<Map<String, dynamic>>();
    final transactionsRaw =
        (data['transactions'] as List).cast<Map<String, dynamic>>();
    final prefsRaw = data['preferences'] as Map<String, dynamic>?;

    await _db.transaction(() async {
      // Delete child table first to satisfy foreign key constraints.
      await _db.delete(_db.transactions).go();
      await _db.delete(_db.categories).go();
      await _db.delete(_db.wallets).go();

      await _db.batch((batch) {
        batch.insertAll(
          _db.wallets,
          List.generate(walletsRaw.length, (index) {
            final w = walletsRaw[index];
            return WalletsCompanion.insert(
              id: w['id'] as String,
              name: w['name'] as String,
              type: w['type'] as String? ?? WalletTypes.bank,
              initialBalance: Value(w['initialBalance'] as int? ?? 0),
              colorHex: w['colorHex'] as int? ?? 0xFF0F766E,
              iconCode: w['iconCode'] as String? ?? 'account_balance',
              isDefaultIncome: Value(w['isDefaultIncome'] as bool? ?? false),
              includeInTotal: Value(w['includeInTotal'] as bool? ?? true),
              isArchived: Value(w['isArchived'] as bool? ?? false),
              sortOrder: Value(w['sortOrder'] as int? ?? index),
              createdAt: w['createdAt'] as int? ??
                  DateTime.now().millisecondsSinceEpoch,
            );
          }),
        );

        batch.insertAll(
          _db.categories,
          categoriesRaw.map(
            (c) => CategoriesCompanion.insert(
              id: c['id'] as String,
              name: c['name'] as String,
              type: c['type'] as String? ?? CategoryTypes.expense,
              iconCode: c['iconCode'] as String? ?? 'more_horiz',
              colorHex: c['colorHex'] as int? ?? 0xFF6B7280,
              isArchived: Value(c['isArchived'] as bool? ?? false),
            ),
          ),
        );

        batch.insertAll(
          _db.transactions,
          transactionsRaw.map(
            (t) => TransactionsCompanion.insert(
              id: t['id'] as String,
              type: t['type'] as String,
              amount: t['amount'] as int,
              walletId: t['walletId'] as String,
              toWalletId: Value(t['toWalletId'] as String?),
              categoryId: Value(t['categoryId'] as String?),
              note: Value(t['note'] as String? ?? ''),
              occurredAt: t['occurredAt'] as int,
              createdAt: t['createdAt'] as int? ?? t['occurredAt'] as int,
              updatedAt: t['updatedAt'] as int? ?? t['occurredAt'] as int,
            ),
          ),
        );
      });
    });

    if (prefsRaw != null) {
      if (prefsRaw['dailyBudget'] is int) {
        await _prefsRepo.setDailyBudget(prefsRaw['dailyBudget'] as int);
      }
      if (prefsRaw['hideBalance'] is bool) {
        await _prefsRepo.setHideBalance(prefsRaw['hideBalance'] as bool);
      }
      if (prefsRaw['lastExpenseWalletId'] is String) {
        await _prefsRepo.setLastExpenseWalletId(
          prefsRaw['lastExpenseWalletId'] as String,
        );
      }
    }
  }

  String _csvEscape(String input) {
    final needsQuotes =
        input.contains(',') || input.contains('"') || input.contains('\n');
    if (!needsQuotes) return input;
    return '"${input.replaceAll('"', '""')}"';
  }
}
