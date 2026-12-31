import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/preferences_state.dart';

class PreferencesRepository {
  PreferencesRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _keyDailyBudget = 'dompetq_daily_budget';
  static const String _keyHideBalance = 'dompetq_hide_balance';
  static const String _keyLastExpenseWallet = 'dompetq_last_expense_wallet';
  static const String _keyThemeMode = 'dompetq_theme_mode';
  static const String _keyAppLockEnabled = 'dompetq_app_lock_enabled';
  static const String _keyAppLockPromptDismissed =
      'dompetq_app_lock_prompt_dismissed';

  AppPreferencesState load() {
    final themeString = _prefs.getString(_keyThemeMode);
    final themeMode = switch (themeString) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    return AppPreferencesState(
      dailyBudget: _prefs.getInt(_keyDailyBudget) ?? 0,
      hideBalance: _prefs.getBool(_keyHideBalance) ?? false,
      lastExpenseWalletId: _prefs.getString(_keyLastExpenseWallet),
      themeMode: themeMode,
      appLockEnabled: _prefs.getBool(_keyAppLockEnabled) ?? false,
      appLockPromptDismissed:
          _prefs.getBool(_keyAppLockPromptDismissed) ?? false,
    );
  }

  Future<void> setDailyBudget(int amount) async {
    final sanitized = amount < 0 ? 0 : amount;
    await _prefs.setInt(_keyDailyBudget, sanitized);
  }

  Future<void> setHideBalance(bool value) async {
    await _prefs.setBool(_keyHideBalance, value);
  }

  Future<void> setLastExpenseWalletId(String walletId) async {
    await _prefs.setString(_keyLastExpenseWallet, walletId);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(_keyThemeMode, value);
  }

  Future<void> setAppLockEnabled(bool value) async {
    await _prefs.setBool(_keyAppLockEnabled, value);
  }

  Future<void> setAppLockPromptDismissed(bool value) async {
    await _prefs.setBool(_keyAppLockPromptDismissed, value);
  }
}
