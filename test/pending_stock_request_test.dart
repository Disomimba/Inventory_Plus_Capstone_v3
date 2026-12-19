import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/logic/inventory_approval.dart';
import 'package:inventory_plus/ui/widgets/pending_stock_request_notice.dart';

void main() {
  final requestedAt = DateTime(2026, 12, 20, 14, 5);
  Map<String, dynamic> json(String type, num quantity) => {
    'request_type': type,
    'product_name': 'Claw Hammer',
    'requested_by_name': 'Helper 1',
    'requested_by_role': 'helper',
    'requested_at': requestedAt.toUtc().toIso8601String(),
    'quantity': quantity,
    'unit': 'pcs',
  };

  test('write-off message names who reported the item and when', () {
    final pending = PendingStockRequest.fromJson(json('write_off', 1));
    expect(pending.type, InventoryApprovalType.writeOff);
    expect(pending.requestedAt, requestedAt);
    expect(pending.title, 'Already reported');
    expect(
      pending.message,
      'Already reported as write-off by Helper 1 (Helper) on Dec 20, '
      '2:05 PM (1 pcs). It is waiting for Admin review.',
    );
  });

  test('the alert names the requester for every staff role', () {
    const roles = {
      'cashier': 'Cashier',
      'helper': 'Helper',
      'bodegero': 'Bodegero',
      'staff': 'Staff',
    };
    for (final MapEntry(key: role, value: label) in roles.entries) {
      final pending = PendingStockRequest.fromJson({
        ...json('restock', 5),
        'requested_by_name': 'Ana',
        'requested_by_role': role,
      });
      expect(
        pending.message,
        startsWith('Restock already requested by Ana ($label) on Dec 20'),
        reason: role,
      );
    }
  });

  test('restock message names who requested it and when', () {
    final pending = PendingStockRequest.fromJson(json('restock', 10));
    expect(pending.type, InventoryApprovalType.restock);
    expect(pending.title, 'Restock already requested');
    expect(
      pending.message,
      'Restock already requested by Helper 1 (Helper) on Dec 20, '
      '2:05 PM (10 pcs). It is waiting for Admin review.',
    );
  });

  test(
    'missing type uses the fallback and missing details still read well',
    () {
      final pending = PendingStockRequest.fromJson(
        const {},
        fallbackType: InventoryApprovalType.restock,
      );
      expect(
        pending.message,
        'Restock already requested by another staff member. '
        'It is waiting for Admin review.',
      );
    },
  );

  testWidgets('notice dialog shows the message and closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPendingStockRequestDialog(
              context,
              itemName: 'Claw Hammer',
              pending: PendingStockRequest.fromJson(json('restock', 10)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Restock already requested'), findsOneWidget);
    expect(find.textContaining('by Helper 1 (Helper)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('already-pending-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Restock already requested'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
