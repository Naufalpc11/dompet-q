import 'package:flutter/material.dart';

/// User preferences stored locally via SharedPreferences.
class AppPreferencesState {
  const AppPreferencesState({
    this.dailyBudget = 0,
    this.hideBalance = false,
    this.lastExpenseWalletId,
    this.themeMode = ThemeMode.system,
  });

  /// Target daily spending budget in IDR. `0` means disabled.
  final int dailyBudget;
  final bool hideBalance;
  final String? lastExpenseWalletId;
  final ThemeMode themeMode;

  AppPreferencesState copyWith({
    int? dailyBudget,
    bool? hideBalance,
    String? lastExpenseWalletId,
    ThemeMode? themeMode,
  }) {
    return AppPreferencesState(
      dailyBudget: dailyBudget ?? this.dailyBudget,
      hideBalance: hideBalance ?? this.hideBalance,
      lastExpenseWalletId: lastExpenseWalletId ?? this.lastExpenseWalletId,
      themeMode: themeMode ?? this.themeMode,
    );
  }
}
