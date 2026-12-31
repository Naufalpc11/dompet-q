import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/utils/currency_formatter.dart';

/// Shared dialog to set or disable the daily spending budget.
Future<void> showDailyBudgetDialog(BuildContext context, WidgetRef ref) async {
  final current = ref.read(appPreferencesProvider).dailyBudget;
  final controller = TextEditingController(
    text: current > 0 ? CurrencyFormatter.formatPlain(current) : '',
  );

  final result = await showDialog<int>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Budget Jajan Harian'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Atur target maksimal pengeluaran jajan per hari. Isi 0 atau kosongkan untuk menonaktifkan.',
              style: Theme.of(dialogContext).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                hintText: '50.000',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [30000, 50000, 75000, 100000].map((preset) {
                return ActionChip(
                  label: Text(CurrencyFormatter.formatCompact(preset)),
                  onPressed: () {
                    controller.text = CurrencyFormatter.formatPlain(preset);
                    controller.selection = TextSelection.collapsed(
                      offset: controller.text.length,
                    );
                  },
                );
              }).toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
            onPressed: () {
              final value = CurrencyFormatter.parseDigits(controller.text);
              Navigator.of(dialogContext).pop(value);
            },
            child: const Text('Simpan'),
          ),
        ],
      );
    },
  );

  controller.dispose();
  if (result != null) {
    await ref.read(appPreferencesProvider.notifier).setDailyBudget(result);
    if (context.mounted) {
      final msg = result == 0
          ? 'Budget jajan harian dinonaktifkan'
          : 'Budget harian diatur ke ${CurrencyFormatter.format(result)}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(msg),
        ),
      );
    }
  }
}
