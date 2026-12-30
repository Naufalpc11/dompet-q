import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/models/app_models.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    this.hideAmount = false,
    this.showDate = false,
    this.onTap,
  });

  final TransactionDetail transaction;
  final bool hideAmount;
  final bool showDate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tx = transaction;

    final isTransfer = tx.type == TransactionTypes.transfer;
    final isIncome = tx.type == TransactionTypes.income;

    final accentColor = isTransfer
        ? AppPalette.transfer
        : isIncome
            ? AppPalette.income
            : AppPalette.expense;

    final iconData = isTransfer
        ? Icons.swap_horiz_rounded
        : AppPalette.iconFor(tx.categoryIconCode ?? 'more_horiz');

    final iconBgColor = isTransfer
        ? AppPalette.transfer
        : Color(tx.categoryColorHex ?? accentColor.toARGB32());

    final titleText = tx.note.trim().isNotEmpty
        ? tx.note.trim()
        : isTransfer
            ? 'Transfer ${tx.walletName} → ${tx.toWalletName ?? '-'}'
            : (tx.categoryName ?? TransactionTypes.label(tx.type));

    final walletLabel = isTransfer
        ? '${tx.walletName} → ${tx.toWalletName ?? '-'}'
        : '${tx.walletName}${tx.categoryName != null ? ' · ${tx.categoryName}' : ''}';

    final timeLabel = showDate
        ? AppDateUtils.formatDateTime(tx.occurredAtDateTime)
        : AppDateUtils.formatTime(tx.occurredAtDateTime);

    final amountText = hideAmount
        ? '••••••'
        : isTransfer
            ? CurrencyFormatter.format(tx.amount)
            : '${isIncome ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBgColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(iconData, color: iconBgColor, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$walletLabel · $timeLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              amountText,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: accentColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
