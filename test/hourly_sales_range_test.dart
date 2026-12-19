import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/data/inventory.dart';
import 'package:inventory_plus/logic/hourly_sales_range.dart';
import 'package:inventory_plus/services/store_access_service.dart';
import 'package:inventory_plus/ui/widgets/operations_overview.dart';

StoreDayHours _day(String open, String close, {bool closed = false}) =>
    StoreDayHours(openingTime: open, closingTime: close, closed: closed);

void main() {
  group('storeChartHours', () {
    test('whole-hour closing does not add an hour after closing', () {
      expect(storeChartHours(_day('07:00:00', '18:00:00')), (
        first: 7,
        last: 17,
      ));
    });

    test('partial hours keep the slots they touch', () {
      expect(storeChartHours(_day('07:30', '18:15')), (first: 7, last: 18));
    });

    test(
      'closed, overnight or unreadable hours fall back to the whole day',
      () {
        expect(storeChartHours(null), isNull);
        expect(storeChartHours(_day('08:00', '17:00', closed: true)), isNull);
        expect(storeChartHours(_day('22:00', '06:00')), isNull);
        expect(storeChartHours(_day('soon', '17:00')), isNull);
      },
    );
  });

  group('hourlyChartHours', () {
    test('shows store hours when every sale is inside them', () {
      expect(
        hourlyChartHours(
          storeHours: (first: 8, last: 17),
          hoursWithSales: [9, 15],
        ),
        [8, 9, 10, 11, 12, 13, 14, 15, 16, 17],
      );
    });

    test('widens to include sales outside store hours', () {
      expect(
        hourlyChartHours(
          storeHours: (first: 8, last: 17),
          hoursWithSales: [6, 20],
        ),
        [for (var h = 6; h <= 20; h++) h],
      );
    });

    test('without store hours shows all 24 hours', () {
      expect(hourlyChartHours(storeHours: null, hoursWithSales: const []), [
        for (var h = 0; h < 24; h++) h,
      ]);
    });
  });

  testWidgets('Overview chart spans store hours and fades upcoming hours', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime.now();
    final settings = StoreAccessSettings(
      locationId: 'loc',
      openingTime: '08:00:00',
      closingTime: '17:00:00',
      staffAccessBeforeMinutes: 0,
      staffAccessAfterMinutes: 0,
      restrictStaffLogin: false,
      allowAdminAnytime: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationsOverview(
            name: 'Admin',
            orders: [
              CustomerOrder(
                id: 'late-sale',
                items: const [],
                status: 'completed',
                createdAt: DateTime(now.year, now.month, now.day, now.hour),
                totalAmount: 100,
              ),
            ],
            items: const [],
            approvals: const [],
            approvalCount: 0,
            presence: null,
            onOrders: () {},
            onApprovals: () {},
            onInventory: () {},
            onStaff: () {},
            onPayments: () {},
            storeHoursSettings: settings,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final first = math.min(8, now.hour);
    final last = now.hour > 16 ? now.hour : 16;
    for (var hour = 0; hour < 24; hour++) {
      expect(
        find.byKey(ValueKey('hourly-sales-bar-$hour')),
        hour >= first && hour <= last ? findsOneWidget : findsNothing,
        reason: 'hour $hour',
      );
    }
    expect(
      find.byKey(ValueKey('hourly-sales-cash-${now.hour}')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
