import 'package:flutter/material.dart';

/// App-wide palette choices for wallets and categories.
class AppPalette {
  AppPalette._();

  static const Color primary = Color(0xFF0F766E); // Deep Teal
  static const Color secondary = Color(0xFF14B8A6);
  static const Color income = Color(0xFF16A34A); // Emerald Green
  static const Color expense = Color(0xFFDC2626); // Crisp Red
  static const Color transfer = Color(0xFF2563EB); // Royal Blue
  static const Color warning = Color(0xFFD97706); // Amber

  static const List<int> walletColors = [
    0xFFEA580C, // BNI Orange
    0xFF00529B, // BCA Blue
    0xFF0F766E, // Teal
    0xFF16A34A, // Green
    0xFF7C3AED, // Purple
    0xFFDB2777, // Pink
    0xFF0284C7, // Sky
    0xFF475569, // Slate
    0xFFCA8A04, // Gold
    0xFFDC2626, // Red
  ];

  static const Map<String, IconData> iconMap = {
    'account_balance': Icons.account_balance_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
    'payments': Icons.payments_rounded,
    'smartphone': Icons.smartphone_rounded,
    'credit_card': Icons.credit_card_rounded,
    'savings': Icons.savings_rounded,
    'restaurant': Icons.restaurant_rounded,
    'local_cafe': Icons.local_cafe_rounded,
    'directions_car': Icons.directions_car_rounded,
    'shopping_bag': Icons.shopping_bag_rounded,
    'receipt_long': Icons.receipt_long_rounded,
    'more_horiz': Icons.more_horiz_rounded,
    'work': Icons.work_rounded,
    'card_giftcard': Icons.card_giftcard_rounded,
    'replay': Icons.replay_rounded,
    'tune': Icons.tune_rounded,
    'health': Icons.medical_services_rounded,
    'entertainment': Icons.sports_esports_rounded,
    'home': Icons.home_rounded,
    'school': Icons.school_rounded,
    'bolt': Icons.bolt_rounded,
    'fastfood': Icons.fastfood_rounded,
  };

  static const List<String> walletIconKeys = [
    'account_balance',
    'wallet',
    'smartphone',
    'payments',
    'credit_card',
    'savings',
  ];

  static const List<String> categoryIconKeys = [
    'restaurant',
    'local_cafe',
    'fastfood',
    'directions_car',
    'shopping_bag',
    'receipt_long',
    'bolt',
    'health',
    'entertainment',
    'home',
    'school',
    'work',
    'card_giftcard',
    'replay',
    'tune',
    'more_horiz',
  ];

  static IconData iconFor(String key) =>
      iconMap[key] ?? Icons.category_rounded;
}

class WalletTypes {
  WalletTypes._();

  static const String bank = 'bank';
  static const String ewallet = 'ewallet';
  static const String cash = 'cash';

  static const List<String> all = [bank, ewallet, cash];

  static String label(String type) {
    switch (type) {
      case bank:
        return 'Bank';
      case ewallet:
        return 'E-Wallet';
      case cash:
        return 'Tunai';
      default:
        return 'Lainnya';
    }
  }
}

class TransactionTypes {
  TransactionTypes._();

  static const String expense = 'expense';
  static const String income = 'income';
  static const String transfer = 'transfer';

  static const List<String> all = [expense, income, transfer];

  static String label(String type) {
    switch (type) {
      case expense:
        return 'Pengeluaran';
      case income:
        return 'Pemasukan';
      case transfer:
        return 'Transfer';
      default:
        return type;
    }
  }
}

class CategoryTypes {
  CategoryTypes._();

  static const String expense = 'expense';
  static const String income = 'income';
}

/// Well-known IDs for seeded records so reconciliation & transfer fee always link cleanly.
class SeedIds {
  SeedIds._();

  static const String walletBni = 'seed-wallet-bni';
  static const String walletBca = 'seed-wallet-bca';

  static const String catFood = 'seed-cat-food';
  static const String catSnack = 'seed-cat-snack';
  static const String catTransport = 'seed-cat-transport';
  static const String catShopping = 'seed-cat-shopping';
  static const String catAdmin = 'seed-cat-admin';
  static const String catExpenseOther = 'seed-cat-exp-other';
  static const String catAdjustmentExp = 'seed-cat-adj-exp';

  static const String catSalary = 'seed-cat-salary';
  static const String catBonus = 'seed-cat-bonus';
  static const String catRefund = 'seed-cat-refund';
  static const String catIncomeOther = 'seed-cat-inc-other';
  static const String catAdjustmentInc = 'seed-cat-adj-inc';
}
