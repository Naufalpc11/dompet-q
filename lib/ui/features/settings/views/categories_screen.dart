import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../data/models/app_models.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  String _selectedType = CategoryTypes.expense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoriesAsync = ref.watch(allCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Kategori')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_category',
        onPressed: () => _CategoryFormSheet.show(
          context,
          initialType: _selectedType,
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Tambah',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: CategoryTypes.expense,
                  label: Text('Pengeluaran'),
                ),
                ButtonSegment(
                  value: CategoryTypes.income,
                  label: Text('Pemasukan'),
                ),
              ],
              selected: {_selectedType},
              onSelectionChanged: (s) =>
                  setState(() => _selectedType = s.first),
            ),
          ),
          Expanded(
            child: categoriesAsync.when(
              data: (all) {
                final filtered = all
                    .where((c) => c.type == _selectedType)
                    .toList();
                final active = filtered.where((c) => !c.isArchived).toList();
                final archived = filtered.where((c) => c.isArchived).toList();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  children: [
                    if (active.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              'Belum ada kategori aktif',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                      )
                    else
                      Card(
                        child: Column(
                          children: [
                            for (var i = 0; i < active.length; i++) ...[
                              _categoryTile(context, active[i]),
                              if (i < active.length - 1)
                                Divider(
                                  height: 1,
                                  indent: 64,
                                  color: theme.colorScheme.outlineVariant,
                                ),
                            ],
                          ],
                        ),
                      ),
                    if (archived.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          'Diarsipkan (${archived.length})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Card(
                        child: Column(
                          children: [
                            for (var i = 0; i < archived.length; i++) ...[
                              _categoryTile(context, archived[i]),
                              if (i < archived.length - 1)
                                Divider(
                                  height: 1,
                                  indent: 64,
                                  color: theme.colorScheme.outlineVariant,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Gagal memuat kategori: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(BuildContext context, CategoryModel cat) {
    final color = Color(cat.colorHex);
    return ListTile(
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(AppPalette.iconFor(cat.iconCode), color: color, size: 20),
      ),
      title: Text(
        cat.name,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: cat.isArchived ? Colors.grey : null,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Edit',
            onPressed: () => _CategoryFormSheet.show(
              context,
              initialType: cat.type,
              editing: cat,
            ),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
          IconButton(
            tooltip: cat.isArchived ? 'Pulihkan' : 'Arsipkan',
            onPressed: () => ref
                .read(categoryRepositoryProvider)
                .setArchived(cat.id, archived: !cat.isArchived),
            icon: Icon(
              cat.isArchived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
              size: 20,
              color: cat.isArchived ? null : AppPalette.warning,
            ),
          ),
          IconButton(
            tooltip: 'Hapus permanen',
            onPressed: () => _confirmDeleteCategory(context, cat),
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: AppPalette.expense,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteCategory(
    BuildContext context,
    CategoryModel cat,
  ) async {
    final repo = ref.read(categoryRepositoryProvider);
    final txCount = await repo.countTransactionsForCategory(cat.id);
    if (!context.mounted) return;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus "${cat.name}"?'),
        content: Text(
          txCount == 0
              ? 'Kategori ini belum dipakai transaksi dan akan dihapus permanen.'
              : 'Kategori ini dipakai oleh $txCount transaksi. Jika dihapus permanen, transaksi dan saldo tetap aman (label kategori pada transaksi tersebut dikosongkan).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('Batal'),
          ),
          if (txCount > 0 && !cat.isArchived)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('archive'),
              child: const Text('Arsipkan Saja'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.expense,
              minimumSize: const Size(100, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop('delete'),
            child: Text(txCount > 0 ? 'Hapus Permanen' : 'Hapus'),
          ),
        ],
      ),
    );

    if (action == null || action == 'cancel' || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    if (action == 'archive') {
      await repo.setArchived(cat.id, archived: true);
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text('Kategori "${cat.name}" diarsipkan'),
        ),
      );
    } else {
      await repo.deleteCategoryPermanently(cat.id);
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(
            txCount > 0
                ? 'Kategori "${cat.name}" dihapus · transaksi tetap aman'
                : 'Kategori "${cat.name}" dihapus permanen',
          ),
        ),
      );
    }
  }
}

class _CategoryFormSheet extends ConsumerStatefulWidget {
  const _CategoryFormSheet({
    required this.initialType,
    this.editing,
  });

  final String initialType;
  final CategoryModel? editing;

  static Future<void> show(
    BuildContext context, {
    required String initialType,
    CategoryModel? editing,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CategoryFormSheet(
        initialType: initialType,
        editing: editing,
      ),
    );
  }

  @override
  ConsumerState<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends ConsumerState<_CategoryFormSheet> {
  late final TextEditingController _nameController;
  late String _iconCode;
  late int _colorHex;
  String? _nameError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.editing?.name ?? '');
    _iconCode = widget.editing?.iconCode ?? 'restaurant';
    _colorHex = widget.editing?.colorHex ?? AppPalette.walletColors.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Nama kategori wajib diisi');
      return;
    }

    setState(() {
      _nameError = null;
      _saving = true;
    });
    final repo = ref.read(categoryRepositoryProvider);
    try {
      if (widget.editing != null) {
        await repo.updateCategory(
          id: widget.editing!.id,
          name: name,
          iconCode: _iconCode,
          colorHex: _colorHex,
        );
      } else {
        await repo.createCategory(
          name: name,
          type: widget.initialType,
          iconCode: _iconCode,
          colorHex: _colorHex,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on StateError catch (e) {
      if (mounted) setState(() => _nameError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.editing != null ? 'Edit Kategori' : 'Tambah Kategori',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                labelText: 'Nama Kategori',
                hintText: 'mis. Parkir, Paket Data',
                errorText: _nameError,
                counterText: '',
              ),
            ),
            const SizedBox(height: 14),
            Text('Warna', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: AppPalette.walletColors.map((hex) {
                final selected = _colorHex == hex;
                return GestureDetector(
                  onTap: () => setState(() => _colorHex = hex),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(hex),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(
                              color: theme.colorScheme.onSurface,
                              width: 2.5,
                            )
                          : null,
                    ),
                    child: selected
                        ? const Icon(Icons.check, color: Colors.white, size: 16)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text('Ikon', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppPalette.categoryIconKeys.map((key) {
                final selected = _iconCode == key;
                final color = Color(_colorHex);
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Icon(
                    AppPalette.iconFor(key),
                    color: selected ? color : theme.colorScheme.onSurfaceVariant,
                    size: 19,
                  ),
                  onSelected: (_) => setState(() => _iconCode = key),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(widget.editing != null ? 'Simpan' : 'Tambah'),
            ),
          ],
        ),
      ),
    );
  }
}
