import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/loading/servly_loading.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../data/financial_record_mapper.dart';
import '../../data/services/servly_receipt_pdf_service.dart';
import '../../domain/entities/servly_financial_record.dart';

class ServlyReceiptActionCard extends StatefulWidget {
  const ServlyReceiptActionCard({
    required this.booking,
    required this.isWorker,
    super.key,
  });

  final Map<String, dynamic> booking;
  final bool isWorker;

  @override
  State<ServlyReceiptActionCard> createState() =>
      _ServlyReceiptActionCardState();
}

class _ServlyReceiptActionCardState extends State<ServlyReceiptActionCard> {
  static const ServlyReceiptPdfService _receiptService =
      ServlyReceiptPdfService();

  bool _isSaving = false;

  ServlyFinancialRecord? get _record {
    final rawId = widget.booking['id'];
    final fallbackId = rawId is String ? rawId : null;

    return FinancialRecordMapper.tryFromBooking(
      widget.booking,
      fallbackBookingId: fallbackId,
    );
  }

  Future<void> _download() async {
    final record = _record;

    if (record == null || _isSaving) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final saved = await _receiptService.saveReceipt(
        record: record,
        isWorkerCopy: widget.isWorker,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              saved
                  ? 'Servly Verified receipt saved.'
                  : 'Receipt download cancelled.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Unable to generate the receipt. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = _record;

    if (record == null) {
      return const SizedBox.shrink();
    }

    final isWorker = widget.isWorker;
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;
    final primaryText = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;
    final secondaryText = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.liquid
          : ServlyGlassLevel.customerLiquid,
      radius: isWorker ? 22 : 24,
      blur: isWorker ? 21 : 24,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.09),
                  border: Border.all(color: primary.withValues(alpha: 0.20)),
                ),
                child: Icon(Icons.verified_rounded, size: 21, color: primary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Servly Verified Receipt',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: primaryText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      record.receiptId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: secondaryText,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                ServlyFinancialRecord.formatPkr(record.amountPkr),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            'Verified completed-booking record. Payment method: Cash. '
            'Physical cash settlement is not independently verified by Servly.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: secondaryText,
              fontSize: 10.5,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            button: true,
            label: _isSaving
                ? 'Preparing Servly receipt'
                : 'Download Servly receipt',
            child: ServlyGlassSurface(
              level: isWorker
                  ? ServlyGlassLevel.card
                  : ServlyGlassLevel.customerCard,
              radius: 16,
              blur: 15,
              animateBorder: false,
              onTap: _isSaving ? null : _download,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _isSaving
                    ? ServlyProcessingLabel(
                        key: const ValueKey<String>('receipt-processing'),
                        label: 'Preparing receipt...',
                        icon: Icons.receipt_long_rounded,
                        color: primary,
                        compact: true,
                      )
                    : Row(
                        key: const ValueKey<String>('receipt-download'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            Icons.download_rounded,
                            size: 18,
                            color: primary,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Download Receipt',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
