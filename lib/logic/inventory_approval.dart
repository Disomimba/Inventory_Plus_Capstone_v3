import 'discount_calculation.dart';

enum InventoryApprovalType { restock, writeOff, discount }

extension InventoryApprovalTypeValue on InventoryApprovalType {
  String get databaseValue => switch (this) {
    InventoryApprovalType.restock => 'restock',
    InventoryApprovalType.writeOff => 'write_off',
    InventoryApprovalType.discount => 'discount',
  };

  String get label => switch (this) {
    InventoryApprovalType.restock => 'Restock',
    InventoryApprovalType.writeOff => 'Write-off',
    InventoryApprovalType.discount => 'Discount',
  };

  static InventoryApprovalType fromDatabase(String value) => switch (value) {
    'restock' => InventoryApprovalType.restock,
    'write_off' => InventoryApprovalType.writeOff,
    'discount' => InventoryApprovalType.discount,
    _ => throw FormatException('Unknown approval request type: $value'),
  };
}

enum InventoryApprovalStatus { pending, approved, rejected }

extension InventoryApprovalStatusValue on InventoryApprovalStatus {
  String get databaseValue => name;

  String get label => switch (this) {
    InventoryApprovalStatus.pending => 'Pending',
    InventoryApprovalStatus.approved => 'Approved',
    InventoryApprovalStatus.rejected => 'Rejected',
  };

  static InventoryApprovalStatus fromDatabase(String value) =>
      InventoryApprovalStatus.values.firstWhere(
        (status) => status.databaseValue == value,
        orElse: () =>
            throw FormatException('Unknown approval request status: $value'),
      );
}

class InventoryApprovalRequest {
  const InventoryApprovalRequest({
    required this.id,
    required this.locationId,
    required this.locationName,
    required this.type,
    required this.status,
    required this.requestedById,
    required this.requestedByName,
    required this.requestedByRole,
    required this.requestedAt,
    required this.productId,
    required this.productName,
    required this.productSku,
    required this.unit,
    required this.quantity,
    required this.stockAtRequest,
    required this.currentStock,
    this.reason,
    this.note,
    this.reviewedById,
    this.reviewedByName,
    this.reviewedAt,
    this.reviewNote,
    this.transactionId,
    this.orderedQuantity,
    this.receivedQuantity,
    this.receivedAt,
    this.receivedByName,
    this.receiptProofPath,
    this.proofStoragePath,
    this.proofFileName,
    this.proofMimeType,
    this.discountMode,
    this.discountValue,
    this.discountAmount,
    this.discountEffectivePercentage,
    this.subtotalAmount,
    this.cartItems = const <Map<String, dynamic>>[],
    this.cartFingerprint,
    this.checkoutToken,
    this.usedAt,
    this.usedOrderId,
  });

  final String id;
  final String locationId;
  final String locationName;
  final InventoryApprovalType type;
  final InventoryApprovalStatus status;
  final String requestedById;
  final String requestedByName;
  final String requestedByRole;
  final DateTime requestedAt;
  final String productId;
  final String productName;
  final String productSku;
  final String unit;
  final double quantity;
  final double stockAtRequest;
  final double currentStock;
  final String? reason;
  final String? note;
  final String? reviewedById;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final String? transactionId;
  final double? orderedQuantity;
  final double? receivedQuantity;
  final DateTime? receivedAt;
  final String? receivedByName;
  final String? receiptProofPath;
  final String? proofStoragePath;
  final String? proofFileName;
  final String? proofMimeType;
  final String? discountMode;
  final double? discountValue;
  final double? discountAmount;
  final double? discountEffectivePercentage;
  final double? subtotalAmount;
  final List<Map<String, dynamic>> cartItems;
  final String? cartFingerprint;
  final String? checkoutToken;
  final DateTime? usedAt;
  final String? usedOrderId;

  bool get hasProof => proofStoragePath?.isNotEmpty ?? false;

  bool get isDiscount => type == InventoryApprovalType.discount;

  bool get isAwaitingDelivery =>
      type == InventoryApprovalType.restock &&
      orderedQuantity != null &&
      receivedAt == null;

  String get displayStatus => isDiscount && usedAt != null
      ? 'Used'
      : type == InventoryApprovalType.restock && orderedQuantity != null
      ? (receivedAt == null ? 'Awaiting delivery' : 'Received')
      : status.label;

  String get discountDisplay {
    final value = discountValue ?? 0;
    if (discountMode == 'amount') return '₱${value.toStringAsFixed(2)}';
    return '${value == value.roundToDouble() ? value.toInt() : value}%';
  }

  double get resultingTotal => (subtotalAmount ?? 0) - (discountAmount ?? 0);

  bool authorizesDiscountCheckout({
    required String mode,
    required double enteredValue,
    required double subtotal,
    required double monetaryDiscount,
    required String cartToken,
  }) {
    const tolerance = 0.005;
    return isDiscount &&
        status == InventoryApprovalStatus.approved &&
        usedAt == null &&
        checkoutToken == cartToken &&
        discountMode == mode &&
        ((discountValue ?? -1) - enteredValue).abs() < tolerance &&
        ((subtotalAmount ?? -1) - subtotal).abs() < tolerance &&
        ((discountAmount ?? -1) - monetaryDiscount).abs() < tolerance;
  }

  double get resultingStock => type == InventoryApprovalType.restock
      ? currentStock + quantity
      : currentStock - quantity;

  bool get hasStockConflict =>
      type == InventoryApprovalType.writeOff && quantity > currentStock;

  factory InventoryApprovalRequest.fromJson(Map<String, dynamic> json) {
    double number(String key) => (json[key] as num?)?.toDouble() ?? 0;
    DateTime? optionalDate(String key) => json[key] == null
        ? null
        : DateTime.parse(json[key].toString()).toLocal();

    final rawDiscountMode = json['discount_mode']?.toString();
    final normalizedDiscountMode = rawDiscountMode == null
        ? null
        : DiscountModeValue.fromDatabase(rawDiscountMode).databaseValue;
    final rawCartItems = json['cart_items'];
    final cartItems = rawCartItems is List
        ? rawCartItems
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList(growable: false)
        : const <Map<String, dynamic>>[];

    return InventoryApprovalRequest(
      id: json['id'].toString(),
      locationId: json['location_id'].toString(),
      locationName: json['location_name']?.toString().trim().isNotEmpty == true
          ? json['location_name'].toString().trim()
          : 'Store location',
      type: InventoryApprovalTypeValue.fromDatabase(
        json['request_type'].toString(),
      ),
      status: InventoryApprovalStatusValue.fromDatabase(
        json['status'].toString(),
      ),
      requestedById: json['requested_by_id'].toString(),
      requestedByName: json['requested_by_name']?.toString() ?? 'Unknown User',
      requestedByRole: json['requested_by_role']?.toString() ?? 'staff',
      requestedAt: DateTime.parse(json['requested_at'].toString()).toLocal(),
      productId: json['product_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      productSku: json['product_sku']?.toString() ?? '',
      unit: json['unit']?.toString() ?? 'pcs',
      quantity: number('requested_quantity'),
      stockAtRequest: number('stock_at_request'),
      currentStock: number('current_stock'),
      reason: json['reason']?.toString(),
      note: json['note']?.toString(),
      reviewedById: json['reviewed_by_id']?.toString(),
      reviewedByName: json['reviewed_by_name']?.toString(),
      reviewedAt: optionalDate('reviewed_at'),
      reviewNote: json['review_note']?.toString(),
      transactionId: json['transaction_id']?.toString(),
      orderedQuantity: (json['ordered_quantity'] as num?)?.toDouble(),
      receivedQuantity: (json['received_quantity'] as num?)?.toDouble(),
      receivedAt: optionalDate('received_at'),
      receivedByName: json['received_by_name']?.toString(),
      receiptProofPath: json['receipt_proof_path']?.toString(),
      proofStoragePath: json['proof_storage_path']?.toString(),
      proofFileName: json['proof_file_name']?.toString(),
      proofMimeType: json['proof_mime_type']?.toString(),
      discountMode: normalizedDiscountMode,
      discountValue: json['discount_value'] == null
          ? null
          : number('discount_value'),
      discountAmount: json['discount_amount'] == null
          ? null
          : number('discount_amount'),
      discountEffectivePercentage: json['discount_effective_percentage'] == null
          ? null
          : number('discount_effective_percentage'),
      subtotalAmount: json['subtotal_amount'] == null
          ? null
          : number('subtotal_amount'),
      cartItems: List<Map<String, dynamic>>.unmodifiable(cartItems),
      cartFingerprint: json['cart_fingerprint']?.toString(),
      checkoutToken: json['checkout_token']?.toString(),
      usedAt: optionalDate('used_at'),
      usedOrderId: json['used_order_id']?.toString(),
    );
  }
}

/// A restock or write-off for an item that is already waiting for Admin
/// review. Only one pending request of each kind is allowed per item, so a
/// second one is refused with [message].
class PendingStockRequest {
  const PendingStockRequest({
    required this.type,
    required this.requestedByName,
    required this.requestedByRole,
    required this.requestedAt,
    required this.quantity,
    required this.unit,
    this.productName,
    this.reason,
    this.status = 'pending',
  });

  final InventoryApprovalType type;
  final String requestedByName;
  final String requestedByRole;
  final DateTime? requestedAt;
  final double quantity;
  final String unit;
  final String? productName;
  final String? reason;
  final String status;

  /// [fallbackType] is used when the JSON has no recognised `request_type`.
  factory PendingStockRequest.fromJson(
    Map<String, dynamic> json, {
    InventoryApprovalType fallbackType = InventoryApprovalType.writeOff,
  }) => PendingStockRequest(
    type: switch (json['request_type']?.toString()) {
      'restock' => InventoryApprovalType.restock,
      'write_off' => InventoryApprovalType.writeOff,
      _ => fallbackType,
    },
    requestedByName: (json['requested_by_name'] ?? '').toString().trim(),
    requestedByRole: (json['requested_by_role'] ?? '').toString().trim(),
    requestedAt: DateTime.tryParse(
      (json['requested_at'] ?? '').toString(),
    )?.toLocal(),
    quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
    unit: (json['unit'] ?? '').toString(),
    productName: json['product_name']?.toString(),
    reason: json['reason']?.toString(),
    status: json['status']?.toString() ?? 'pending',
  );

  String get _who {
    final name = requestedByName.isEmpty
        ? 'another staff member'
        : requestedByName;
    final role = switch (requestedByRole.toLowerCase()) {
      'cashier' => 'Cashier',
      'helper' || 'order_helper' => 'Helper',
      'bodegero' => 'Bodegero',
      'staff' => 'Staff',
      _ => '',
    };
    return role.isEmpty || requestedByName.isEmpty ? name : '$name ($role)';
  }

  String get _when {
    final at = requestedAt;
    if (at == null) return '';
    final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final minute = at.minute.toString().padLeft(2, '0');
    final period = at.hour < 12 ? 'AM' : 'PM';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return ' on ${months[at.month - 1]} ${at.day}, $hour:$minute $period';
  }

  /// Short heading for the notice dialog.
  String get title => type == InventoryApprovalType.restock
      ? 'Restock already requested'
      : 'Already reported';

  String get message {
    final qty = quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toStringAsFixed(2);
    final amount = quantity > 0
        ? ' ($qty ${unit.trim()})'.replaceAll(' )', ')')
        : '';
    final what = type == InventoryApprovalType.restock
        ? 'Restock already requested'
        : 'Already reported as write-off';
    return '$what by $_who$_when$amount. '
        '${status == 'ordered' ? 'It has been ordered and is awaiting delivery.' : 'It is waiting for Admin review.'}';
  }
}

class InventoryApprovalPageKey {
  const InventoryApprovalPageKey({
    required this.accountId,
    required this.locationId,
    required this.status,
    required this.page,
    this.pageSize = 10,
    this.requestedFrom,
    this.requestedBefore,
  });

  final String accountId;
  final String locationId;
  final InventoryApprovalStatus status;
  final int page;
  final int pageSize;
  final DateTime? requestedFrom;
  final DateTime? requestedBefore;

  @override
  bool operator ==(Object other) =>
      other is InventoryApprovalPageKey &&
      other.accountId == accountId &&
      other.locationId == locationId &&
      other.status == status &&
      other.page == page &&
      other.pageSize == pageSize &&
      other.requestedFrom == requestedFrom &&
      other.requestedBefore == requestedBefore;

  @override
  int get hashCode => Object.hash(
    accountId,
    locationId,
    status,
    page,
    pageSize,
    requestedFrom,
    requestedBefore,
  );
}

class InventoryApprovalPage {
  const InventoryApprovalPage({
    required this.key,
    required this.requests,
    required this.totalCount,
    required this.loadedAt,
    this.stale = false,
  });

  final InventoryApprovalPageKey key;
  final List<InventoryApprovalRequest> requests;
  final int totalCount;
  final DateTime loadedAt;
  final bool stale;

  int get totalPages => totalCount == 0
      ? 1
      : (totalCount / key.pageSize).ceil().clamp(1, 1 << 31);

  InventoryApprovalPage markStale() => InventoryApprovalPage(
    key: key,
    requests: requests,
    totalCount: totalCount,
    loadedAt: loadedAt,
    stale: true,
  );
}

class InventoryApprovalPageCache {
  InventoryApprovalPageCache({this.maximumEntries = 6});

  final int maximumEntries;
  final Map<InventoryApprovalPageKey, InventoryApprovalPage> _entries = {};

  int get length => _entries.length;

  InventoryApprovalPage? read(InventoryApprovalPageKey key) {
    final value = _entries.remove(key);
    if (value != null) _entries[key] = value;
    return value;
  }

  void write(InventoryApprovalPage page) {
    _entries.remove(page.key);
    _entries[page.key] = page;
    while (_entries.length > maximumEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void markAllStale() {
    for (final entry in _entries.entries.toList(growable: false)) {
      _entries[entry.key] = entry.value.markStale();
    }
  }

  void clear() => _entries.clear();
}

typedef InventoryApprovalNotificationCallback =
    Future<void> Function(InventoryApprovalRequest request);
