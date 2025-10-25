// lib/data/db/app_db.dart
import 'package:drift/drift.dart';

part 'app_db.g.dart';

// --- Data Models ---
class CategorySpend {
  final String category;
  final double total;
  const CategorySpend(this.category, this.total);
}

class StoreSpend {
  final String store;
  final double total;
  const StoreSpend(this.store, this.total);
}

class MonthlyTotal {
  final DateTime month;
  final double total;
  const MonthlyTotal(this.month, this.total);
}

class YearlySummary {
  final double totalSpend;
  final double averageMonthlySpend;
  final String busiestMonth;
  final String mostFrequentedStore;
  const YearlySummary({
    required this.totalSpend,
    required this.averageMonthlySpend,
    required this.busiestMonth,
    required this.mostFrequentedStore,
  });
}

class ItemPricePoint {
  final DateTime date;
  final double unitPrice;
  const ItemPricePoint(this.date, this.unitPrice);
}

class ShoppingListItem {
  final String name;
  final double lastQty;
  final String? unit;
  final DateTime lastBought;
  const ShoppingListItem({
    required this.name,
    required this.lastQty,
    this.unit,
    required this.lastBought,
  });
}

/// --------- Tables ---------
@TableIndex(name: 'purchase_date', columns: {#date})
class Purchases extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime()();
  TextColumn get store => text()();
  RealColumn get total => real()();
}

@TableIndex(name: 'item_purchase_id', columns: {#purchaseId})
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseId =>
      integer().references(Purchases, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  RealColumn get qty => real()();
  RealColumn get unitPrice => real().withDefault(const Constant(0.0))();
  TextColumn get unit => text().nullable()();
  TextColumn get category => text().nullable()();
  RealColumn get finalPrice => real().nullable()();
}

/// --------- DB ---------
@DriftDatabase(tables: [Purchases, PurchaseItems])
class AppDb extends _$AppDb {
  AppDb(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(purchaseItems, purchaseItems.unit);
        await m.addColumn(purchaseItems, purchaseItems.category);
        await m.addColumn(purchaseItems, purchaseItems.finalPrice);
      }
      if (from < 3) {
        await m.createIndex(
          Index(
            'purchase_date',
            'CREATE INDEX purchase_date ON purchases (date)',
          ),
        );
      }
      if (from < 4) {
        await m.createIndex(
          Index(
            'item_purchase_id',
            'CREATE INDEX item_purchase_id ON purchase_items (purchase_id)',
          ),
        );
      }
    },
  );

  /// --- Purchases ---
  Stream<List<Purchase>> watchPurchases() => select(purchases).watch();

  Stream<List<Purchase>> watchPurchasesFiltered(DateTime? filterDate) {
    if (filterDate == null) {
      return select(purchases).watch();
    }
    final startDate = DateTime(filterDate.year, filterDate.month, 1);
    final endDate = DateTime(filterDate.year, filterDate.month + 1, 1);
    return (select(purchases)..where(
          (t) =>
              t.date.isBiggerOrEqualValue(startDate) &
              t.date.isSmallerThanValue(endDate),
        ))
        .watch();
  }

  Future<Purchase?> getPurchase(int id) =>
      (select(purchases)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

  Stream<Purchase> watchPurchase(int id) =>
      (select(purchases)..where((tbl) => tbl.id.equals(id))).watchSingle();

  Future<int> addPurchase({
    required DateTime date,
    required String store,
    double? total,
  }) => into(purchases).insert(
    PurchasesCompanion.insert(date: date, store: store, total: total ?? 0.0),
  );

  Future<void> updatePurchase({
    required int id,
    required DateTime date,
    required String store,
    required double total,
  }) async {
    await (update(purchases)..where((tbl) => tbl.id.equals(id))).write(
      PurchasesCompanion(
        date: Value(date),
        store: Value(store),
        total: Value(total),
      ),
    );
  }

  Future<int> deletePurchase(int id) =>
      (delete(purchases)..where((tbl) => tbl.id.equals(id))).go();

  Future<int> findOrCreatePurchase(DateTime date, String store) async {
    final searchDate = DateTime(date.year, date.month, date.day);
    final existing =
        await (select(purchases)
              ..where((p) => p.date.equals(searchDate) & p.store.equals(store)))
            .getSingleOrNull();
    if (existing != null) {
      return existing.id;
    } else {
      return addPurchase(date: searchDate, store: store);
    }
  }

  /// --- Purchase Items ---
  Stream<List<PurchaseItem>> watchItems(int purchaseId) {
    return (select(
      purchaseItems,
    )..where((t) => t.purchaseId.equals(purchaseId))).watch();
  }

  Stream<int> watchPurchaseItemCountStream(int purchaseId) {
    return (select(purchaseItems)
          ..where((tbl) => tbl.purchaseId.equals(purchaseId)))
        .watch()
        .map((items) => items.length);
  }

  Future<int> addItem({
    required int purchaseId,
    required String name,
    required double qty,
    double? unitPrice,
    String? unit,
    String? category,
    double? finalPrice,
  }) {
    return into(purchaseItems).insert(
      PurchaseItemsCompanion.insert(
        purchaseId: purchaseId,
        name: name,
        qty: qty,
        unitPrice: Value(unitPrice ?? 0.0),
        unit: Value(unit),
        category: Value(category),
        finalPrice: Value(finalPrice),
      ),
    );
  }

  Future<void> updateItem({
    required int itemId,
    required String name,
    required double qty,
    String? unit,
    String? category,
    double? finalPrice,
  }) async {
    await (update(purchaseItems)..where((t) => t.id.equals(itemId))).write(
      PurchaseItemsCompanion(
        name: Value(name),
        qty: Value(qty),
        unit: Value(unit),
        category: Value(category),
        finalPrice: Value(finalPrice),
      ),
    );
  }

  Future<void> deleteItem(int itemId) async {
    await (delete(purchaseItems)..where((t) => t.id.equals(itemId))).go();
  }

  Future<List<PurchaseItem>> getItemsForPurchases(List<int> purchaseIds) {
    return (select(
      purchaseItems,
    )..where((t) => t.purchaseId.isIn(purchaseIds))).get();
  }

  Future<PurchaseItem?> getLatestItemDetails(String name) async {
    final query =
        (select(purchaseItems).join([
            innerJoin(
              purchases,
              purchases.id.equalsExp(purchaseItems.purchaseId),
            ),
          ])
          ..where(purchaseItems.name.equals(name))
          ..orderBy([OrderingTerm.desc(purchases.date)])
          ..limit(1));
    final result = await query.getSingleOrNull();
    if (result != null) {
      return result.readTable(purchaseItems);
    }
    return null;
  }

  // Replace the existing method with this one
  Future<void> recalculateAndUpdateTotal(int purchaseId) async {
    // 1. Get all items for the purchase
    final items = await (select(
      purchaseItems,
    )..where((t) => t.purchaseId.equals(purchaseId))).get();

    // 2. Sum their prices
    double total = 0;
    for (final item in items) {
      total += item.finalPrice ?? (item.qty * item.unitPrice);
    }

    // 3. Write the new total directly without a pre-read
    await (update(purchases)..where((tbl) => tbl.id.equals(purchaseId))).write(
      PurchasesCompanion(total: Value(total)),
    );
  }

  /// --- Dashboard & Reports Queries ---
  Stream<double> watchTotalSpentForMonth(DateTime? month) {
    final theMonth = month ?? DateTime.now();
    final startDate = DateTime(theMonth.year, theMonth.month, 1);
    final endDate = DateTime(theMonth.year, theMonth.month + 1, 1);
    return (select(purchases)..where(
          (t) =>
              t.date.isBiggerOrEqualValue(startDate) &
              t.date.isSmallerThanValue(endDate),
        ))
        .watch()
        .map((rows) {
          return rows.fold(0.0, (sum, purchase) => sum + purchase.total);
        });
  }

  Stream<int> watchTotalItemsForMonth(DateTime? month) {
    final theMonth = month ?? DateTime.now();
    final startDate = DateTime(theMonth.year, theMonth.month, 1);
    final endDate = DateTime(theMonth.year, theMonth.month + 1, 1);
    final query =
        select(purchaseItems).join([
          innerJoin(
            purchases,
            purchases.id.equalsExp(purchaseItems.purchaseId),
          ),
        ])..where(
          purchases.date.isBiggerOrEqualValue(startDate) &
              purchases.date.isSmallerThanValue(endDate),
        );
    return query.watch().map((rows) => rows.length);
  }

  Stream<List<CategorySpend>> watchCategorySpendingForMonth(DateTime? month) {
    final theMonth = month ?? DateTime.now();
    final startDate = DateTime(theMonth.year, theMonth.month, 1);
    final endDate = DateTime(theMonth.year, theMonth.month + 1, 1);
    final purchasesInMonth = select(purchases)
      ..where(
        (p) =>
            p.date.isBiggerOrEqualValue(startDate) &
            p.date.isSmallerThanValue(endDate),
      );
    final query = purchasesInMonth.join([
      innerJoin(
        purchaseItems,
        purchaseItems.purchaseId.equalsExp(purchases.id),
      ),
    ]);
    return query.watch().map((rows) {
      final categoryTotals = <String, double>{};
      for (final row in rows) {
        final item = row.readTable(purchaseItems);
        final category = item.category ?? 'Uncategorized';
        final price = item.finalPrice ?? 0.0;
        categoryTotals[category] = (categoryTotals[category] ?? 0) + price;
      }
      return categoryTotals.entries
          .map((e) => CategorySpend(e.key, e.value))
          .toList()
        ..sort((a, b) => b.total.compareTo(a.total));
    });
  }

  Stream<List<StoreSpend>> watchStoreSpendingForMonth(DateTime? month) {
    final theMonth = month ?? DateTime.now();
    final startDate = DateTime(theMonth.year, theMonth.month, 1);
    final endDate = DateTime(theMonth.year, theMonth.month + 1, 1);
    return (select(purchases)..where(
          (p) =>
              p.date.isBiggerOrEqualValue(startDate) &
              p.date.isSmallerThanValue(endDate),
        ))
        .watch()
        .map((purchases) {
          final storeTotals = <String, double>{};
          for (final purchase in purchases) {
            storeTotals[purchase.store] =
                (storeTotals[purchase.store] ?? 0) + purchase.total;
          }
          return storeTotals.entries
              .map((e) => StoreSpend(e.key, e.value))
              .toList()
            ..sort((a, b) => b.total.compareTo(a.total));
        });
  }

  Future<List<MonthlyTotal>> getMonthlyTotals(
    DateTime startDate,
    DateTime endDate,
  ) async {
    final purchasesInDateRange =
        await (select(purchases)..where(
              (p) =>
                  p.date.isBiggerOrEqualValue(startDate) &
                  p.date.isSmallerThanValue(endDate),
            ))
            .get();
    final monthlyTotals = <DateTime, double>{};
    for (final purchase in purchasesInDateRange) {
      final monthKey = DateTime(purchase.date.year, purchase.date.month, 1);
      monthlyTotals[monthKey] = (monthlyTotals[monthKey] ?? 0) + purchase.total;
    }
    final result = monthlyTotals.entries
        .map((e) => MonthlyTotal(e.key, e.value))
        .toList();
    result.sort((a, b) => a.month.compareTo(b.month));
    return result;
  }

  Future<YearlySummary> getYearlySummary(int year) async {
    final startDate = DateTime(year, 1, 1);
    final endDate = DateTime(year + 1, 1, 1);
    final purchasesInYear =
        await (select(purchases)..where(
              (p) =>
                  p.date.isBiggerOrEqualValue(startDate) &
                  p.date.isSmallerThanValue(endDate),
            ))
            .get();
    if (purchasesInYear.isEmpty) {
      return const YearlySummary(
        totalSpend: 0,
        averageMonthlySpend: 0,
        busiestMonth: 'N/A',
        mostFrequentedStore: 'N/A',
      );
    }
    final totalSpend = purchasesInYear.fold(0.0, (sum, p) => sum + p.total);
    final averageMonthlySpend = totalSpend / 12;
    final monthlyTotals = <int, double>{};
    for (final purchase in purchasesInYear) {
      final month = purchase.date.month;
      monthlyTotals[month] = (monthlyTotals[month] ?? 0) + purchase.total;
    }
    final busiestMonthEntry = monthlyTotals.entries.reduce(
      (a, b) => a.value > b.value ? a : b,
    );
    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final busiestMonth = '${monthNames[busiestMonthEntry.key - 1]} $year';
    final storeCounts = <String, int>{};
    for (final purchase in purchasesInYear) {
      storeCounts[purchase.store] = (storeCounts[purchase.store] ?? 0) + 1;
    }
    final mostFrequentedStoreEntry = storeCounts.entries.reduce(
      (a, b) => a.value > b.value ? a : b,
    );
    final mostFrequentedStore = mostFrequentedStoreEntry.key;
    return YearlySummary(
      totalSpend: totalSpend,
      averageMonthlySpend: averageMonthlySpend,
      busiestMonth: busiestMonth,
      mostFrequentedStore: mostFrequentedStore,
    );
  }

  Future<List<String>> getUniqueItemNames() async {
    final query = select(purchaseItems, distinct: true);
    final items = await query.get();
    return items.map((item) => item.name).toSet().toList()..sort();
  }

  Future<List<ItemPricePoint>> getItemPriceTrend(String itemName) async {
    final query = select(purchaseItems).join([
      innerJoin(purchases, purchases.id.equalsExp(purchaseItems.purchaseId)),
    ])..where(purchaseItems.name.equals(itemName));
    final rows = await query.get();
    final pricePoints = rows.map((row) {
      final item = row.readTable(purchaseItems);
      final purchase = row.readTable(purchases);
      final unitPrice =
          (item.finalPrice ?? 0.0) / (item.qty > 0 ? item.qty : 1);
      return ItemPricePoint(purchase.date, unitPrice);
    }).toList();
    pricePoints.sort((a, b) => a.date.compareTo(b.date));
    return pricePoints;
  }

  Future<List<ShoppingListItem>> getShoppingListItems() async {
    final query = select(purchaseItems).join([
      innerJoin(purchases, purchases.id.equalsExp(purchaseItems.purchaseId)),
    ]);
    final rows = await query.get();
    final itemsByName = <String, List<TypedResult>>{};
    for (final row in rows) {
      final itemName = row.readTable(purchaseItems).name;
      (itemsByName[itemName] ??= []).add(row);
    }
    final result = <ShoppingListItem>[];
    for (final entry in itemsByName.entries) {
      final allPurchasesOfItem = entry.value;
      allPurchasesOfItem.sort((a, b) {
        final dateA = a.readTable(purchases).date;
        final dateB = b.readTable(purchases).date;
        return dateB.compareTo(dateA);
      });
      final latestPurchaseRow = allPurchasesOfItem.first;
      final latestItem = latestPurchaseRow.readTable(purchaseItems);
      final latestPurchase = latestPurchaseRow.readTable(purchases);
      result.add(
        ShoppingListItem(
          name: latestItem.name,
          lastQty: latestItem.qty,
          unit: latestItem.unit,
          lastBought: latestPurchase.date,
        ),
      );
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }
}
