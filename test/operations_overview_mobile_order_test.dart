import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/data/inventory.dart';
import 'package:inventory_plus/logic/inventory_approval.dart';
import 'package:inventory_plus/ui/widgets/operations_overview.dart';

void main() {
  testWidgets('mobile puts attention panel immediately after sales graph', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationsOverview(
            name: 'Admin',
            orders: const [],
            items: const [],
            approvals: const [],
            approvalCount: 0,
            presence: null,
            onOrders: () {},
            onApprovals: () {},
            onInventory: () {},
            onStaff: () {},
            onPayments: () {},
          ),
        ),
      ),
    );

    final salesY = tester.getTopLeft(find.text('Sales today')).dy;
    final attentionY = tester.getTopLeft(find.text('Needs your attention')).dy;
    final queueY = tester.getTopLeft(find.text('Order queue')).dy;
    expect(salesY, lessThan(attentionY));
    expect(attentionY, lessThan(queueY));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sales card labels hourly cash and GCash bars without hovering', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();
    final orders = [
      CustomerOrder(
        id: 'early',
        items: const [],
        status: 'completed',
        createdAt: DateTime(now.year, now.month, now.day),
        totalAmount: 50,
      ),
      CustomerOrder(
        id: 'latest',
        items: const [],
        status: 'completed',
        createdAt: DateTime(now.year, now.month, now.day, now.hour),
        totalAmount: 123.45,
        paymentMode: 'gcash',
      ),
      CustomerOrder(
        id: 'latest-cash',
        items: const [],
        status: 'completed',
        createdAt: DateTime(now.year, now.month, now.day, now.hour),
        totalAmount: 20,
        paymentMode: 'cash',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationsOverview(
            name: 'Admin',
            orders: orders,
            items: const [],
            approvals: const [],
            approvalCount: 0,
            presence: null,
            onOrders: () {},
            onApprovals: () {},
            onInventory: () {},
            onStaff: () {},
            onPayments: () {},
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('hourly-sales-bars')), findsOneWidget);
    expect(
      find.byKey(ValueKey('hourly-sales-cash-${now.hour}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('hourly-sales-gcash-${now.hour}')),
      findsOneWidget,
    );
    final label = tester.widget<Text>(
      find.byKey(ValueKey('hourly-sales-value-${now.hour}')),
    );
    expect(label.data, now.hour == 0 ? '₱193.45' : '₱143.45');

    // Y axis: round labels, and the bar's base sits on the ₱0 line.
    final axis = find.byKey(const ValueKey('hourly-sales-y-axis'));
    expect(axis, findsOneWidget);
    final zero = find.descendant(
      of: axis,
      matching: find.byKey(const ValueKey('y-axis-label-0.0')),
    );
    expect(zero, findsOneWidget);
    expect(
      find.descendant(
        of: axis,
        matching: find.text(now.hour == 0 ? '₱200' : '₱150'),
      ),
      findsOneWidget,
    );
    final barBottom = tester
        .getBottomLeft(find.byKey(ValueKey('hourly-sales-cash-${now.hour}')))
        .dy;
    expect(barBottom, closeTo(tester.getTopLeft(zero).dy + 7, 0.5));
    if (now.hour > 0) {
      // The 12 AM bar's own value label (₱50 can also be an axis label).
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('hourly-sales-bars')),
          matching: find.text('₱50'),
        ),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'order queue column scrolls to every order instead of "+N more"',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final orders = [
        for (var i = 1; i <= 14; i++)
          CustomerOrder(
            id: 'ord-${i.toString().padLeft(2, '0')}',
            items: const [],
            status: 'prepared',
            createdAt: now.subtract(Duration(minutes: i)),
            totalAmount: 10,
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OperationsOverview(
              name: 'Admin',
              orders: orders,
              items: const [],
              approvals: const [],
              approvalCount: 0,
              presence: null,
              onOrders: () {},
              onApprovals: () {},
              onInventory: () {},
              onStaff: () {},
              onPayments: () {},
            ),
          ),
        ),
      );

      expect(find.textContaining(RegExp(r'^\+\d+ more')), findsNothing);
      final list = find.byKey(
        const ValueKey('order-queue-list-Ready for release'),
      );
      expect(list, findsOneWidget);
      expect(find.byType(Scrollbar), findsWidgets);
      expect(tester.getSize(list).height, lessThanOrEqualTo(420));

      final lastCard = find.text('ORD-14');
      await tester.scrollUntilVisible(
        lastCard,
        120,
        scrollable: find.descendant(
          of: list,
          matching: find.byType(Scrollable),
        ),
      );
      expect(lastCard, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('pending approvals list scrolls to every request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();
    final approvals = [
      for (var i = 1; i <= 15; i++)
        InventoryApprovalRequest(
          id: 'req-$i',
          locationId: 'loc',
          locationName: 'Store',
          type: InventoryApprovalType.restock,
          status: InventoryApprovalStatus.pending,
          requestedById: 'staff',
          requestedByName: 'Staff',
          requestedByRole: 'cashier',
          requestedAt: now.subtract(Duration(minutes: i)),
          productId: 'p$i',
          productName: 'Product $i',
          productSku: 'SKU$i',
          unit: 'pc',
          quantity: 1,
          stockAtRequest: 0,
          currentStock: 0,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationsOverview(
            name: 'Admin',
            orders: const [],
            items: const [],
            approvals: approvals,
            approvalCount: approvals.length,
            presence: null,
            onOrders: () {},
            onApprovals: () {},
            onInventory: () {},
            onStaff: () {},
            onPayments: () {},
          ),
        ),
      ),
    );

    final list = find.byKey(const ValueKey('pending-approvals-list'));
    expect(list, findsOneWidget);
    expect(find.text('Approvals · 15'), findsOneWidget);
    expect(tester.getSize(list).height, lessThanOrEqualTo(200));

    final last = find.text('Product 15');
    await tester.scrollUntilVisible(
      last,
      60,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(last, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
