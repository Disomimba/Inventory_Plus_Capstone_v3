import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// The report font files, read on the main isolate so a background isolate
/// (which cannot read app assets) can build the PDF with them.
class ReportFontBytes {
  const ReportFontBytes({required this.regular, required this.bold});

  final ByteData regular;
  final ByteData bold;
}

/// Unicode font theme for report PDFs.
///
/// The pdf package's built-in Helvetica can't draw characters such as the
/// em dash in product names ("Lacquer Thinner — 4 Liters"), which printed
/// as a box. Libre Franklin is already bundled for the QR label PDFs.
class ReportFonts {
  ReportFonts._();

  static Future<pw.ThemeData>? _theme;
  static Future<ReportFontBytes>? _bytes;

  static Future<pw.ThemeData> theme() => _theme ??= _load();

  /// Reads the font files from the app bundle. Call on the main isolate.
  static Future<ReportFontBytes> bytes() => _bytes ??= _readBytes();

  /// Makes [theme] use already-read [fonts]; used inside the background
  /// isolate that builds the PDF.
  static void useBytes(ReportFontBytes fonts) {
    _theme = Future.value(_themeFrom(fonts));
  }

  static Future<ReportFontBytes> _readBytes() async {
    try {
      return ReportFontBytes(
        regular: await rootBundle.load(
          'assets/fonts/LibreFranklin-Regular.ttf',
        ),
        bold: await rootBundle.load('assets/fonts/LibreFranklin-Bold.ttf'),
      );
    } catch (_) {
      _bytes = null; // allow a retry on the next report
      rethrow;
    }
  }

  static Future<pw.ThemeData> _load() async {
    try {
      return _themeFrom(await bytes());
    } catch (_) {
      _theme = null; // allow a retry on the next report
      rethrow;
    }
  }

  static pw.ThemeData _themeFrom(ReportFontBytes fonts) =>
      pw.ThemeData.withFont(
        base: pw.Font.ttf(fonts.regular),
        bold: pw.Font.ttf(fonts.bold),
      );
}
