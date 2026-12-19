import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_fonts.dart';
import 'report_period_text.dart';
import 'sales_report_generator.dart';

/// One item's line in the shared sales & inventory table: its stock movement
/// for the period next to what was sold of it.
class CombinedReportRow {
  const CombinedReportRow({
    required this.sku,
    required this.name,
    required this.unit,
    required this.beginningQty,
    required this.stockIn,
    required this.stockOut,
    required this.endingQty,
    required this.unitPrice,
    required this.qtySold,
    required this.sales,
  });

  final String sku;
  final String name;
  final String unit;
  final double beginningQty;

  /// Everything that added stock (deliveries, restocks, cancelled orders).
  final double stockIn;

  /// Everything that removed stock (checkouts, write-offs, adjustments).
  final double stockOut;
  final double endingQty;
  final double unitPrice;

  /// Quantity on the period's orders.
  final double qtySold;

  /// Line totals of the period's orders, before order discounts.
  final double sales;

  double get stockValue => endingQty * unitPrice;
}

/// The sales & inventory report: one shared table with a row per item showing
/// its beginning stock, stock in and out, ending stock, quantity sold and
/// sales; then the order list behind the sales figures and one sign-off
/// block at the end.
/// Landscape so the shared table fits. Knows nothing about Supabase.
class CombinedReportGenerator {
  CombinedReportGenerator._();

  static const String title = 'Sales & Inventory Report';

  static Future<Uint8List> generate({
    required String period, // 'Daily' | 'Weekly' | 'Monthly' | 'Custom'
    required DateTime periodStart,
    required DateTime periodEnd, // pass an already-clamped end date
    required DateTime generatedAt,
    required String generatedBy,
    required List<SalesReportEntry> sales,
    required List<CombinedReportRow> rows,
    String businessName = 'SPRJ Paint Center',
    String businessAddress = 'San Pedro, Laguna',
  }) async {
    final doc = pw.Document(theme: await ReportFonts.theme());
    final reportRef =
        'SIR-${generatedAt.year}${_two(generatedAt.month)}'
        '${_two(generatedAt.day)}-${_two(generatedAt.hour)}'
        '${_two(generatedAt.minute)}${_two(generatedAt.second)}';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        header: (context) => _header(
          context: context,
          businessName: businessName,
          businessAddress: businessAddress,
          period: period,
          periodStart: periodStart,
          periodEnd: periodEnd,
          reportRef: reportRef,
          generatedAt: generatedAt,
        ),
        footer: (context) => SalesReportGenerator.footer(
          context: context,
          generatedBy: generatedBy,
          generatedAt: generatedAt,
        ),
        build: (context) => [
          _summaryBox(sales: sales, rows: rows),
          pw.SizedBox(height: 16),
          _heading('Sales & Stock by Item'),
          _sharedTable(context, rows),
          pw.SizedBox(height: 4),
          _sharedTotals(rows),
          pw.SizedBox(height: 6),
          pw.Text(
            'Item sales are before order discounts; net revenue above is '
            'after discounts. Stock out includes items sold, written off and '
            'adjusted.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
          if (sales.isNotEmpty) ...[
            pw.NewPage(),
            _heading('Sales Transactions'),
            ...SalesReportGenerator.orderTable(context, sales),
          ],
          pw.SizedBox(height: 32),
          SalesReportGenerator.signatureBlock(),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _header({
    required pw.Context context,
    required String businessName,
    required String businessAddress,
    required String period,
    required DateTime periodStart,
    required DateTime periodEnd,
    required String reportRef,
    required DateTime generatedAt,
  }) {
    if (context.pageNumber == 1) {
      final asOf = ReportPeriodText.asOf(generatedAt, periodEnd);
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    businessName,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    businessAddress,
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              pw.Text(
                'Report Ref: $reportRef',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '$period Report:  ${ReportPeriodText.label(period, periodStart, periodEnd)}',
            style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700),
          ),
          if (asOf != null) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              asOf,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Divider(color: PdfColors.grey400, thickness: 1),
        ],
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '$businessName - $title (continued)',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              reportRef,
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColors.grey300, thickness: 0.5),
      ],
    );
  }

  /// Sales figures on the left, stock figures on the right.
  static pw.Widget _summaryBox({
    required List<SalesReportEntry> sales,
    required List<CombinedReportRow> rows,
  }) {
    final gross = sales.fold(0.0, (s, e) => s + e.subtotal);
    final discounts = sales.fold(0.0, (s, e) => s + e.discount);
    final net = SalesReportGenerator.netRevenue(sales);
    final payments = <String, double>{};
    for (final e in sales) {
      payments[e.paymentMode] = (payments[e.paymentMode] ?? 0) + e.total;
    }
    final outOfStock = rows.where((r) => r.endingQty <= 0).length;
    final money = SalesReportGenerator.currency;
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _label('SALES'),
                _line('Orders', '${sales.length}'),
                _line('Gross Sales (Subtotal)', money(gross)),
                _line(
                  'Discounts Given',
                  money(discounts),
                  color: PdfColors.red700,
                ),
                for (final e in payments.entries)
                  _line('Paid by ${e.key}', money(e.value)),
                pw.SizedBox(height: 6),
                pw.Text(
                  'NET REVENUE: ${money(net)}',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.green800,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 32),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _label('STOCK'),
                _line('Items Tracked', '${rows.length}'),
                _line(
                  'Units In',
                  _qty(rows.fold(0.0, (s, r) => s + r.stockIn)),
                ),
                _line(
                  'Units Out',
                  _qty(rows.fold(0.0, (s, r) => s + r.stockOut)),
                ),
                _line(
                  'Out of Stock',
                  '$outOfStock',
                  color: outOfStock > 0 ? PdfColors.red700 : null,
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'INVENTORY VALUE: ${money(rows.fold(0.0, (s, r) => s + r.stockValue))}',
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.blueGrey800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _headers = [
    'Item Code',
    'Item Name',
    'Beginning',
    'Stock In',
    'Stock Out',
    'Ending',
    'Qty Sold',
    'Unit Price',
    'Sales',
    'Stock Value',
  ];

  static const _flex = [1.4, 3.2, 1.3, 1.0, 1.0, 1.3, 1.0, 1.3, 1.5, 1.5];

  static pw.Widget _sharedTable(
    pw.Context context,
    List<CombinedReportRow> rows,
  ) {
    final money = SalesReportGenerator.currency;
    String count(double v) => v > 0 ? _qty(v) : '-';
    final data = [
      for (final r in rows)
        [
          r.sku,
          r.name,
          '${_qty(r.beginningQty)} ${r.unit}',
          count(r.stockIn),
          count(r.stockOut),
          '${_qty(r.endingQty)} ${r.unit}',
          count(r.qtySold),
          money(r.unitPrice),
          r.sales > 0 ? money(r.sales) : '-',
          money(r.stockValue),
        ],
    ];
    return pw.TableHelper.fromTextArray(
      context: context,
      headers: _headers,
      data: data,
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
      headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold,
        fontSize: 9,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
      headerPadding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      cellPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      cellAlignments: {
        for (var i = 0; i < _headers.length; i++)
          i: i < 2 ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
      },
      columnWidths: {
        for (var i = 0; i < _flex.length; i++) i: pw.FlexColumnWidth(_flex[i]),
      },
    );
  }

  static pw.Widget _sharedTotals(List<CombinedReportRow> rows) {
    final money = SalesReportGenerator.currency;
    pw.Widget part(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(left: 14),
      child: pw.Row(
        children: [
          pw.Text(
            '$label ',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.Text(
          'TOTAL',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
        part('Stock In', _qty(rows.fold(0.0, (s, r) => s + r.stockIn))),
        part('Stock Out', _qty(rows.fold(0.0, (s, r) => s + r.stockOut))),
        part('Qty Sold', _qty(rows.fold(0.0, (s, r) => s + r.qtySold))),
        part('Sales', money(rows.fold(0.0, (s, r) => s + r.sales))),
        part('Stock Value', money(rows.fold(0.0, (s, r) => s + r.stockValue))),
      ],
    );
  }

  static pw.Widget _heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 8),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
  );

  static pw.Widget _label(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.grey700,
      ),
    ),
  );

  static pw.Widget _line(String label, String value, {PdfColor? color}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      );

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _qty(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}
