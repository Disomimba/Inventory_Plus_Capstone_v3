import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/inventory.dart';
import '../../logic/inventory_approval.dart';
import '../../logic/inventory_controller.dart' show StockStatus;
import '../../logic/staff_availability.dart';
import '../../services/staff_presence_service.dart';
import '../order_assignee_label.dart';
import '../../logic/order_assignment_status.dart';
import '../../logic/hourly_sales_range.dart';
import '../../services/store_access_service.dart' show StoreAccessSettings;
import 'chart_y_axis.dart';
import 'order_details_drawer.dart';

/// The admin landing page. All figures come from the current store snapshots.
class OperationsOverview extends StatefulWidget {
  const OperationsOverview({
    super.key,
    required this.name,
    required this.orders,
    required this.items,
    required this.approvals,
    required this.approvalCount,
    required this.presence,
    required this.onOrders,
    required this.onApprovals,
    required this.onInventory,
    required this.onStaff,
    required this.onPayments,
    this.orderUpdates,
    this.loadLoadingProof,
    this.stockStatusFor,
    this.storeHoursSettings,
  });

  final String name;
  final List<CustomerOrder> orders;
  final List<InventoryItem> items;
  final List<InventoryApprovalRequest> approvals;
  final int approvalCount;
  final StaffPresenceService? presence;
  final VoidCallback onOrders;
  final VoidCallback onApprovals;
  final VoidCallback onInventory;
  final VoidCallback onStaff;
  final VoidCallback onPayments;
  final Stream<List<CustomerOrder>>? orderUpdates;
  final Future<Map<String, dynamic>?> Function(String orderId)?
  loadLoadingProof;

  /// Admin Low/Critical rule (same as the Inventory page). When null the
  /// overview falls back to the legacy "10 or fewer" warning.
  final StockStatus Function(InventoryItem item)? stockStatusFor;

  /// Store hours from System Settings. The hourly sales chart spans today's
  /// opening to closing hours; without them it shows the whole day.
  final StoreAccessSettings? storeHoursSettings;

  static const orange = Color(0xFFC83D08);
  static const ink = Color(0xFF171717);
  static const muted = Color(0xFF817A75);
  static const line = Color(0xFFE8E3DF);
  static const canvas = Color(0xFFF7F5F3);

  @override
  State<OperationsOverview> createState() => _OperationsOverviewState();
}

class _OperationsOverviewState extends State<OperationsOverview> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  static const orange = OperationsOverview.orange;
  static const ink = OperationsOverview.ink;
  static const muted = OperationsOverview.muted;
  static const line = OperationsOverview.line;
  static const canvas = OperationsOverview.canvas;

  String get name => widget.name;
  List<CustomerOrder> get orders => widget.orders;
  List<InventoryItem> get items => widget.items;
  List<InventoryApprovalRequest> get approvals => widget.approvals;
  int get approvalCount => widget.approvalCount;
  StaffPresenceService? get presence => widget.presence;
  VoidCallback get onOrders => widget.onOrders;
  VoidCallback get onApprovals => widget.onApprovals;
  VoidCallback get onInventory => widget.onInventory;
  VoidCallback get onStaff => widget.onStaff;
  VoidCallback get onPayments => widget.onPayments;
  Stream<List<CustomerOrder>>? get orderUpdates => widget.orderUpdates;
  Future<Map<String, dynamic>?> Function(String orderId)?
  get loadLoadingProof => widget.loadLoadingProof;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayOrders =
        orders
            .where(
              (o) =>
                  !o.createdAt.isBefore(today) &&
                  o.status != 'cancelled' &&
                  o.status != 'returned',
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final sales = todayOrders.fold<double>(0, (sum, o) => sum + o.totalAmount);
    final cash = todayOrders
        .where((o) => (o.paymentMode ?? '').toLowerCase() != 'gcash')
        .fold<double>(0, (sum, o) => sum + o.totalAmount);
    final gcash = sales - cash;
    final pending = orders.where((o) => o.status == 'pending').toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final waiting = pending.where(orderIsWaitingForStaff).toList();
    final preparing = pending.where((o) => !waiting.contains(o)).toList();
    final ready = orders.where((o) => o.status == 'prepared').toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final alerts = _stockAlerts();
    final firstName = name.trim().split(RegExp(r'\s+')).first;
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';

    return ColoredBox(
      color: canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 36),
        child: LayoutBuilder(
          builder: (context, limits) {
            final wide = limits.maxWidth >= 1020;
            final sidebarWidth = wide ? 392.0 : limits.maxWidth;
            final mainWidth = wide
                ? limits.maxWidth - sidebarWidth - 24
                : limits.maxWidth;
            final salesCard = _salesCard(
              todayOrders,
              sales,
              cash,
              gcash,
              mainWidth,
            );
            final queueAndActivity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle('Order queue', 'All orders', onOrders),
                const SizedBox(height: 12),
                _queue(waiting, preparing, ready, mainWidth),
                const SizedBox(height: 24),
                _activity(todayOrders),
              ],
            );
            final main = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                salesCard,
                const SizedBox(height: 24),
                queueAndActivity,
              ],
            );
            final aside = _attention(alerts);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$greeting, $firstName',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${_date(now)} · Here’s what’s moving on the floor.',
                  style: const TextStyle(fontSize: 15, color: muted),
                ),
                const SizedBox(height: 24),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: mainWidth, child: main),
                      const SizedBox(width: 24),
                      SizedBox(width: sidebarWidth, child: aside),
                    ],
                  )
                else ...[
                  salesCard,
                  const SizedBox(height: 24),
                  aside,
                  const SizedBox(height: 24),
                  queueAndActivity,
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _salesCard(
    List<CustomerOrder> todayOrders,
    double sales,
    double cash,
    double gcash,
    double width,
  ) {
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Sales today', style: TextStyle(color: muted, fontSize: 15)),
        const SizedBox(height: 4),
        FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Text(
            _money(sales),
            style: const TextStyle(
              fontSize: 37,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '${todayOrders.length} orders · avg ${_money(todayOrders.isEmpty ? 0 : sales / todayOrders.length)}',
          style: const TextStyle(color: muted, fontSize: 14),
        ),
        const SizedBox(height: 24),
        const Divider(color: line, height: 1),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(child: _miniMetric('Cash', _money(cash), orange)),
            Expanded(
              child: _miniMetric(
                'GCash',
                _money(gcash),
                const Color(0xFFF5A400),
              ),
            ),
          ],
        ),
      ],
    );
    final chart = _HourlySalesBars(
      orders: todayOrders,
      storeHours: storeChartHours(
        widget.storeHoursSettings?.hoursForWeekday(DateTime.now().weekday),
      ),
    );
    return _panel(
      Padding(
        padding: const EdgeInsets.all(21),
        child: width > 720
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 290, child: summary),
                  const SizedBox(width: 24),
                  Expanded(child: chart),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [summary, const SizedBox(height: 18), chart],
              ),
      ),
    );
  }

  Widget _miniMetric(String label, String value, Color marker) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: marker, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: muted, fontSize: 13)),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(
          color: ink,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ],
  );

  Widget _queue(
    List<CustomerOrder> waiting,
    List<CustomerOrder> preparing,
    List<CustomerOrder> ready,
    double width,
  ) {
    final groups = <(String, List<CustomerOrder>)>[
      ('Waiting for staff', waiting),
      ('Being prepared', preparing),
      ('Ready for release', ready),
    ];
    if (width < 680) {
      return Column(
        children: groups
            .map(
              (group) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _queueColumn(group.$1, group.$2),
              ),
            )
            .toList(),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          Expanded(child: _queueColumn(groups[i].$1, groups[i].$2)),
          if (i < 2) const SizedBox(width: 14),
        ],
      ],
    );
  }

  Widget _queueColumn(String title, List<CustomerOrder> group) => Container(
    constraints: const BoxConstraints(minHeight: 300),
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: const Color(0xFFEFEEEC),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(9, 6, 9, 9),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              Text('${group.length}', style: const TextStyle(color: muted)),
            ],
          ),
        ),
        if (group.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No orders right now', style: TextStyle(color: muted)),
          )
        else
          _QueueOrderList(
            key: ValueKey('order-queue-list-$title'),
            itemCount: group.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _orderCard(group[index], title),
            ),
          ),
      ],
    ),
  );

  Widget _orderCard(CustomerOrder order, String group) {
    final elapsed = _elapsedTime(DateTime.now().difference(order.createdAt));
    final isSharedOrder =
        orderNeedsHelper(order) &&
        order.items.any((item) => item.requiresLoading);
    final assignedStaff = isSharedOrder
        ? 'Helper: ${order.assignedHelperName?.trim().isNotEmpty == true ? order.assignedHelperName!.trim() : 'Unassigned'}\n'
              'Bodegero: ${order.assignedBodegeroName?.trim().isNotEmpty == true ? order.assignedBodegeroName!.trim() : 'Unassigned'}'
        : orderAssignedStaffLabel(order);
    final pickedCount = order.items
        .where(
          (item) => item.requiresLoading ? item.heavyVerified : item.picked,
        )
        .length;
    final itemCount = order.items.length;
    return Builder(
      builder: (context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: () => OrderDetailsDrawer.show(
            context,
            order: order,
            inventory: items,
            orderUpdates: orderUpdates,
            loadLoadingProof: loadLoadingProof,
          ),
          borderRadius: BorderRadius.circular(11),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _shortOrderId(order.id),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                    Text(
                      elapsed,
                      style: TextStyle(
                        color: group == 'Waiting for staff' ? orange : muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  '${order.items.length} items · ${_money(order.totalAmount)}',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
                if (group == 'Being prepared') ...[
                  const SizedBox(height: 8),
                  Semantics(
                    label: '$pickedCount of $itemCount items picked',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          end: itemCount == 0 ? 0 : pickedCount / itemCount,
                        ),
                        duration: const Duration(milliseconds: 260),
                        builder: (context, progress, _) =>
                            LinearProgressIndicator(
                              key: ValueKey('order-progress-${order.id}'),
                              value: progress,
                              minHeight: 4,
                              backgroundColor: const Color(0xFFF0EEEC),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFF2556DB),
                              ),
                            ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Text(
                  assignedStaff.endsWith('unassigned') ||
                          assignedStaff == 'Unassigned'
                      ? '$assignedStaff · tap to view'
                      : assignedStaff,
                  maxLines: isSharedOrder ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color:
                        assignedStaff.endsWith('unassigned') ||
                            assignedStaff == 'Unassigned'
                        ? orange
                        : ink,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<({InventoryItem item, StockStatus status})> _stockAlerts() {
    StockStatus legacy(InventoryItem item) => item.quantity <= 0
        ? StockStatus.out
        : item.quantity <= 10
        ? StockStatus.critical
        : StockStatus.ok;
    final statusFor = widget.stockStatusFor ?? legacy;
    return [
      for (final item in items) (item: item, status: statusFor(item)),
    ].where((alert) => alert.status != StockStatus.ok).toList()..sort((a, b) {
      final rank = _alertRank(a.status).compareTo(_alertRank(b.status));
      return rank != 0 ? rank : a.item.quantity.compareTo(b.item.quantity);
    });
  }

  static int _alertRank(StockStatus status) => switch (status) {
    StockStatus.out => 0,
    StockStatus.critical => 1,
    StockStatus.low => 2,
    StockStatus.ok => 3,
  };

  static String _alertLabel(StockStatus status) => switch (status) {
    StockStatus.out => 'Out of stock',
    StockStatus.critical => 'Critical',
    StockStatus.low => 'Low',
    StockStatus.ok => 'In stock',
  };

  static Color _alertColor(StockStatus status) => switch (status) {
    StockStatus.low => const Color(0xFFB7791F),
    StockStatus.ok => const Color(0xFF168046),
    _ => const Color(0xFFDC2626),
  };

  Widget _caption(String text) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: const TextStyle(color: muted, fontSize: 11.5, height: 1.35),
      ),
    ),
  );

  Widget _attention(List<({InventoryItem item, StockStatus status})> alerts) {
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Needs your attention',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: line),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              children: [
                _sectionTitle(
                  'Approvals · $approvalCount',
                  'Review',
                  onApprovals,
                  compact: true,
                ),
                const SizedBox(height: 9),
                if (approvals.isEmpty)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'No pending approvals',
                      style: TextStyle(color: muted),
                    ),
                  )
                else
                  _QueueOrderList(
                    key: const ValueKey('pending-approvals-list'),
                    maxHeight: 200,
                    itemCount: approvals.length,
                    itemBuilder: (context, index) {
                      final a = approvals[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: InkWell(
                          onTap: onApprovals,
                          child: Row(
                            children: [
                              _badge(
                                a.type.label,
                                a.type == InventoryApprovalType.restock
                                    ? const Color(0xFF15803D)
                                    : orange,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  a.type == InventoryApprovalType.discount
                                      ? '${a.discountDisplay} · ${a.requestedByName}'
                                      : a.productName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                _ago(a.requestedAt),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: line),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Column(
              children: [
                _sectionTitle(
                  'Stock alerts · ${alerts.length}',
                  'Inventory',
                  onInventory,
                  compact: true,
                ),
                if (widget.stockStatusFor != null)
                  _caption('Warning only: below your Low/Critical settings.'),
                const SizedBox(height: 9),
                if (alerts.isEmpty)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Stock levels look good',
                      style: TextStyle(color: muted),
                    ),
                  )
                else
                  ...alerts
                      .take(3)
                      .map(
                        (alert) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Row(
                            children: [
                              Container(
                                width: 35,
                                height: 35,
                                decoration: BoxDecoration(
                                  color: canvas,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(color: line),
                                ),
                                child: const Icon(
                                  LucideIcons.package,
                                  size: 16,
                                  color: muted,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      alert.item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: ink,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      '${alert.item.quantity.toStringAsFixed(0)} ${alert.item.unit} on hand',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 5),
                              _badge(
                                _alertLabel(alert.status),
                                _alertColor(alert.status),
                              ),
                            ],
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _staff() => AnimatedBuilder(
    animation: presence ?? _silent,
    builder: (context, _) {
      final people = (presence?.activeStaff ?? const <Map<String, dynamic>>[])
          .where(
            (person) =>
                person['user_role']?.toString().trim().toLowerCase() != 'admin',
          )
          .toList(growable: false);
      return _panel(
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: _sectionTitle(
                ' on the floor',
                'Manage`dc1',
                onStaff,
                compact: true,
              ),
            ),
            const Divider(height: 1, color: line),
            if (people.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  presence?.isLoading == true
                      ? 'Loading staff…'
                      : 'No staff online',
                  style: const TextStyle(color: muted),
                ),
              )
            else
              ...people.take(6).map((person) {
                final personName = person['user_name']?.toString() ?? 'Staff';
                final role = person['user_role']?.toString() ?? 'Staff';
                final module = person['current_module']?.toString() ?? '';
                final roleKey = role.toLowerCase();

                final statusLabel = roleKey == 'helper'
                    ? (module == staffPreparingModule
                          ? 'Preparing'
                          : 'Available')
                    : roleKey == 'bodegero'
                    ? (module == staffLoadingModule ? 'Loading' : 'Available')
                    : (module.toLowerCase().contains('queue') ||
                          module.toLowerCase().contains('pos'))
                    ? 'Busy'
                    : 'Available';

                final statusColor =
                    statusLabel == 'Preparing' || statusLabel == 'Loading'
                    ? const Color(0xFFC83D08)
                    : statusLabel == 'Busy'
                    ? const Color(0xFF2556DB)
                    : const Color(0xFF15803D);
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: const Color(0xFFFFF1E8),
                            child: Text(
                              _initials(personName),
                              style: const TextStyle(
                                color: orange,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  personName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  role,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.circle, size: 9, color: statusColor),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel,
                            style: const TextStyle(color: ink, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: line),
                  ],
                );
              }),
          ],
        ),
      );
    },
  );

  Widget _activity(List<CustomerOrder> todayOrders) => _panel(
    Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: _sectionTitle(
            'Recent POS activity',
            'Payments',
            onPayments,
            compact: true,
          ),
        ),
        const Divider(height: 1, color: line),
        if (todayOrders.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No sales today', style: TextStyle(color: muted)),
          )
        else
          ...todayOrders
              .take(5)
              .map(
                (order) => InkWell(
                  onTap: onPayments,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) => Row(
                        children: [
                          SizedBox(
                            width: constraints.maxWidth < 520 ? 72 : 85,
                            child: Text(
                              _time(order.createdAt),
                              style: const TextStyle(
                                color: muted,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: constraints.maxWidth < 520 ? 88 : 115,
                            child: Text(
                              _shortOrderId(order.id),
                              style: const TextStyle(
                                color: ink,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (constraints.maxWidth >= 520)
                            Expanded(
                              child: Text(
                                order.createdByName ?? 'Cashier',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: muted),
                              ),
                            ),
                          if (constraints.maxWidth >= 420)
                            _badge(
                              (order.paymentMode ?? 'Cash').toLowerCase() ==
                                      'gcash'
                                  ? 'GCash'
                                  : 'Cash',
                              (order.paymentMode ?? '').toLowerCase() == 'gcash'
                                  ? const Color(0xFF2556DB)
                                  : const Color(0xFF55504B),
                            ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _money(order.totalAmount),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ],
    ),
  );

  Widget _panel(Widget child) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: line),
    ),
    child: ClipRRect(borderRadius: BorderRadius.circular(16), child: child),
  );

  Widget _sectionTitle(
    String title,
    String action,
    VoidCallback onTap, {
    bool compact = false,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: ink,
            fontSize: compact ? 14 : 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: orange,
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 28),
        ),
        child: Text(
          action,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      ),
    ],
  );

  Widget _badge(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.22)),
    ),
    child: Text(label, style: TextStyle(color: color, fontSize: 11, height: 1)),
  );

  static String _shortOrderId(String value) =>
      (value.length > 12 ? value.substring(0, 8) : value).toUpperCase();
  static String _elapsedTime(Duration duration) {
    final totalMinutes = duration.inMinutes.clamp(0, 1 << 31);
    final days = totalMinutes ~/ 1440;
    final hours = (totalMinutes % 1440) ~/ 60;
    final minutes = totalMinutes % 60;
    if (days > 0) return '${days}d ${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  static String _initials(String value) => value
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .take(2)
      .map((s) => s[0].toUpperCase())
      .join();
  static String _money(double amount) {
    final parts = amount.toStringAsFixed(2).split('.');
    final digits = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    return '₱$digits.${parts[1]}';
  }

  static String _time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '$hour:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'AM' : 'PM'}';
  }

  static String _ago(DateTime date) {
    final minutes = DateTime.now().difference(date).inMinutes;
    if (minutes < 1) return 'just now';
    if (minutes < 60) return '$minutes min ago';
    if (minutes < 1440) return '${minutes ~/ 60} hr ago';
    return '${minutes ~/ 1440} d ago';
  }

  static String _date(DateTime date) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${days[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
  }

  static final _silent = ValueNotifier<int>(0);
}

class _HourlySalesBars extends StatefulWidget {
  const _HourlySalesBars({required this.orders, this.storeHours});

  final List<CustomerOrder> orders;

  /// Today's opening..closing hour slots; null shows the whole day.
  final ({int first, int last})? storeHours;

  static const _gcashColor = Color(0xFFF5A400);

  /// Height of the bar area; 0 sits at its bottom.
  static const double _plotHeight = 112;

  /// Tallest bar: the space above it keeps room for the bar's value label.
  static const double _maxBarHeight = 82;

  @override
  State<_HourlySalesBars> createState() => _HourlySalesBarsState();
}

class _HourlySalesBarsState extends State<_HourlySalesBars> {
  final _scroll = ScrollController();
  bool _scrolledToNow = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentHour = DateTime.now().hour;
    final cash = List<double>.filled(24, 0);
    final gcash = List<double>.filled(24, 0);
    for (final order in widget.orders) {
      final hour = order.createdAt.hour;
      final buckets = (order.paymentMode ?? '').toLowerCase() == 'gcash'
          ? gcash
          : cash;
      buckets[hour] += order.totalAmount;
    }
    final hours = hourlyChartHours(
      storeHours: widget.storeHours,
      hoursWithSales: [
        for (var hour = 0; hour < 24; hour++)
          if (cash[hour] + gcash[hour] > 0) hour,
      ],
    );
    var maximum = 0.0;
    for (final hour in hours) {
      final total = cash[hour] + gcash[hour];
      if (total > maximum) maximum = total;
    }

    final scale = ChartAxisScale.forMax(maximum);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartYAxis(
          key: const ValueKey('hourly-sales-y-axis'),
          scale: scale,
          plotHeight: _HourlySalesBars._plotHeight,
          topInset:
              _HourlySalesBars._plotHeight - _HourlySalesBars._maxBarHeight,
          width: 44,
          label: chartAxisMoney,
        ),
        Expanded(child: _bars(hours, cash, gcash, currentHour, scale)),
      ],
    );
  }

  /// Once, when the hours don't all fit, scroll so the current hour shows.
  void _scrollToNow(List<int> hours, int currentHour, double slotWidth) {
    if (_scrolledToNow) return;
    _scrolledToNow = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final index = currentHour < hours.first
          ? 0
          : currentHour > hours.last
          ? hours.length - 1
          : hours.indexOf(currentHour);
      // Keep one upcoming hour visible to the right of "now".
      final target = (index + 2) * slotWidth - position.viewportDimension;
      _scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
    });
  }

  Widget _bars(
    List<int> hours,
    List<double> cash,
    List<double> gcash,
    int currentHour,
    ChartAxisScale scale,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = (constraints.maxWidth / hours.length).clamp(
          46.0,
          74.0,
        );
        final barsWidth = slotWidth * hours.length;
        final overflows = barsWidth > constraints.maxWidth;
        if (overflows) _scrollToNow(hours, currentHour, slotWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SingleChildScrollView(
              key: const ValueKey('hourly-sales-bars'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: overflows ? barsWidth : constraints.maxWidth,
                child: CustomPaint(
                  painter: ChartGridPainter(
                    scale: scale,
                    plotHeight: _HourlySalesBars._plotHeight,
                    topInset:
                        _HourlySalesBars._plotHeight -
                        _HourlySalesBars._maxBarHeight,
                  ),
                  child: Row(
                    // Top-aligned so the bars' base lines up with the axis.
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final hour in hours)
                        SizedBox(
                          width: slotWidth,
                          // Bars scale to the axis top so they meet its labels.
                          child: _hourBar(
                            hour,
                            cash[hour],
                            gcash[hour],
                            scale.max,
                            upcoming: hour > currentHour,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (overflows) ...[
              const SizedBox(height: 4),
              const Text(
                'Scroll to see more hours',
                style: TextStyle(color: OperationsOverview.muted, fontSize: 11),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _hourBar(
    int hour,
    double cash,
    double gcash,
    double maximum, {
    bool upcoming = false,
  }) {
    final total = cash + gcash;
    final height = maximum == 0
        ? 0.0
        : _HourlySalesBars._maxBarHeight * total / maximum;
    final cashHeight = total == 0 ? 0.0 : height * cash / total;
    final gcashHeight = height - cashHeight;
    return Tooltip(
      message:
          '${_hourLabel(hour)}–${_hourLabel(hour + 1)}\n'
          'Total: ${_OperationsOverviewState._money(total)}\n'
          'Cash: ${_OperationsOverviewState._money(cash)} · '
          'GCash: ${_OperationsOverviewState._money(gcash)}',
      child: Semantics(
        label:
            '${_hourLabel(hour)} sales ${_OperationsOverviewState._money(total)}',
        child: Column(
          key: ValueKey('hourly-sales-bar-$hour'),
          children: [
            SizedBox(
              height: _HourlySalesBars._plotHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (total > 0) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _compactMoney(total),
                          key: ValueKey('hourly-sales-value-$hour'),
                          style: const TextStyle(
                            color: OperationsOverview.ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                  ],
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(5),
                    ),
                    child: SizedBox(
                      width: 36,
                      child: Column(
                        children: [
                          if (gcashHeight > 0)
                            Container(
                              key: ValueKey('hourly-sales-gcash-$hour'),
                              height: gcashHeight,
                              color: _HourlySalesBars._gcashColor,
                            ),
                          if (cashHeight > 0)
                            Container(
                              key: ValueKey('hourly-sales-cash-$hour'),
                              height: cashHeight,
                              color: OperationsOverview.orange,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: OperationsOverview.line),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _hourLabel(hour),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  // Hours still to come today are faded.
                  color: OperationsOverview.muted.withValues(
                    alpha: upcoming ? 0.45 : 1,
                  ),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _hourLabel(int hour) {
    final clockHour = hour % 24;
    final displayHour = clockHour % 12 == 0 ? 12 : clockHour % 12;
    return '$displayHour ${clockHour < 12 ? 'AM' : 'PM'}';
  }

  static String _compactMoney(double amount) {
    if (amount >= 1000) {
      final thousands = amount / 1000;
      return '₱${thousands.toStringAsFixed(thousands == thousands.roundToDouble() ? 0 : 1)}k';
    }
    return '₱${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)}';
  }
}

/// Scrollable list used by the Overview's Order queue columns and pending
/// Approvals. Short lists size to their content; longer ones stop at
/// [maxHeight] and scroll with a visible scrollbar so every entry stays
/// reachable.
class _QueueOrderList extends StatefulWidget {
  const _QueueOrderList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.maxHeight = 420,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double maxHeight;

  @override
  State<_QueueOrderList> createState() => _QueueOrderListState();
}

class _QueueOrderListState extends State<_QueueOrderList> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: widget.maxHeight),
    child: Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: ListView.builder(
        controller: _controller,
        shrinkWrap: true,
        primary: false,
        padding: const EdgeInsets.only(right: 10),
        itemCount: widget.itemCount,
        itemBuilder: widget.itemBuilder,
      ),
    ),
  );
}
