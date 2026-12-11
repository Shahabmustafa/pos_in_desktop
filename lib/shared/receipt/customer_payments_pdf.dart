import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../config/format.dart';
import '../../features/customer_payment/data/model/customer_payment_model.dart';
import '../../features/receipt_settings/data/model/receipt_settings_model.dart';

/// A4 statement of every payment received from one customer (Receive Payment
/// screen → customer filter → Print): shop header, customer + current due,
/// a bordered payments table and the total received.
Future<Uint8List> buildCustomerPaymentsPdf({
  required String customerName,
  required double currentDue,
  required List<CustomerPaymentModel> payments,
}) async {
  final s = ReceiptSettingsModel.current;
  final total = payments.fold<double>(0, (a, p) => a + p.amount);
  final doc = pw.Document();

  pw.Widget header(pw.Context context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (s.showLogo && s.logo != null) ...[
            pw.Center(
              child: pw.Image(pw.MemoryImage(s.logo!),
                  height: 46, fit: pw.BoxFit.contain),
            ),
            pw.SizedBox(height: 4),
          ],
          if (s.businessName.trim().isNotEmpty)
            pw.Center(
              child: pw.Text(s.businessName,
                  style: pw.TextStyle(
                      fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ),
          if (s.businessAddress.trim().isNotEmpty)
            pw.Center(
                child: pw.Text(s.businessAddress,
                    style: _normal, textAlign: pw.TextAlign.center)),
          if (s.businessPhone.trim().isNotEmpty)
            pw.Center(child: pw.Text(s.businessPhone, style: _normal)),
          pw.SizedBox(height: 8),
          pw.Container(
            width: double.infinity,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(width: 1),
                bottom: pw.BorderSide(width: 1),
              ),
            ),
            child: pw.Text('PAYMENTS RECEIVED',
                style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1)),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(width: 0.75),
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: _normal,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            headers: const ['Customer', 'Printed', 'Payments', 'Current Due'],
            data: [
              [
                customerName,
                Fmt.date(DateTime.now()),
                '${payments.length}',
                Fmt.money(currentDue, decimals: true),
              ]
            ],
          ),
          pw.SizedBox(height: 10),
        ],
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 24),
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      header: header,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
            style: _tiny),
      ),
      build: (context) => [
        // Same 30-rows-per-page cap as invoices so nothing gets cut off on
        // printers with large hardware margins.
        for (var start = 0;
            start < payments.length || start == 0;
            start += _rowsPerPage) ...[
          if (start > 0) pw.NewPage(),
          _table(context, payments, start,
              (start + _rowsPerPage).clamp(0, payments.length)),
        ],
        pw.SizedBox(height: 10),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.SizedBox(
              width: 220,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  _totalRow('Total Received', total, bold: true),
                  _totalRow('Current Due', currentDue),
                ],
              ),
            ),
          ],
        ),
        if (s.showFooter && s.footerText.trim().isNotEmpty) ...[
          pw.SizedBox(height: 20),
          pw.Center(
              child: pw.Text(s.footerText.trim(),
                  style: _normal, textAlign: pw.TextAlign.center)),
        ],
      ],
    ),
  );
  return doc.save();
}

pw.Widget _table(pw.Context context, List<CustomerPaymentModel> payments,
    int start, int end) {
  return pw.TableHelper.fromTextArray(
    context: context,
    border: pw.TableBorder.all(width: 0.75),
    headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
    cellStyle: _normal,
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    headers: const ['No.', 'Payment #', 'Date', 'Mode', 'Narration', 'Amount'],
    cellAlignments: const {0: pw.Alignment.center, 5: pw.Alignment.centerRight},
    data: [
      for (var i = start; i < end; i++)
        [
          '${i + 1}',
          payments[i].paymentNo,
          Fmt.date(payments[i].date),
          payments[i].bankHeadId == null ? 'Cash' : 'Bank',
          payments[i].narration,
          Fmt.money(payments[i].amount, decimals: true),
        ],
    ],
    columnWidths: const {
      0: pw.FixedColumnWidth(30),
      1: pw.FlexColumnWidth(1.3),
      2: pw.FlexColumnWidth(1.3),
      3: pw.FlexColumnWidth(0.9),
      4: pw.FlexColumnWidth(3),
      5: pw.FlexColumnWidth(1.6),
    },
  );
}

pw.Widget _totalRow(String label, double value, {bool bold = false}) {
  final style = bold
      ? pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)
      : _normal;
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: style),
        pw.Text(Fmt.money(value, decimals: true), style: style),
      ],
    ),
  );
}

const int _rowsPerPage = 30;

const pw.TextStyle _normal = pw.TextStyle(fontSize: 9.5);
final pw.TextStyle _tiny = pw.TextStyle(fontSize: 8, color: PdfColors.grey600);
