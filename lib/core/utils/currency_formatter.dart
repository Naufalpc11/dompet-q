import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Indonesian Rupiah formatting and parsing helpers.
class CurrencyFormatter {
  CurrencyFormatter._();

  static final NumberFormat _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _plainFormat = NumberFormat.decimalPattern('id_ID');

  /// Formats an integer Rupiah amount as `Rp 15.000` (or `-Rp 15.000`).
  static String format(int amount, {bool showSign = false}) {
    final absFormatted = _rupiahFormat.format(amount.abs());
    if (amount < 0) return '-$absFormatted';
    if (showSign && amount > 0) return '+$absFormatted';
    return absFormatted;
  }

  /// Formats an integer amount with thousand dots only, e.g. `15.000`.
  static String formatPlain(int amount) {
    final absFormatted = _plainFormat.format(amount.abs());
    return amount < 0 ? '-$absFormatted' : absFormatted;
  }

  /// Formats a compact Rupiah string for tight spaces, e.g. `Rp 1,5jt` or `Rp 25rb`.
  static String formatCompact(int amount) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1000000000) {
      return '${sign}Rp ${_trimZero(abs / 1000000000)}M';
    }
    if (abs >= 1000000) {
      return '${sign}Rp ${_trimZero(abs / 1000000)}jt';
    }
    if (abs >= 1000) {
      return '${sign}Rp ${_trimZero(abs / 1000)}rb';
    }
    return '${sign}Rp $abs';
  }

  static String _trimZero(double value) {
    final fixed = value.toStringAsFixed(1);
    final trimmed = fixed.endsWith('.0')
        ? fixed.substring(0, fixed.length - 2)
        : fixed;
    return trimmed.replaceAll('.', ',');
  }

  /// Parses digits-only integer from formatted string like `15.000` -> `15000`.
  static int parseDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }

  /// Parses signed integer (used for initial balance / reconciliation if user enters negative).
  static int parseSignedDigits(String raw) {
    final trimmed = raw.trim();
    final isNegative = trimmed.startsWith('-');
    final value = parseDigits(trimmed);
    return isNegative ? -value : value;
  }
}

/// TextInputFormatter that inserts Indonesian thousand separators (`15.000`) while typing.
class RupiahInputFormatter extends TextInputFormatter {
  RupiahInputFormatter({this.allowNegative = false});

  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return TextEditingValue.empty;

    final isNegative = allowNegative && text.startsWith('-');
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      if (isNegative) {
        return const TextEditingValue(
          text: '-',
          selection: TextSelection.collapsed(offset: 1),
        );
      }
      return TextEditingValue.empty;
    }

    // Prevent leading zero overflow / huge int64 crash (max 15 digits = 999 triliun)
    final cappedDigits = digits.length > 15 ? digits.substring(0, 15) : digits;
    final number = int.tryParse(cappedDigits) ?? 0;
    final formatted =
        '${isNegative ? '-' : ''}${CurrencyFormatter.formatPlain(number)}';

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
