import 'package:dompetq/core/constants/app_constants.dart';
import 'package:dompetq/core/database/app_database.dart';
import 'package:dompetq/core/utils/date_utils.dart';
import 'package:dompetq/data/repositories/category_repository.dart';
import 'package:dompetq/data/repositories/preferences_repository.dart';
import 'package:dompetq/data/repositories/transaction_repository.dart';
import 'package:dompetq/data/repositories/wallet_repository.dart';
import 'package:dompetq/data/services/backup_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late WalletRepository walletRepo;
  late CategoryRepository categoryRepo;
  late TransactionRepository txRepo;
  late PreferencesRepository prefsRepo;
  late BackupService backupService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'dompetq_daily_budget': 50000});
    final prefs = await SharedPreferences.getInstance();

    db = AppDatabase(NativeDatabase.memory());
    walletRepo = WalletRepository(db);
    categoryRepo = CategoryRepository(db);
    txRepo = TransactionRepository(db);
    prefsRepo = PreferencesRepository(prefs);
    backupService = BackupService(db, prefsRepo);
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds BNI (default income) and BCA wallets automatically', () async {
    final wallets = await walletRepo.watchWallets().first;
    expect(wallets.length, 2);

    final bni = wallets.firstWhere((w) => w.id == SeedIds.walletBni);
    final bca = wallets.firstWhere((w) => w.id == SeedIds.walletBca);

    expect(bni.name, 'BNI');
    expect(bni.isDefaultIncome, isTrue);
    expect(bni.currentBalance, 0);

    expect(bca.name, 'BCA');
    expect(bca.isDefaultIncome, isFalse);
    expect(bca.currentBalance, 0);
  });

  test('income, expense, and transfer with admin fee compute exact balances',
      () async {
    final now = DateTime.now();

    // Salary into BNI
    await txRepo.addTransaction(
      type: TransactionTypes.income,
      amount: 1000000,
      walletId: SeedIds.walletBni,
      categoryId: SeedIds.catSalary,
      note: 'Gaji',
      occurredAt: now,
    );

    // Transfer BNI -> BCA with Rp 2.500 admin fee
    await txRepo.addTransaction(
      type: TransactionTypes.transfer,
      amount: 300000,
      walletId: SeedIds.walletBni,
      toWalletId: SeedIds.walletBca,
      note: 'Uang jajan',
      occurredAt: now,
      transferAdminFee: 2500,
    );

    // Buy lunch from BCA
    await txRepo.addTransaction(
      type: TransactionTypes.expense,
      amount: 25000,
      walletId: SeedIds.walletBca,
      categoryId: SeedIds.catFood,
      note: 'beli makan',
      occurredAt: now,
    );

    final bni = await walletRepo.getWalletById(SeedIds.walletBni);
    final bca = await walletRepo.getWalletById(SeedIds.walletBca);
    expect(bni!.currentBalance, 697500); // 1.000.000 - 300.000 - 2.500
    expect(bca!.currentBalance, 275000); // 300.000 - 25.000

    // Summary must exclude the Rp 300.000 transfer, counting only lunch + admin fee.
    final summary = await txRepo
        .watchSummaryForRange(
          startMs: AppDateUtils.startOfDayMs(now),
          endMsExclusive: AppDateUtils.endOfDayExclusiveMs(now),
        )
        .first;
    expect(summary.income, 1000000);
    expect(summary.expense, 27500); // 25.000 + 2.500
    expect(summary.net, 972500);
  });

  test('update, soft delete, and undo restore keep balances accurate',
      () async {
    final ids = await txRepo.addTransaction(
      type: TransactionTypes.expense,
      amount: 20000,
      walletId: SeedIds.walletBni,
      note: 'kopi',
      occurredAt: DateTime.now(),
    );

    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        -20000);

    // Edit amount & move wallet to BCA
    await txRepo.updateTransaction(
      id: ids.first,
      type: TransactionTypes.expense,
      amount: 35000,
      walletId: SeedIds.walletBca,
      note: 'kopi susu',
      occurredAt: DateTime.now(),
    );

    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        0);
    expect((await walletRepo.getWalletById(SeedIds.walletBca))!.currentBalance,
        -35000);

    // Soft delete
    await txRepo.softDeleteMany(ids);
    expect((await walletRepo.getWalletById(SeedIds.walletBca))!.currentBalance,
        0);

    // Undo restore
    await txRepo.restoreMany(ids);
    expect((await walletRepo.getWalletById(SeedIds.walletBca))!.currentBalance,
        -35000);
  });

  test('reconcileBalance creates adjustment transactions properly', () async {
    final upId = await walletRepo.reconcileBalance(
      walletId: SeedIds.walletBni,
      targetBalance: 150000,
    );
    expect(upId, isNotNull);
    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        150000);

    final sameId = await walletRepo.reconcileBalance(
      walletId: SeedIds.walletBni,
      targetBalance: 150000,
    );
    expect(sameId, isNull);

    final downId = await walletRepo.reconcileBalance(
      walletId: SeedIds.walletBni,
      targetBalance: 120000,
    );
    expect(downId, isNotNull);
    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        120000);
  });

  test('archiving default income wallet promotes another active wallet',
      () async {
    await walletRepo.archiveWallet(SeedIds.walletBni);
    final active = await walletRepo.watchWallets().first;
    expect(active.length, 1);
    expect(active.first.id, SeedIds.walletBca);
    expect(active.first.isDefaultIncome, isTrue);

    expect(
      () => walletRepo.archiveWallet(SeedIds.walletBca),
      throwsA(isA<StateError>()),
    );
  });

  test('deleteWalletPermanently enforces FK safety and promotes default',
      () async {
    final extraId = await walletRepo.createWallet(
      name: 'GoPay',
      type: WalletTypes.ewallet,
      initialBalance: 0,
      colorHex: 0xFF0284C7,
      iconCode: 'smartphone',
    );
    expect(await walletRepo.countTransactionsForWallet(extraId), 0);

    // Unused wallet deletes cleanly
    await walletRepo.deleteWalletPermanently(extraId);
    expect(await walletRepo.getWalletById(extraId), isNull);

    // Wallet with linked transfer requires explicit deleteTransactions: true
    await txRepo.addTransaction(
      type: TransactionTypes.transfer,
      amount: 50000,
      walletId: SeedIds.walletBni,
      toWalletId: SeedIds.walletBca,
      occurredAt: DateTime.now(),
    );
    expect(await walletRepo.countTransactionsForWallet(SeedIds.walletBni), 1);

    await expectLater(
      walletRepo.deleteWalletPermanently(SeedIds.walletBni),
      throwsA(isA<StateError>()),
    );

    // Deleting default income wallet with preserveOtherWalletsOnTransfer=false
    // removes the transfer too and promotes BCA.
    await walletRepo.deleteWalletPermanently(
      SeedIds.walletBni,
      deleteTransactions: true,
      preserveOtherWalletsOnTransfer: false,
    );
    final remaining = await walletRepo.watchWallets().first;
    expect(remaining.length, 1);
    expect(remaining.first.id, SeedIds.walletBca);
    expect(remaining.first.isDefaultIncome, isTrue);
    expect(remaining.first.currentBalance, 0);

    // Last active wallet cannot be deleted
    await expectLater(
      walletRepo.deleteWalletPermanently(SeedIds.walletBca),
      throwsA(isA<StateError>()),
    );
  });

  test('deleteWalletPermanently preserves surviving bank balance and moves rest',
      () async {
    final now = DateTime.now();
    await txRepo.addTransaction(
      type: TransactionTypes.income,
      amount: 1000000,
      walletId: SeedIds.walletBni,
      note: 'Gaji',
      occurredAt: now,
    );
    await txRepo.addTransaction(
      type: TransactionTypes.transfer,
      amount: 300000,
      walletId: SeedIds.walletBni,
      toWalletId: SeedIds.walletBca,
      note: 'Top up',
      occurredAt: now,
    );
    await txRepo.addTransaction(
      type: TransactionTypes.transfer,
      amount: 50000,
      walletId: SeedIds.walletBca,
      toWalletId: SeedIds.walletBni,
      note: 'Balikin',
      occurredAt: now,
    );

    final impact = await walletRepo.getWalletTransactionImpact(SeedIds.walletBni);
    expect(impact.totalCount, 3);
    expect(impact.directCount, 1);
    expect(impact.transferCount, 2);

    // Soft-deleted transfer must stay soft-deleted after conversion
    final deletedIds = await txRepo.addTransaction(
      type: TransactionTypes.transfer,
      amount: 10000,
      walletId: SeedIds.walletBni,
      toWalletId: SeedIds.walletBca,
      note: 'Batal',
      occurredAt: now,
    );
    await txRepo.softDeleteMany(deletedIds);

    // Before deleting BNI: BNI = 750.000, BCA = 250.000
    await walletRepo.deleteWalletPermanently(
      SeedIds.walletBni,
      deleteTransactions: true,
      preserveOtherWalletsOnTransfer: true,
      moveRemainingBalanceToWalletId: SeedIds.walletBca,
    );

    final bca = await walletRepo.getWalletById(SeedIds.walletBca);
    // 250.000 (preserved transfers) + 750.000 (moved remainder) = 1.000.000
    expect(bca!.currentBalance, 1000000);
    expect(bca.isDefaultIncome, isTrue);

    final bcaHistory = await txRepo.watchRecent(limit: 10).first;
    // Only 3 non-deleted entries: 2 converted transfers + 1 remaining balance income
    expect(bcaHistory.length, 3);
    expect(
      bcaHistory.any((t) => t.note.contains('Transfer dari BNI (dihapus)')),
      isTrue,
    );
    expect(
      bcaHistory.any((t) => t.note.contains('Transfer ke BNI (dihapus)')),
      isTrue,
    );
  });

  test('archiveWallet can move remaining balance so archived wallet is zero',
      () async {
    final now = DateTime.now();
    await txRepo.addTransaction(
      type: TransactionTypes.income,
      amount: 700000,
      walletId: SeedIds.walletBni,
      occurredAt: now,
    );
    await txRepo.addTransaction(
      type: TransactionTypes.income,
      amount: 300000,
      walletId: SeedIds.walletBca,
      occurredAt: now,
    );

    await walletRepo.archiveWallet(
      SeedIds.walletBca,
      moveRemainingBalanceToWalletId: SeedIds.walletBni,
    );

    final bni = await walletRepo.getWalletById(SeedIds.walletBni);
    final bca = await walletRepo.getWalletById(SeedIds.walletBca);
    expect(bni!.currentBalance, 1000000);
    expect(bca!.currentBalance, 0);
    expect(bca.isArchived, isTrue);
  });

  test('backup export, validate, restore, and CSV escaping work cleanly',
      () async {
    await txRepo.addTransaction(
      type: TransactionTypes.income,
      amount: 500000,
      walletId: SeedIds.walletBni,
      note: 'Bonus, "Q4"',
      occurredAt: DateTime.now(),
    );

    final jsonBackup = await backupService.buildJsonBackup();
    final csv = await backupService.buildCsvExport();
    expect(csv, contains('"Bonus, ""Q4"""'));

    final preview = backupService.parseAndValidate(jsonBackup);
    expect(preview.walletCount, 2);
    expect(preview.transactionCount, 1);

    // Wipe DB by adding a dummy expense then restoring
    await txRepo.addTransaction(
      type: TransactionTypes.expense,
      amount: 100000,
      walletId: SeedIds.walletBni,
      note: 'temp',
      occurredAt: DateTime.now(),
    );
    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        400000);

    await backupService.restoreBackup(preview);
    expect((await walletRepo.getWalletById(SeedIds.walletBni))!.currentBalance,
        500000);

    // Invalid JSON rejected
    expect(
      () => backupService.parseAndValidate('{"app":"Other"}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('reorderWallets persists custom order independently of default income',
      () async {
    final danaId = await walletRepo.createWallet(
      name: 'DANA',
      type: WalletTypes.ewallet,
      initialBalance: 16363,
      colorHex: 0xFF0284C7,
      iconCode: 'smartphone',
    );

    // Initial order: BNI (0), BCA (1), DANA (2)
    var wallets = await walletRepo.watchWallets().first;
    expect(wallets.map((w) => w.name).toList(), ['BNI', 'BCA', 'DANA']);

    // Reorder to: BNI, DANA, BCA
    await walletRepo.reorderWallets([
      SeedIds.walletBni,
      danaId,
      SeedIds.walletBca,
    ]);
    wallets = await walletRepo.watchWallets().first;
    expect(wallets.map((w) => w.name).toList(), ['BNI', 'DANA', 'BCA']);

    // Changing default income must NOT jump the wallet out of custom order.
    await walletRepo.setDefaultIncome(SeedIds.walletBca);
    wallets = await walletRepo.watchWallets().first;
    expect(wallets.map((w) => w.name).toList(), ['BNI', 'DANA', 'BCA']);
    expect(
      wallets.firstWhere((w) => w.id == SeedIds.walletBca).isDefaultIncome,
      isTrue,
    );

    // Backup & restore keeps custom order
    final backupJson = await backupService.buildJsonBackup();
    final preview = backupService.parseAndValidate(backupJson);
    await walletRepo.reorderWallets([
      SeedIds.walletBca,
      SeedIds.walletBni,
      danaId,
    ]);
    await backupService.restoreBackup(preview);
    wallets = await walletRepo.watchWallets().first;
    expect(wallets.map((w) => w.name).toList(), ['BNI', 'DANA', 'BCA']);
  });

  test('category delete keeps transactions intact and blocks duplicate names',
      () async {
    final customCatId = await categoryRepo.createCategory(
      name: 'Parkir',
      type: CategoryTypes.expense,
      iconCode: 'directions_car',
      colorHex: 0xFF0284C7,
    );

    // Duplicate case-insensitive rejected
    await expectLater(
      categoryRepo.createCategory(
        name: 'parkir ',
        type: CategoryTypes.expense,
        iconCode: 'directions_car',
        colorHex: 0xFF0284C7,
      ),
      throwsA(isA<StateError>()),
    );

    await txRepo.addTransaction(
      type: TransactionTypes.expense,
      amount: 5000,
      walletId: SeedIds.walletBni,
      categoryId: customCatId,
      note: 'Parkir motor',
      occurredAt: DateTime.now(),
    );
    expect(await categoryRepo.countTransactionsForCategory(customCatId), 1);

    await categoryRepo.deleteCategoryPermanently(customCatId);

    // Transaction and balance remain intact, only categoryId becomes null.
    final bni = await walletRepo.getWalletById(SeedIds.walletBni);
    expect(bni!.currentBalance, -5000);
    final recent = await txRepo.watchRecent(limit: 5).first;
    expect(recent.length, 1);
    expect(recent.first.categoryId, isNull);
    expect(recent.first.note, 'Parkir motor');

    // Duplicate wallet name rejected
    await expectLater(
      walletRepo.createWallet(
        name: 'bni',
        type: WalletTypes.bank,
        initialBalance: 0,
        colorHex: 0xFFEA580C,
        iconCode: 'account_balance',
      ),
      throwsA(isA<StateError>()),
    );
  });
}
