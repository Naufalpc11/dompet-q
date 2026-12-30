import 'package:dompetq/core/utils/currency_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CurrencyFormatter', () {
    test('formats positive, zero, negative, and signed Rupiah amounts', () {
      expect(CurrencyFormatter.format(0), 'Rp 0');
      expect(CurrencyFormatter.format(15000), 'Rp 15.000');
      expect(CurrencyFormatter.format(1250000), 'Rp 1.250.000');
      expect(CurrencyFormatter.format(-25000), '-Rp 25.000');
      expect(CurrencyFormatter.format(50000, showSign: true), '+Rp 50.000');
    });

    test('formats compact amounts cleanly', () {
      expect(CurrencyFormatter.formatCompact(500), 'Rp 500');
      expect(CurrencyFormatter.formatCompact(25000), 'Rp 25rb');
      expect(CurrencyFormatter.formatCompact(1500000), 'Rp 1,5jt');
      expect(CurrencyFormatter.formatCompact(2000000), 'Rp 2jt');
    });

    test('parses digits and signed digits', () {
      expect(CurrencyFormatter.parseDigits('15.000'), 15000);
      expect(CurrencyFormatter.parseDigits('Rp 1.250.000'), 1250000);
      expect(CurrencyFormatter.parseDigits(''), 0);
      expect(CurrencyFormatter.parseSignedDigits('-50.000'), -50000);
      expect(CurrencyFormatter.parseSignedDigits('50.000'), 50000);
    });
  });

  group('RupiahInputFormatter', () {
    test('inserts thousand separators while typing', () {
      final formatter = RupiahInputFormatter();
      final result = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '150000'),
      );
      expect(result.text, '150.000');
    });

    test('allows leading minus when allowNegative is true', () {
      final formatter = RupiahInputFormatter(allowNegative: true);
      final minusOnly = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '-'),
      );
      expect(minusOnly.text, '-');

      final negAmount = formatter.formatEditUpdate(
        minusOnly,
        const TextEditingValue(text: '-25000'),
      );
      expect(negAmount.text, '-25.000');
    });
  });
}
