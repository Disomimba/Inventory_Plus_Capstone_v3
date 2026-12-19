import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/services/report_export_controller.dart';
import 'package:inventory_plus/ui/widgets/analytics_export_menu.dart';

void main() {
  testWidgets(
    'menu offers one combined report and explains an ongoing export',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const name = 'Sales & inventory report';
      final export = ReportExportController(save: (_, _) async => 'Downloads');
      final building = Completer<Uint8List>();
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: AnalyticsExportMenu(
                periodLabel: 'This month',
                export: export,
                onReport: () {
                  taps++;
                  export.start(
                    reportName: name,
                    fileName: 'report.pdf',
                    build: (_) => building.future,
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(AnalyticsExportMenu));
      await tester.pump();
      expect(find.text(name), findsOneWidget);
      expect(find.text('Sales report'), findsNothing);
      expect(find.text('Inventory report'), findsNothing);
      expect(
        find.text('Sales and stock in one PDF · This month'),
        findsOneWidget,
      );
      final buttonBottom = tester
          .getBottomLeft(find.byType(AnalyticsExportMenu))
          .dy;
      final menuTop = tester.getTopLeft(find.text('Export report')).dy;
      expect(menuTop, greaterThan(buttonBottom));

      await tester.tap(find.text(name));
      await tester.pump();
      expect(taps, 1);
      expect(find.text('Export report'), findsNothing);

      await tester.tap(find.byType(AnalyticsExportMenu));
      await tester.pump();
      expect(find.text('Exporting…'), findsOneWidget);
      expect(find.textContaining('is exporting.'), findsOneWidget);
      await tester.tap(find.text(name));
      await tester.pump();
      expect(taps, 1);

      building.complete(Uint8List.fromList([1]));
      await tester.pump();
      expect(find.text('Ready'), findsOneWidget);
      expect(find.textContaining('is ready.'), findsOneWidget);
      await export.download();
      await tester.pump();
      await tester.tap(find.text(name));
      await tester.pump();
      expect(taps, 2);
      expect(find.text('Export report'), findsNothing);
    },
  );
}
