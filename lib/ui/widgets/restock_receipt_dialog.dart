import 'package:flutter/material.dart';

import '../../logic/inventory_approval.dart';
import '../../logic/inventory_controller.dart';
import 'approval_proof_picker.dart';

Future<bool> showRestockReceiptDialog({
  required BuildContext context,
  required InventoryController controller,
  required InventoryApprovalRequest request,
}) async {
  final quantity = TextEditingController(
    text: (request.orderedQuantity ?? request.quantity).toStringAsFixed(0),
  );
  ApprovalProofSelection? proof;
  bool busy = false;
  String? error;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Mark restock received'),
        content: SizedBox(
          width: 390,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${request.productName}: ${request.orderedQuantity} ${request.unit} ordered',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: quantity,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Quantity actually received',
                ),
              ),
              if (!controller.isAdmin) ...[
                const SizedBox(height: 12),
                ApprovalProofPicker(
                  busy: busy,
                  onChanged: (value) => proof = value,
                ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    final value = double.tryParse(quantity.text.trim());
                    if (value == null || !value.isFinite || value <= 0) {
                      setDialogState(
                        () => error = 'Enter the quantity received.',
                      );
                      return;
                    }
                    if (!controller.isAdmin && proof == null) {
                      setDialogState(
                        () => error = 'Attach an image of the delivery.',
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
                      if (dialogContext.mounted)
                        setDialogState(() {
                          busy = false;
                          error = failure.toString();
                        });
                    }
                  },
            child: const Text('Confirm receipt'),
          ),
        ],
      ),
    ),
  );
  quantity.dispose();
  return result == true;
}
