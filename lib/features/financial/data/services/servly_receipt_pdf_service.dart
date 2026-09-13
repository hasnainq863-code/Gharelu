import 'dart:typed_data';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/entities/servly_financial_record.dart';
import '../../domain/financial_period.dart';

class ServlyReceiptPdfService {
  const ServlyReceiptPdfService();

  Future<Uint8List> generateReceipt({
    required ServlyFinancialRecord record,
    required bool isWorkerCopy,
  }) async {
    final document = pw.Document(
      title: 'Servly Service Receipt ${record.receiptId}',
      author: 'Servly',
      creator: 'Servly',
      subject: 'Verified completed service booking record',
    );

    final completedWallClock = PakistanBusinessTime.wallClockFromUtc(
      record.completedAt,
    );

    final completedLabel = _formatPakistanDateTime(completedWallClock);

    const primary = PdfColors.teal700;
    const deep = PdfColors.blueGrey900;
    const muted = PdfColors.blueGrey600;
    const border = PdfColors.grey300;
    const soft = PdfColors.grey100;

    final customerDisplay = _safeMaskedName(
      record.customerName,
      fallback: 'Customer',
    );
    final workerDisplay = _safeMaskedName(
      record.workerName,
      fallback: 'Professional',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 36),
        build: (context) => <pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(18, 17, 18, 17),
            decoration: pw.BoxDecoration(
              color: soft,
              borderRadius: pw.BorderRadius.circular(12),
              border: pw.Border.all(color: border),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: <pw.Widget>[
                      pw.Text(
                        'SERVLY',
                        style: pw.TextStyle(
                          color: primary,
                          fontSize: 24,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'SERVICE RECEIPT',
                        style: pw.TextStyle(
                          color: deep,
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        isWorkerCopy ? 'Worker Copy' : 'Customer Copy',
                        style: const pw.TextStyle(color: muted, fontSize: 9),
                      ),
                    ],
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(20),
                    border: pw.Border.all(color: primary),
                  ),
                  child: pw.Text(
                    'SERVLY VERIFIED',
                    style: pw.TextStyle(
                      color: primary,
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          _section(
            title: 'Receipt identity',
            rows: <_ReceiptRow>[
              _ReceiptRow('Receipt ID', record.receiptId),
              _ReceiptRow('Booking ID', _pdfSafe(record.bookingId)),
              _ReceiptRow(
                'Booking type',
                _bookingTypeLabel(record.bookingType),
              ),
              _ReceiptRow('Completed', '$completedLabel PKT'),
            ],
          ),
          pw.SizedBox(height: 13),
          _section(
            title: 'Service',
            rows: <_ReceiptRow>[
              _ReceiptRow('Service', _pdfSafe(record.serviceName)),
              _ReceiptRow('Customer', customerDisplay),
              _ReceiptRow('Professional', workerDisplay),
              for (final line in record.receiptBreakdown)
                _ReceiptRow(_pdfSafe(line.label), _pdfSafe(line.value)),
            ],
          ),
          pw.SizedBox(height: 13),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: pw.BoxDecoration(
              color: PdfColors.teal50,
              borderRadius: pw.BorderRadius.circular(10),
              border: pw.Border.all(color: PdfColors.teal200),
            ),
            child: pw.Row(
              children: <pw.Widget>[
                pw.Expanded(
                  child: pw.Text(
                    'Final Service Amount',
                    style: pw.TextStyle(
                      color: deep,
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Text(
                  ServlyFinancialRecord.formatPkr(record.amountPkr),
                  style: pw.TextStyle(
                    color: primary,
                    fontSize: 19,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 13),
          _section(
            title: 'Payment record',
            rows: const <_ReceiptRow>[
              _ReceiptRow(
                'Payment method',
                ServlyFinancialRecord.paymentMethod,
              ),
              _ReceiptRow(
                'Cash settlement verification',
                'Not independently verified by Servly',
              ),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: pw.BoxDecoration(
              borderRadius: pw.BorderRadius.circular(9),
              border: pw.Border.all(color: border),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text(
                  'Verification statement',
                  style: pw.TextStyle(
                    color: deep,
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 5),
                pw.Text(
                  ServlyFinancialRecord.verificationStatement,
                  style: const pw.TextStyle(color: muted, fontSize: 9),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  'This document does not contain CNIC, phone number, '
                  'address coordinates, or exact GPS coordinates.',
                  style: const pw.TextStyle(color: muted, fontSize: 8.5),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Generated by Servly from the immutable completed-booking record.',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(color: muted, fontSize: 8),
          ),
        ],
      ),
    );

    return document.save();
  }

  Future<bool> saveReceipt({
    required ServlyFinancialRecord record,
    required bool isWorkerCopy,
  }) async {
    final bytes = await generateReceipt(
      record: record,
      isWorkerCopy: isWorkerCopy,
    );

    final savedPath = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(
        data: bytes,
        fileName: receiptFileName(record, isWorkerCopy: isWorkerCopy),
        mimeTypesFilter: const <String>['application/pdf'],
      ),
    );

    return savedPath != null && savedPath.trim().isNotEmpty;
  }

  String receiptFileName(
    ServlyFinancialRecord record, {
    required bool isWorkerCopy,
  }) {
    final safeReceiptId = record.receiptId.replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '_',
    );
    final copy = isWorkerCopy ? 'worker' : 'customer';
    return 'Servly_Receipt_${safeReceiptId}_$copy.pdf';
  }

  static pw.Widget _section({
    required String title,
    required List<_ReceiptRow> rows,
  }) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: PdfColors.grey300),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(14, 9, 14, 9),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(9),
            ),
            child: pw.Text(
              title,
              style: pw.TextStyle(
                color: PdfColors.teal700,
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          for (var index = 0; index < rows.length; index++) ...<pw.Widget>[
            pw.Container(
              padding: const pw.EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.SizedBox(
                    width: 150,
                    child: pw.Text(
                      rows[index].label,
                      style: const pw.TextStyle(
                        color: PdfColors.blueGrey600,
                        fontSize: 9,
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(
                    child: pw.Text(
                      rows[index].value,
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        color: PdfColors.blueGrey900,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (index != rows.length - 1)
              pw.Container(height: 0.6, color: PdfColors.grey300),
          ],
        ],
      ),
    );
  }

  static String _formatPakistanDateTime(DateTime value) {
    const months = <String>[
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

    final hour24 = value.hour;
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final day = value.day.toString().padLeft(2, '0');
    final hour = hour12.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    final period = hour24 < 12 ? 'AM' : 'PM';

    return '$day ${months[value.month - 1]} ${value.year}, '
        '$hour:$minute $period';
  }

  static String _bookingTypeLabel(String value) {
    return switch (value) {
      'instant' => 'Instant',
      'scheduled' => 'Scheduled',
      _ => _pdfSafe(value),
    };
  }

  static String _safeMaskedName(String value, {required String fallback}) {
    final normalized = value.trim();
    if (normalized.isEmpty || !_isCorePdfSafe(normalized)) {
      return fallback;
    }

    final parts = normalized
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);

    if (parts.isEmpty) {
      return fallback;
    }

    if (parts.length == 1) {
      return parts.first.length <= 36
          ? parts.first
          : '${parts.first.substring(0, 33)}...';
    }

    final first = parts.first;
    final lastInitial = parts.last.substring(0, 1).toUpperCase();
    final masked = '$first $lastInitial.';

    return masked.length <= 36 ? masked : '${masked.substring(0, 33)}...';
  }

  static String _pdfSafe(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return '-';
    }

    if (_isCorePdfSafe(normalized)) {
      return normalized;
    }

    // Receipt generation remains offline and deterministic. Until Servly
    // bundles a multilingual PDF font, unsupported free-text is not rendered
    // as broken glyphs.
    return 'Servly record';
  }

  static bool _isCorePdfSafe(String value) {
    return value.runes.every(
      (rune) =>
          rune == 10 || rune == 13 || rune == 9 || (rune >= 32 && rune <= 126),
    );
  }
}

class _ReceiptRow {
  const _ReceiptRow(this.label, this.value);

  final String label;
  final String value;
}
