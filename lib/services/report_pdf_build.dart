import 'package:flutter/foundation.dart';

import '../ui/reports/combined_report_generator.dart';
import '../ui/reports/inventory_report_generator.dart';
import '../ui/reports/report_fonts.dart';
import '../ui/reports/sales_report_generator.dart';

/// Plain report data is the only value sent to the background isolate.
class SalesReportPdfRequest {
  const SalesReportPdfRequest({
    required this.period,
    required this.periodStart,
    required this.periodEnd,
    required this.generatedAt,
    required this.generatedBy,
    required this.sales,
    this.businessName = 'SPRJ Paint Center',
  });

  final String period;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime generatedAt;
  final String generatedBy;
  final List<SalesReportEntry> sales;
  final String businessName;
}

class InventoryReportPdfRequest {
  const InventoryReportPdfRequest({
    required this.period,
    required this.periodStart,
    required this.periodEnd,
    required this.generatedAt,
    required this.generatedBy,
    required this.items,
    this.businessName = 'SPRJ Paint Center',
  });

  final String period;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime generatedAt;
  final String generatedBy;
  final List<InventoryReportEntry> items;
  final String businessName;
}

/// Data for the combined sales & inventory report.
class CombinedReportPdfRequest {
  const CombinedReportPdfRequest({
    required this.period,
    required this.periodStart,
    required this.periodEnd,
    required this.generatedAt,
    required this.generatedBy,
    required this.sales,
    required this.rows,
    this.businessName = 'SPRJ Paint Center',
  });

  final String period;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime generatedAt;
  final String generatedBy;
  final List<SalesReportEntry> sales;
  final List<CombinedReportRow> rows;
  final String businessName;
}

Future<Uint8List> buildCombinedReportPdf(
  CombinedReportPdfRequest request,
) async => compute(_buildCombinedPdf, (request, await ReportFonts.bytes()));

Future<Uint8List> _buildCombinedPdf(
  (CombinedReportPdfRequest, ReportFontBytes) job,
) {
  final (request, fonts) = job;
  // Background isolates can't read app assets; use the bytes read above.
  ReportFonts.useBytes(fonts);
  return CombinedReportGenerator.generate(
    period: request.period,
    periodStart: request.periodStart,
    periodEnd: request.periodEnd,
    generatedAt: request.generatedAt,
    generatedBy: request.generatedBy,
    sales: request.sales,
    rows: request.rows,
    businessName: request.businessName,
  );
}

Future<Uint8List> buildSalesReportPdf(SalesReportPdfRequest request) async =>
    compute(_buildSalesPdf, (request, await ReportFonts.bytes()));

Future<Uint8List> buildInventoryReportPdf(
  InventoryReportPdfRequest request,
) async => compute(_buildInventoryPdf, (request, await ReportFonts.bytes()));

Future<Uint8List> _buildSalesPdf((SalesReportPdfRequest, ReportFontBytes) job) {
  final (request, fonts) = job;
  // Background isolates can't read app assets; use the bytes read above.
  ReportFonts.useBytes(fonts);
  return SalesReportGenerator.generate(
    period: request.period,
    periodStart: request.periodStart,
    periodEnd: request.periodEnd,
    generatedAt: request.generatedAt,
    generatedBy: request.generatedBy,
    sales: request.sales,
    businessName: request.businessName,
  );
}

Future<Uint8List> _buildInventoryPdf(
  (InventoryReportPdfRequest, ReportFontBytes) job,
) {
  final (request, fonts) = job;
  // Background isolates can't read app assets; use the bytes read above.
  ReportFonts.useBytes(fonts);
  return InventoryReportGenerator.generate(
    period: request.period,
    periodStart: request.periodStart,
    periodEnd: request.periodEnd,
    generatedAt: request.generatedAt,
    generatedBy: request.generatedBy,
    items: request.items,
    businessName: request.businessName,
  );
}
