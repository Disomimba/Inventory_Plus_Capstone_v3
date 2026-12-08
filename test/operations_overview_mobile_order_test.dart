import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/data/inventory.dart';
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
    if (now.hour > 0) {
      expect(find.text('₱50'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
