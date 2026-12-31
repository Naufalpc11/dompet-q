import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../models/app_models.dart';

class CategoryRepository {
  CategoryRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  Stream<List<CategoryModel>> watchCategories({
    String? type,
    bool includeArchived = false,
  }) {
    final query = _db.select(_db.categories);
    query.where((c) {
      Expression<bool> expr = const Constant(true);
      if (type != null) {
        expr = expr & c.type.equals(type);
      }
      if (!includeArchived) {
        expr = expr & c.isArchived.equals(false);
      }
      return expr;
    });
    query.orderBy([
      (c) => OrderingTerm.asc(c.isArchived),
      (c) => OrderingTerm.asc(c.name),
    ]);

    return query.watch().map((rows) => rows.map(_mapRow).toList());
  }

  Future<bool> existsByName({
    required String name,
    required String type,
    String? excludeId,
  }) async {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final rows = await (_db.select(_db.categories)
          ..where((c) => c.type.equals(type)))
        .get();
    return rows.any(
      (c) => c.id != excludeId && c.name.trim().toLowerCase() == normalized,
    );
  }

  Future<String> createCategory({
    required String name,
    required String type,
    required String iconCode,
    required int colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Nama kategori tidak boleh kosong.');
    }
    if (await existsByName(name: trimmed, type: type)) {
      throw StateError('Kategori "$trimmed" sudah ada.');
    }

    final id = _uuid.v4();
    await _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            id: id,
            name: trimmed,
            type: type,
            iconCode: iconCode,
            colorHex: colorHex,
            isArchived: const Value(false),
          ),
        );
    return id;
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    required String iconCode,
    required int colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Nama kategori tidak boleh kosong.');
    }
    final existing = await (_db.select(_db.categories)
          ..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        await existsByName(name: trimmed, type: existing.type, excludeId: id)) {
      throw StateError('Kategori "$trimmed" sudah ada.');
    }

    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        name: Value(trimmed),
        iconCode: Value(iconCode),
        colorHex: Value(colorHex),
      ),
    );
  }

  Future<void> setArchived(String id, {required bool archived}) async {
    await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(isArchived: Value(archived)),
    );
  }

  /// Counts all transactions referencing [categoryId] (including soft-deleted rows).
  Future<int> countTransactionsForCategory(String categoryId) async {
    final row = await _db.customSelect(
      'SELECT COUNT(*) AS cnt FROM transactions WHERE category_id = ?',
      variables: [Variable.withString(categoryId)],
      readsFrom: {_db.transactions},
    ).getSingle();
    return row.read<int>('cnt');
  }

  /// Permanently deletes a category without deleting any transactions or
  /// affecting wallet balances. Transactions using this category simply have
  /// their `category_id` set to `NULL` atomically.
  Future<void> deleteCategoryPermanently(String categoryId) async {
    await _db.transaction(() async {
      await (_db.update(_db.transactions)
            ..where((t) => t.categoryId.equals(categoryId)))
          .write(const TransactionsCompanion(categoryId: Value(null)));
      await (_db.delete(_db.categories)..where((c) => c.id.equals(categoryId)))
          .go();
    });
  }

  CategoryModel _mapRow(Category row) {
    return CategoryModel(
      id: row.id,
      name: row.name,
      type: row.type,
      iconCode: row.iconCode,
      colorHex: row.colorHex,
      isArchived: row.isArchived,
    );
  }
}
