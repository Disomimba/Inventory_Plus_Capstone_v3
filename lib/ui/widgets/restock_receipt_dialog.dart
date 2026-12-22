import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../logic/inventory_approval.dart';
import '../../logic/inventory_controller.dart';
import 'app_dialog.dart';
import 'approval_proof_picker.dart';

Future<bool> showRestockReceiptDialog({
  required BuildContext context,
  required InventoryController controller,
  required InventoryApprovalRequest request,
}) async {
  const accent = Color(0xFFC83D08);
  const ink = Color(0xFF211F1D);
  const muted = Color(0xFF756D67);
  final quantity = TextEditingController(
    text: _formatQuantity(request.orderedQuantity ?? request.quantity),
  );
  ApprovalProofSelection? proof;
  bool busy = false;
  String? error;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AppDialog(
        icon: LucideIcons.packageCheck,
        color: accent,
        title: 'Receive restock delivery',
        subtitle: request.productName,
        maxWidth: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7F2),
                border: Border.all(color: const Color(0xFFF3D8C8)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _summaryValue(
                      'Staff requested',
                      '${_formatQuantity(request.quantity)} ${request.unit}',
                      ink,
                      muted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _summaryValue(
                      'Admin ordered',
                      '${_formatQuantity(request.orderedQuantity ?? 0)} ${request.unit}',
                      ink,
                      muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Quantity actually received',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: quantity,
              autofocus: true,
              enabled: !busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                suffixText: request.unit,
                hintText: 'Enter the delivered amount',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Stock will increase by the amount received after you confirm.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            if (!controller.isAdmin) ...[
              const SizedBox(height: 20),
              ApprovalProofPicker(
                busy: busy,
                title: 'Delivery photo',
                description:
                    'Take or select a photo of the items that arrived.',
                onChanged: (value) => proof = value,
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  error!,
                  style: const TextStyle(
                    color: Color(0xFFB42318),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: busy ? null : () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accent),
            onPressed: busy
                ? null
                : () async {
                    final value = double.tryParse(quantity.text.trim());
                    if (value == null || !value.isFinite || value <= 0) {
                      setDialogState(
                        () => error = 'Enter the quantity that arrived.',
                      );
                      return;
                    }
                    if (!controller.isAdmin && proof == null) {
                      setDialogState(
                        () => error = 'Add a delivery photo to continue.',
                      );
                      return;
                    }
                    setDialogState(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await controller.receiveRestock(
                        request.id,
                        value,
                        proofBytes: proof?.bytes,
                        proofFileName: proof?.fileName,
                        proofMimeType: proof?.mimeType,
                      );
                      if (dialogContext.mounted)
                        Navigator.pop(dialogContext, true);
                    } catch (failure) {
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          busy = false;
                          error =
                              failure.toString().contains(
                                'Unsupported evidence action',
                              )
                              ? 'Delivery photos are temporarily unavailable. Please ask an admin to receive this order.'
                              : 'Could not record the delivery. Please try again.';
                        });
                      }
                    }
                  },
            child: Text(busy ? 'Saving...' : 'Confirm receipt'),
          ),
        ],
      ),
    ),
  );
  quantity.dispose();
  return result == true;
}

Widget _summaryValue(String label, String value, Color ink, Color muted) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: muted)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            color: ink,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );

String _formatQuantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(2);
