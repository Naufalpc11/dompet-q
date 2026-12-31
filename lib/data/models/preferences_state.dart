import 'package:flutter/material.dart';

/// User preferences stored locally via SharedPreferences.
class AppPreferencesState {
  const AppPreferencesState({
    this.dailyBudget = 0,
    this.hideBalance = false,
    this.lastExpenseWalletId,
    this.themeMode = ThemeMode.system,
    this.appLockEnabled = false,
    this.appLockPromptDismissed = false,
  });

  /// Target daily spending budget in IDR. `0` means disabled.
  final int dailyBudget;
  final bool hideBalance;
  final String? lastExpenseWalletId;
  final ThemeMode themeMode;

  /// When true, requires biometric or device screen lock to open DompetQ.
  final bool appLockEnabled;

  /// Set when the user explicitly taps "Jangan Tanya" on the startup prompt.
  final bool appLockPromptDismissed;

  AppPreferencesState copyWith({
    int? dailyBudget,
    bool? hideBalance,
    String? lastExpenseWalletId,
    ThemeMode? themeMode,
    bool? appLockEnabled,
    bool? appLockPromptDismissed,
  }) {
    return AppPreferencesState(
      dailyBudget: dailyBudget ?? this.dailyBudget,
      hideBalance: hideBalance ?? this.hideBalance,
      lastExpenseWalletId: lastExpenseWalletId ?? this.lastExpenseWalletId,
      themeMode: themeMode ?? this.themeMode,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockPromptDismissed:
          appLockPromptDismissed ?? this.appLockPromptDismissed,
    );
  }
}
