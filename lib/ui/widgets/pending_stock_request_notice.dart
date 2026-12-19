import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/inventory.dart';
import '../../logic/inventory_approval.dart';
import '../../logic/inventory_controller.dart';
import '../../services/app_logger.dart';
import 'app_dialog.dart';

const String _fontFam = 'Hellix';

/// The pending restock / write-off ([type]) for [productId], or null when
/// there is none or the lookup fails. The server still refuses a duplicate on
/// submit, so a failed lookup only means the form opens as usual.
Future<PendingStockRequest?> lookUpPendingStockRequest(
  InventoryController controller,
  String productId,
  InventoryApprovalType type,
) async {
  try {
    return await controller.fetchPendingStockRequest(productId, type);
  } catch (error, stackTrace) {
    AppLogger.error(
      'Pending stock request lookup failed',
      error: error,
      stackTrace: stackTrace,
    );
    return null;
  }
}

/// Tells a staff member the item already has the same request pending.
Future<void> showPendingStockRequestDialog(
  BuildContext context, {
  required String itemName,
  required PendingStockRequest pending,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => AppDialog(
    icon: LucideIcons.circleAlert,
    color: Colors.orange,
    title: pending.title,
    subtitle: itemName,
    actions: [
      ElevatedButton(
        key: const ValueKey('already-pending-ok'),
        onPressed: () => Navigator.pop(dialogContext),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: const Text(
          'OK',
          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: _fontFam),
        ),
      ),
    ],
    child: Text(
      pending.message,
      style: const TextStyle(fontSize: 14, height: 1.4, fontFamily: _fontFam),
    ),
  ),
);

/// Shows the "already requested" notice when [item] has a pending request of
/// [type]. Returns true when it did, so the caller should not open its form.
Future<bool> showPendingStockRequestNoticeIfAny(
  BuildContext context, {
  required InventoryController controller,
  required InventoryItem item,
  required InventoryApprovalType type,
}) async {
  final pending = await lookUpPendingStockRequest(controller, item.id, type);
  if (pending == null) return false;
  if (context.mounted) {
    await showPendingStockRequestDialog(
      context,
      itemName: item.name,
      pending: pending,
    );
  }
  return true;
}
