import '../data/inventory.dart';
import '../ui/reports/combined_report_generator.dart';
import '../ui/reports/inventory_report_generator.dart';

/// The rows of the shared sales & inventory table: each item's stock
/// movement with the quantity and sales on [orders]. [stock] holds one entry
/// per item, in the same order as [items]. Only items in the inventory are
/// listed. Best sellers first, then the rest by name.
List<CombinedReportRow> combinedReportRows(
  List<CustomerOrder> orders,
  List<InventoryReportEntry> stock,
  List<InventoryItem> items,
) {
  final sold = <String, double>{};
  final salesById = <String, double>{};
  for (final order in orders) {
    for (final line in order.items) {
      final id = line.productId;
      if (id.isEmpty) continue;
      sold[id] = (sold[id] ?? 0) + line.quantity;
      salesById[id] =
          (salesById[id] ?? 0) +
          (line.lineTotal ?? (line.unitPrice ?? 0) * line.quantity);
    }
  }
  final rows = <CombinedReportRow>[];
  for (var i = 0; i < items.length && i < stock.length; i++) {
    final id = items[i].id;
    final entry = stock[i];
    rows.add(
      CombinedReportRow(
        sku: entry.sku,
        name: entry.name,
        unit: entry.unit,
        beginningQty: entry.beginningQty,
        stockIn: entry.received,
        stockOut: entry.issued,
        endingQty: entry.endingQty,
        unitPrice: entry.unitCost,
        qtySold: sold[id] ?? 0,
        sales: salesById[id] ?? 0,
      ),
    );
  }
  rows.sort((a, b) {
    final bySales = b.sales.compareTo(a.sales);
    if (bySales != 0) return bySales;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return rows;
}
