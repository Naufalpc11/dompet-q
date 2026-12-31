import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../data/models/app_models.dart';

class TransactionSheet extends ConsumerStatefulWidget {
  const TransactionSheet({
    super.key,
    this.initialType = TransactionTypes.expense,
    this.initialWalletId,
    this.editingTransaction,
  });

  final String initialType;
  final String? initialWalletId;
  final TransactionDetail? editingTransaction;

  static Future<void> show(
    BuildContext context, {
    String initialType = TransactionTypes.expense,
    String? initialWalletId,
    TransactionDetail? editingTransaction,
  }) {
    // Dismiss any lingering SnackBar before opening the form.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionSheet(
        initialType: initialType,
        initialWalletId: initialWalletId,
        editingTransaction: editingTransaction,
      ),
    );
  }

  @override
  ConsumerState<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends ConsumerState<TransactionSheet> {
  late String _type;
  late TextEditingController _amountController;
  late TextEditingController _noteController;
  late TextEditingController _adminFeeController;
  late DateTime _occurredAt;

  String? _walletId;
  String? _toWalletId;
  String? _categoryId;
  String? _amountError;
  String? _walletError;
  bool _hasAdminFee = false;
  bool _isSaving = false;
  bool _initializedDefaults = false;

  bool get _isEditing => widget.editingTransaction != null;

  @override
  void initState() {
    super.initState();
    final edit = widget.editingTransaction;
    if (edit != null) {
      _type = edit.type;
      _amountController = TextEditingController(
        text: CurrencyFormatter.formatPlain(edit.amount),
      );
      _noteController = TextEditingController(text: edit.note);
      _adminFeeController = TextEditingController();
      _occurredAt = edit.occurredAtDateTime;
      _walletId = edit.walletId;
      _toWalletId = edit.toWalletId;
      _categoryId = edit.categoryId;
      _initializedDefaults = true;
    } else {
      _type = widget.initialType;
      _amountController = TextEditingController();
      _noteController = TextEditingController();
      _adminFeeController = TextEditingController();
      _occurredAt = DateTime.now();
      _walletId = widget.initialWalletId;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _adminFeeController.dispose();
    super.dispose();
  }

  void _ensureInitialWalletSelection(List<WalletBalance> wallets) {
    if (_initializedDefaults || wallets.isEmpty) return;
    _initializedDefaults = true;

    final prefs = ref.read(appPreferencesProvider);
    final defaultIncome =
        wallets.where((w) => w.isDefaultIncome).firstOrNull ?? wallets.first;
    final lastExpense = prefs.lastExpenseWalletId != null
        ? wallets.where((w) => w.id == prefs.lastExpenseWalletId).firstOrNull
        : null;

    if (_walletId == null || !wallets.any((w) => w.id == _walletId)) {
      _walletId = _type == TransactionTypes.income
          ? defaultIncome.id
          : (lastExpense?.id ?? wallets.first.id);
    }

    if (_type == TransactionTypes.transfer && wallets.length >= 2) {
      _toWalletId = wallets.firstWhere((w) => w.id != _walletId).id;
    }
  }

  void _onTypeChanged(String nextType, List<WalletBalance> wallets) {
    if (_type == nextType) return;
    setState(() {
      _type = nextType;
      _walletError = null;
      if (!_isEditing && wallets.isNotEmpty) {
        final prefs = ref.read(appPreferencesProvider);
        if (nextType == TransactionTypes.income) {
          final defaultIncome =
              wallets.where((w) => w.isDefaultIncome).firstOrNull ??
                  wallets.first;
          _walletId = defaultIncome.id;
        } else if (nextType == TransactionTypes.expense) {
          final lastExpense = prefs.lastExpenseWalletId != null
              ? wallets
                  .where((w) => w.id == prefs.lastExpenseWalletId)
                  .firstOrNull
              : null;
          _walletId = lastExpense?.id ?? wallets.first.id;
        } else if (nextType == TransactionTypes.transfer) {
          _walletId ??= wallets.first.id;
          if (_toWalletId == null || _toWalletId == _walletId) {
            final other = wallets.where((w) => w.id != _walletId).firstOrNull;
            _toWalletId = other?.id;
          }
        }
      }
      // Reset category when switching between income & expense
      if (nextType == TransactionTypes.transfer) {
        _categoryId = null;
      } else if (!_isEditing) {
        _categoryId = null;
      }
    });
  }

  void _addQuickAmount(int delta) {
    final current = CurrencyFormatter.parseDigits(_amountController.text);
    final updated = current + delta;
    _amountController.text = CurrencyFormatter.formatPlain(updated);
    _amountController.selection = TextSelection.collapsed(
      offset: _amountController.text.length,
    );
    if (_amountError != null) setState(() => _amountError = null);
  }

  Future<void> _pickDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (!mounted) return;

    setState(() {
      _occurredAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime?.hour ?? _occurredAt.hour,
        pickedTime?.minute ?? _occurredAt.minute,
      );
    });
  }

  int _projectedBalanceAfterSave({
    required WalletBalance wallet,
    required int amount,
    required int adminFee,
  }) {
    var base = wallet.currentBalance;

    // Reverse old transaction impact on this wallet when editing.
    final edit = widget.editingTransaction;
    if (edit != null) {
      if (edit.walletId == wallet.id) {
        if (edit.type == TransactionTypes.income) {
          base -= edit.amount;
        } else {
          base += edit.amount;
        }
      }
      if (edit.type == TransactionTypes.transfer &&
          edit.toWalletId == wallet.id) {
        base -= edit.amount;
      }
    }

    if (_type == TransactionTypes.expense && _walletId == wallet.id) {
      return base - amount;
    }
    if (_type == TransactionTypes.transfer && _walletId == wallet.id) {
      return base - amount - adminFee;
    }
    return base;
  }

  Future<bool> _confirmNegativeBalance(
    String walletName,
    int projectedBalance,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saldo Jadi Minus'),
        content: Text(
          'Saldo $walletName akan menjadi ${CurrencyFormatter.format(projectedBalance)}. Tetap simpan transaksi ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(120, 42)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Tetap Simpan'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _save(List<WalletBalance> wallets) async {
    if (_isSaving) return;

    final amount = CurrencyFormatter.parseDigits(_amountController.text);
    if (amount <= 0) {
      setState(() => _amountError = 'Masukkan nominal lebih dari Rp 0');
      return;
    }

    final walletId = _walletId;
    if (walletId == null) {
      setState(() => _walletError = 'Pilih dompet terlebih dahulu');
      return;
    }

    final isTransfer = _type == TransactionTypes.transfer;
    if (isTransfer) {
      if (_toWalletId == null || _toWalletId == walletId) {
        setState(() => _walletError = 'Pilih dompet tujuan yang berbeda');
        return;
      }
    }

    setState(() {
      _amountError = null;
      _walletError = null;
    });

    final adminFee = (isTransfer && !_isEditing && _hasAdminFee)
        ? CurrencyFormatter.parseDigits(_adminFeeController.text)
        : 0;

    final sourceWallet = wallets.where((w) => w.id == walletId).firstOrNull;
    if (sourceWallet != null &&
        (_type == TransactionTypes.expense || isTransfer)) {
      final projected = _projectedBalanceAfterSave(
        wallet: sourceWallet,
        amount: amount,
        adminFee: adminFee,
      );
      if (projected < 0) {
        final ok = await _confirmNegativeBalance(sourceWallet.name, projected);
        if (!ok || !mounted) return;
      }
    }

    setState(() => _isSaving = true);
    final repo = ref.read(transactionRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      if (_isEditing) {
        await repo.updateTransaction(
          id: widget.editingTransaction!.id,
          type: _type,
          amount: amount,
          walletId: walletId,
          toWalletId: isTransfer ? _toWalletId : null,
          categoryId: isTransfer ? null : _categoryId,
          note: _noteController.text,
          occurredAt: _occurredAt,
        );
        navigator.pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Transaksi diperbarui')),
        );
      } else {
        final createdIds = await repo.addTransaction(
          type: _type,
          amount: amount,
          walletId: walletId,
          toWalletId: isTransfer ? _toWalletId : null,
          categoryId: isTransfer ? null : _categoryId,
          note: _noteController.text,
          occurredAt: _occurredAt,
          transferAdminFee: adminFee,
        );

        if (_type == TransactionTypes.expense) {
          await ref
              .read(appPreferencesProvider.notifier)
              .setLastExpenseWalletId(walletId);
        }

        navigator.pop();
        messenger.clearSnackBars();
        messenger.showSnackBar(
          SnackBar(
            persist: false,
            duration: const Duration(seconds: 3),
            content: Text(
              isTransfer
                  ? 'Transfer tersimpan'
                  : '${TransactionTypes.label(_type)} ${CurrencyFormatter.format(amount)} tersimpan',
            ),
            action: SnackBarAction(
              label: 'Batal',
              onPressed: () => repo.softDeleteMany(createdIds),
            ),
          ),
        );
      }
    } catch (e) {
      _showInlineError(e.toString().replaceFirst('Invalid argument(s): ', ''));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final edit = widget.editingTransaction;
    if (edit == null) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi?'),
        content: Text(
          'Hapus ${TransactionTypes.label(edit.type).toLowerCase()} ${CurrencyFormatter.format(edit.amount)}? Saldo akan otomatis disesuaikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.expense,
              minimumSize: const Size(96, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final repo = ref.read(transactionRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    await repo.softDeleteMany([edit.id]);
    navigator.pop();
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: const Text('Transaksi dihapus'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restoreMany([edit.id]),
        ),
      ),
    );
  }

  void _showInlineError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppPalette.expense,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final walletsAsync = ref.watch(activeWalletsProvider);
    final categoriesAsync = ref.watch(activeCategoriesProvider);

    final wallets = walletsAsync.value ?? const <WalletBalance>[];
    final allCategories = categoriesAsync.value ?? const <CategoryModel>[];

    _ensureInitialWalletSelection(wallets);

    final filteredCategories = allCategories
        .where((c) => c.type == _type)
        .toList();

    final accentColor = _type == TransactionTypes.income
        ? AppPalette.income
        : _type == TransactionTypes.transfer
            ? AppPalette.transfer
            : AppPalette.expense;

    final isToday = AppDateUtils.isSameDay(_occurredAt, DateTime.now());
    final timeBadgeText = isToday
        ? 'Hari Ini · ${AppDateUtils.formatTime(_occurredAt)}'
        : AppDateUtils.formatDateTime(_occurredAt);

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing ? 'Edit Transaksi' : 'Catat Transaksi',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (_isEditing)
                  IconButton(
                    tooltip: 'Hapus transaksi',
                    onPressed: _confirmDelete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppPalette.expense,
                    ),
                  ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Type Switcher
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TransactionTypes.expense,
                  label: Text('Keluar'),
                  icon: Icon(Icons.arrow_upward_rounded, size: 16),
                ),
                ButtonSegment(
                  value: TransactionTypes.income,
                  label: Text('Masuk'),
                  icon: Icon(Icons.arrow_downward_rounded, size: 16),
                ),
                ButtonSegment(
                  value: TransactionTypes.transfer,
                  label: Text('Transfer'),
                  icon: Icon(Icons.swap_horiz_rounded, size: 16),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (sel) => _onTypeChanged(sel.first, wallets),
            ),
            const SizedBox(height: 18),
            // Amount Input
            TextField(
              controller: _amountController,
              autofocus: !_isEditing,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              onChanged: (_) {
                if (_amountError != null) setState(() => _amountError = null);
              },
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: accentColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                prefixText: 'Rp ',
                errorText: _amountError,
                prefixStyle: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: accentColor.withValues(alpha: 0.75),
                ),
                hintText: '0',
                hintStyle: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Quick preset chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [10000, 15000, 25000, 50000, 100000].map((val) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(
                        '+${CurrencyFormatter.formatCompact(val).replaceFirst('Rp ', '')}',
                      ),
                      onPressed: () => _addQuickAmount(val),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            // Wallet Picker
            Text(
              _type == TransactionTypes.transfer
                  ? 'Dari Dompet'
                  : 'Pilih Dompet / Bank',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (wallets.isEmpty)
              const Text('Belum ada dompet aktif.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: wallets.map((w) {
                  final selected = _walletId == w.id;
                  final wColor = Color(w.colorHex);
                  return ChoiceChip(
                    selected: selected,
                    selectedColor: wColor.withValues(alpha: 0.16),
                    side: BorderSide(
                      color: selected ? wColor : colorScheme.outlineVariant,
                    ),
                    avatar: Icon(
                      AppPalette.iconFor(w.iconCode),
                      size: 16,
                      color: selected ? wColor : colorScheme.onSurfaceVariant,
                    ),
                    label: Text(
                      w.isDefaultIncome && _type == TransactionTypes.income
                          ? '${w.name} (Default)'
                          : w.name,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? wColor : colorScheme.onSurface,
                      ),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _walletId = w.id;
                        if (_type == TransactionTypes.transfer &&
                            _toWalletId == w.id) {
                          final other = wallets
                              .where((x) => x.id != w.id)
                              .firstOrNull;
                          _toWalletId = other?.id;
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            if (_type == TransactionTypes.transfer) ...[
              const SizedBox(height: 14),
              Text(
                'Ke Dompet Tujuan',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (wallets.length < 2)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Tambahkan minimal 2 dompet di Pengaturan untuk melakukan transfer.',
                    style: TextStyle(fontSize: 13),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: wallets
                      .where((w) => w.id != _walletId)
                      .map((w) {
                        final selected = _toWalletId == w.id;
                        final wColor = Color(w.colorHex);
                        return ChoiceChip(
                          selected: selected,
                          selectedColor: wColor.withValues(alpha: 0.16),
                          side: BorderSide(
                            color:
                                selected ? wColor : colorScheme.outlineVariant,
                          ),
                          avatar: Icon(
                            AppPalette.iconFor(w.iconCode),
                            size: 16,
                            color: selected
                                ? wColor
                                : colorScheme.onSurfaceVariant,
                          ),
                          label: Text(
                            w.name,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected ? wColor : colorScheme.onSurface,
                            ),
                          ),
                          onSelected: (_) => setState(() => _toWalletId = w.id),
                        );
                      })
                      .toList(),
                ),
              if (!_isEditing) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: _hasAdminFee,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Ada biaya admin transfer?',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  onChanged: (v) {
                    setState(() {
                      _hasAdminFee = v ?? false;
                      if (_hasAdminFee && _adminFeeController.text.isEmpty) {
                        _adminFeeController.text = '2.500';
                      }
                    });
                  },
                ),
                if (_hasAdminFee)
                  TextField(
                    controller: _adminFeeController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Biaya Admin',
                      prefixText: 'Rp ',
                      hintText: '2.500',
                    ),
                  ),
              ],
            ],
            if (_walletError != null) ...[
              const SizedBox(height: 8),
              Text(
                _walletError!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppPalette.expense,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            // Note field
            TextField(
              controller: _noteController,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Catatan',
                counterText: '',
                hintText: _type == TransactionTypes.income
                    ? 'mis. Gaji bulanan, uang saku'
                    : _type == TransactionTypes.transfer
                        ? 'mis. Top up jajan BCA'
                        : 'mis. Beli makan siang, kopi',
                prefixIcon: const Icon(Icons.edit_note_rounded),
              ),
            ),
            // Category selector
            if (_type != TransactionTypes.transfer &&
                filteredCategories.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Kategori (opsional)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: filteredCategories.map((cat) {
                  final selected = _categoryId == cat.id;
                  final cColor = Color(cat.colorHex);
                  return ChoiceChip(
                    selected: selected,
                    selectedColor: cColor.withValues(alpha: 0.16),
                    side: BorderSide(
                      color: selected ? cColor : colorScheme.outlineVariant,
                    ),
                    avatar: Icon(
                      AppPalette.iconFor(cat.iconCode),
                      size: 16,
                      color: selected ? cColor : cColor.withValues(alpha: 0.8),
                    ),
                    label: Text(
                      cat.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    onSelected: (val) => setState(
                      () => _categoryId = val ? cat.id : null,
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            // Date & time picker row
            InkWell(
              onTap: _pickDateTime,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        timeBadgeText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      'Ubah',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isSaving || wallets.isEmpty
                  ? null
                  : () => _save(wallets),
              style: FilledButton.styleFrom(backgroundColor: accentColor),
              child: _isSaving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(_isEditing ? 'Simpan Perubahan' : 'Simpan'),
            ),
          ],
        ),
      ),
    );
  }
}
