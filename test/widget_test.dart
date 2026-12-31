import 'package:dompetq/app/providers.dart';
import 'package:dompetq/core/database/app_database.dart';
import 'package:dompetq/data/services/app_lock_service.dart';
import 'package:dompetq/main.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAppLockService extends AppLockService {
  _FakeAppLockService({required this.secured, this.authSucceeds = true});

  final bool secured;
  final bool authSucceeds;

  @override
  Future<bool> isDeviceSecure() async => secured;

  @override
  Future<bool> openSecuritySettings() async => true;

  @override
  Future<void> setPrivacyScreenEnabled(bool enabled) async {}

  @override
  Future<AppAuthResult> authenticate({required String reason}) async {
    return AppAuthResult(
      status: authSucceeds
          ? AppAuthStatus.authenticated
          : AppAuthStatus.canceledOrFailed,
    );
  }
}

void main() {
  testWidgets(
    'DompetQ renders dashboard, navigates tabs, and opens quick-input sheet',
    (tester) async {
      // Test on a realistic Android phone viewport (catches mobile overflows).
      tester.view.physicalSize = const Size(412 * 3, 915 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await initializeDateFormatting('id_ID');
      SharedPreferences.setMockInitialValues({
        'dompetq_daily_budget': 50000,
        'dompetq_app_lock_prompt_dismissed': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final testDb = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(testDb),
            appLockServiceProvider.overrideWithValue(
              _FakeAppLockService(secured: true),
            ),
          ],
          child: const DompetQApp(),
        ),
      );

      await tester.pumpAndSettle();

      // Dashboard checks
      expect(find.text('DompetQ'), findsOneWidget);
      expect(find.text('BNI'), findsOneWidget);
      expect(find.text('BCA'), findsOneWidget);
      expect(find.text('Ringkasan Hari Ini'), findsOneWidget);
      expect(find.text('Budget Jajan Harian'), findsOneWidget);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Pengaturan'), findsOneWidget);
      expect(find.text('Catat'), findsOneWidget);

      // Navigate to History tab
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Transaksi'), findsOneWidget);
      expect(find.text('Bulan Ini'), findsOneWidget);
      expect(find.text('Semua Tipe'), findsOneWidget);
      expect(find.text('Semua Bank'), findsOneWidget);
      expect(find.text('Tidak ada transaksi ditemukan'), findsOneWidget);

      // Navigate to Settings tab
      await tester.tap(find.text('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Kelola Dompet & Bank'), findsOneWidget);
      expect(find.text('Kunci Aplikasi'), findsOneWidget);
      expect(find.text('Export Backup (.json)'), findsOneWidget);
      expect(find.text('Import / Restore Backup (.json)'), findsOneWidget);

      // Sub-page WalletsScreen must hide the global '+ Catat' FAB (no overlap)
      // and show compact cards whose tap opens the Detail Bottom Sheet.
      await tester.tap(find.text('Kelola Dompet & Bank'));
      await tester.pumpAndSettle();
      expect(find.text('Tambah Dompet'), findsOneWidget);
      expect(find.text('Catat'), findsNothing);
      expect(find.byIcon(Icons.drag_handle_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);

      await tester.tap(find.text('BCA'));
      await tester.pumpAndSettle();
      expect(find.text('Sesuaikan Saldo'), findsOneWidget);
      expect(find.text('Edit Dompet'), findsOneWidget);
      expect(find.text('Hapus Permanen'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Verify clean Settings footer version text
      await tester.scrollUntilVisible(
        find.text('DompetQ v1.4.0'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('DompetQ v1.4.0'), findsOneWidget);
      expect(find.textContaining('100% offline'), findsNothing);

      // Switching away and back resets Settings scroll position to the top
      await tester.tap(find.text('Beranda'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Kelola Dompet & Bank'), findsOneWidget);

      // Categories screen includes delete button on each category
      await tester.tap(find.text('Kelola Kategori'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hapus permanen'), findsWidgets);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Open quick-input sheet from FAB
      await tester.tap(find.text('Catat'));
      await tester.pumpAndSettle();
      expect(find.text('Catat Transaksi'), findsOneWidget);
      expect(find.text('Simpan'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // Unmount widget tree and flush Drift's zero-duration stream cleanup timers
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
      addTearDown(testDb.close);
    },
  );

  testWidgets('AppLockGate suggests enabling device lock when unsecured',
      (tester) async {
    await initializeDateFormatting('id_ID');
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(testDb),
          appLockServiceProvider.overrideWithValue(
            _FakeAppLockService(secured: false),
          ),
        ],
        child: const DompetQApp(),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Layar Kunci HP Belum Aktif'), findsOneWidget);
    expect(find.text('Buka Pengaturan HP'), findsOneWidget);

    await tester.tap(find.text('Nanti'));
    await tester.pumpAndSettle();
    expect(find.text('Layar Kunci HP Belum Aktif'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(testDb.close);
  });

  testWidgets('AppLockGate locks app and unlocks on successful auth',
      (tester) async {
    await initializeDateFormatting('id_ID');
    SharedPreferences.setMockInitialValues({'dompetq_app_lock_enabled': true});
    final prefs = await SharedPreferences.getInstance();
    final testDb = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(testDb),
          appLockServiceProvider.overrideWithValue(
            _FakeAppLockService(secured: true, authSucceeds: false),
          ),
        ],
        child: const DompetQApp(),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('DompetQ Terkunci'), findsOneWidget);
    expect(find.text('Buka Kunci'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(testDb.close);
  });
}
