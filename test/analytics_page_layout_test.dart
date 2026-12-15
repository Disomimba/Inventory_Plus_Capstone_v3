import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/data/inventory.dart';
import 'package:inventory_plus/logic/inventory_controller.dart';
import 'package:inventory_plus/ui/analytics_page.dart';

class _AnalyticsLayoutController extends InventoryController {
  final _sold = InventoryItem(
    id: 'sold',
    name: 'Sold paint',
    sku: 'SOLD',
    price: 100,
    quantity: 5,
    maxQuantity: 20,
    category: 'Paint',
    description: '',
    imageUrl: '',
  );

  final _dead = InventoryItem(
    id: 'dead',
    name: 'Unsold paint',
    sku: 'DEAD',
    price: 50,
    quantity: 3,
    maxQuantity: 20,
    category: 'Paint',
    description: '',
    imageUrl: '',
  );

  @override
  List<InventoryItem> get allItems => [_sold, _dead];

  @override
  Future<Map<String, dynamic>> loadAnalyticsSummary({
    required DateTime periodStart,
    required DateTime periodEnd,
    required DateTime previousStart,
    required DateTime monthStart,
  }) async => {
    'revenue': 100,
    'units_sold': 1,
    'order_count': 1,
    'previous_revenue': 50,
    'categories': {'Paint': 100},
    'stock': {
      'dead': {'last_sale': null},
    },
  };

  @override
  Future<List<CustomerOrder>> loadAnalyticsSalesExport({
    required DateTime start,
    required DateTime endExclusive,
  }) async => [
    CustomerOrder(
      id: 'order',
      status: 'completed',
      createdAt: DateTime.now(),
      totalAmount: 100,
      items: [
        CustomerOrderItem(
          productId: 'sold',
          productName: 'Sold paint',
          quantity: 1,
        ),
      ],
    ),
  ];
}

void main() {
  testWidgets('populated analytics cards render at desktop width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalyticsPage(
            controller: _AnalyticsLayoutController(),
            isActive: true,
            onOpenInventory: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    double cardHeight(String title) => tester
        .getSize(
          find
              .ancestor(of: find.text(title), matching: find.byType(Container))
              .first,
        )
        .height;

    await tester.scrollUntilVisible(find.text('Sales by category'), 400);
    await tester.pumpAndSettle();
    expect(
      cardHeight('Sales by category'),
      closeTo(cardHeight('Sales by day of week'), 0.1),
    );

    await tester.scrollUntilVisible(find.text('Dead stock watch'), 400);
    await tester.pumpAndSettle();
    expect(find.text('Product performance'), findsOneWidget);
    expect(
      cardHeight('Dead stock watch'),
      closeTo(cardHeight('Product performance'), 0.1),
    );
    expect(tester.takeException(), isNull);
  });
}
