import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'month_summary.dart';

final _inr = NumberFormat.decimalPattern('en_IN');
String _rs(double v) => 'Rs ${_inr.format(v.round())}';

/// The month's report as a one-page PDF.
Future<Uint8List> buildReportPdf(MonthSummary s, {String? name}) async {
  const teal = PdfColor.fromInt(0xFF0F766E);
  const grey = PdfColor.fromInt(0xFF5B6B68);
  final title = DateFormat('MMMM yyyy').format(s.month);
  final doc = pw.Document(title: 'DueTrack report $title', author: 'DueTrack');

  pw.Widget stat(String label, String value, [String? hint]) => pw.Expanded(
    child: pw.Container(
      margin: const pw.EdgeInsets.only(right: 8),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFEEF3F2),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(color: grey, fontSize: 9)),
          pw.SizedBox(height: 3),
          pw.Text(value, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          if (hint != null) pw.Text(hint, style: const pw.TextStyle(color: grey, fontSize: 8)),
        ],
      ),
    ),
  );

  final diff = s.spent - s.prevSpent;
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'DueTrack',
            style: pw.TextStyle(color: teal, fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('$title report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          if (name != null) pw.Text(name, style: const pw.TextStyle(color: grey, fontSize: 10)),
          pw.SizedBox(height: 18),
          pw.Row(
            children: [
              stat(
                'Spent',
                _rs(s.spent),
                s.prevSpent > 0 ? '${_rs(diff.abs())} ${diff <= 0 ? 'less' : 'more'} than last month' : null,
              ),
              stat(
                'EMIs paid',
                _rs(s.emiPaid),
                s.sheetEmi > 0 && (s.sheetEmi - s.emiPaid).abs() >= 1
                    ? '${s.emiCount} in DueTrack · ${_rs(s.sheetEmi)} in sheet'
                    : '${s.emiCount} ${s.emiCount == 1 ? 'payment' : 'payments'}',
              ),
              stat('Still owed', _rs(s.stillOwed), 'on all loans'),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              stat('Per day', _rs(s.perDay), 'spent on ${s.days} days'),
              if (s.budget != null)
                stat(
                  'Limit',
                  _rs(s.budget!),
                  s.spent <= s.budget! ? '${_rs(s.budget! - s.spent)} under' : '${_rs(s.spent - s.budget!)} over',
                ),
              if (s.goalsTarget > 0) stat('Savings goals', _rs(s.goalsSaved), 'of ${_rs(s.goalsTarget)}'),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Text('By category', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          for (final e in s.categories.take(8))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Row(
                children: [
                  pw.SizedBox(width: 110, child: pw.Text(e.key, style: const pw.TextStyle(fontSize: 10))),
                  pw.Expanded(
                    child: pw.Stack(
                      children: [
                        pw.Container(
                          height: 8,
                          decoration: pw.BoxDecoration(
                            color: const PdfColor.fromInt(0xFFE5ECEA),
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                        ),
                        pw.LayoutBuilder(
                          builder: (_, c) => pw.Container(
                            width: (c?.maxWidth ?? 200) * (s.spent == 0 ? 0 : e.value / s.categories.first.value),
                            height: 8,
                            decoration: pw.BoxDecoration(color: teal, borderRadius: pw.BorderRadius.circular(4)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(
                    width: 90,
                    child: pw.Text(
                      '${_rs(e.value)}  ${(e.value / s.spent * 100).round()}%',
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
          pw.SizedBox(height: 18),
          if (s.biggest.isNotEmpty) ...[
            pw.Text('Biggest expenses', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'What', 'Category', 'Amount'],
              data: [
                for (final e in s.biggest)
                  [DateFormat('d MMM').format(e.date), e.title.isEmpty ? '-' : e.title, e.category, _rs(e.amount)],
              ],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: teal),
              cellStyle: const pw.TextStyle(fontSize: 10),
              cellAlignments: {3: pw.Alignment.centerRight},
              border: null,
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFDDE5E3))),
              ),
            ),
          ],
          pw.Spacer(),
          pw.Text(
            'Made with DueTrack on ${DateFormat('d MMM yyyy').format(DateTime.now())}',
            style: const pw.TextStyle(color: grey, fontSize: 8),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}

/// Saves the PDF and opens the share sheet (WhatsApp, Drive, mail…).
Future<void> shareReportPdf(MonthSummary s, {String? name}) async {
  final bytes = await buildReportPdf(s, name: name);
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/DueTrack-${DateFormat('MMMM-yyyy').format(s.month)}.pdf');
  await file.writeAsBytes(bytes);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      title: 'DueTrack ${DateFormat('MMMM yyyy').format(s.month)} report',
    ),
  );
}
