import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/data/inventory.dart';
import 'package:inventory_plus/logic/combined_report_rows.dart';
import 'package:inventory_plus/ui/reports/inventory_report_generator.dart';

InventoryItem _item(String id, String name, double price) => InventoryItem(
  id: id,
  name: name,
  sku: 'SKU-$id',
  price: price,
  quantity: 10,
  maxQuantity: 100,
  category: 'Tools',
  description: '',
  imageUrl: '',
);

InventoryReportEntry _stock(InventoryItem item, {double out = 0}) =>
    InventoryReportEntry(
      sku: item.sku,
      name: item.name,
      unit: 'pcs',
      beginningQty: 10 + out,
      received: 0,
      issued: out,
      endingQty: 10,
      unitCost: item.price,
    );

CustomerOrder _order(List<CustomerOrderItem> lines) => CustomerOrder(
  id: 'order',
  items: lines,
  status: 'completed',
  createdAt: DateTime(2026, 12, 20, 10),
  totalAmount: 0,
);

void main() {
  test('joins each item\'s sales to its stock row, best sellers first', () {
    final hammer = _item('h', 'Hammer', 250);
    final brush = _item('b', 'Brush', 50);
    final nails = _item('n', 'Nails', 5);
    final items = [hammer, brush, nails];
    final rows = combinedReportRows(
      [
        _order([
          CustomerOrderItem(
            productId: 'b',
            productName: 'Brush',
            quantity: 2,
            unitPrice: 50,
            lineTotal: 100,
          ),
          CustomerOrderItem(
            productId: 'h',
            productName: 'Hammer',
            quantity: 1,
            unitPrice: 250,
            lineTotal: 250,
          ),
        ]),
        _order([
          // No line total stored: falls back to price x quantity.
          CustomerOrderItem(
            productId: 'b',
            productName: 'Brush',
            quantity: 1,
            unitPrice: 50,
          ),
          // Sold, but since removed from the inventory: not listed.
          CustomerOrderItem(
            productId: 'gone',
            productName: 'Old Roller',
            quantity: 4,
            unitPrice: 30,
            lineTotal: 120,
          ),
        ]),
      ],
      [_stock(hammer, out: 1), _stock(brush, out: 3), _stock(nails)],
      items,
    );

    // Old Roller is no longer in the inventory, so it gets no row.
    expect(rows.map((r) => r.name), ['Hammer', 'Brush', 'Nails']);
    final brushRow = rows[1];
    expect(brushRow.qtySold, 3);
    expect(brushRow.sales, 150);
    expect(brushRow.stockOut, 3);
    final nailsRow = rows[2];
    expect(nailsRow.qtySold, 0);
    expect(nailsRow.sales, 0);
    expect(nailsRow.stockValue, 50);
  });
}
