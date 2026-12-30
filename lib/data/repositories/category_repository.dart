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
