import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/entities/worker_job_request.dart';
import '../../domain/entities/worker_offer_draft.dart';

class SendOfferScreen extends StatefulWidget {
  const SendOfferScreen({required this.request, super.key});

  final WorkerJobRequest request;

  @override
  State<SendOfferScreen> createState() => _SendOfferScreenState();
}

class _SendOfferScreenState extends State<SendOfferScreen> {
  static const double _minimumPrice = 500;
  static const double _maximumPrice = 800;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _priceController = TextEditingController();

  bool _isSubmitting = false;

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  String? _validatePrice(String? value) {
    final normalized = value?.trim() ?? '';

    if (normalized.isEmpty) {
      return 'Please enter your offer price';
    }

    final price = double.tryParse(normalized);

    if (price == null) {
      return 'Enter a valid amount';
    }

    if (price < _minimumPrice) {
      return 'Minimum allowed price is Rs ${_minimumPrice.toStringAsFixed(0)}';
    }

    if (price > _maximumPrice) {
      return 'Maximum allowed price is Rs ${_maximumPrice.toStringAsFixed(0)}';
    }

    return null;
  }

  Future<void> _submitOffer() async {
    FocusScope.of(context).unfocus();

    final valid = _formKey.currentState?.validate() ?? false;

    if (!valid || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final workerId = serviceLocator<AuthController>().currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      setState(() {
        _isSubmitting = false;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Worker account not found. Please sign in again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    final price = double.parse(_priceController.text.trim());

    final draft = WorkerOfferDraft(
      requestId: widget.request.id,
      workerId: workerId,
      price: price,
      createdAt: DateTime.now(),
    );

    Navigator.pop(context, draft);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Send Offer')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RequestSummary(request: widget.request),

                          const SizedBox(height: 28),

                          Text(
                            'Your offer',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Text(
                            'Enter the amount you want to charge for this service.',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),

                          const SizedBox(height: 20),

                          TextFormField(
                            controller: _priceController,
                            enabled: !_isSubmitting,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: false,
                            ),
                            textInputAction: TextInputAction.done,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            validator: _validatePrice,
                            onFieldSubmitted: (_) {
                              _submitOffer();
                            },
                            decoration: const InputDecoration(
                              labelText: 'Offer price',
                              hintText: '650',
                              prefixText: 'Rs ',
                              prefixIcon: Icon(Icons.payments_outlined),
                            ),
                          ),

                          const SizedBox(height: 14),

                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'For the MVP, offers must remain between '
                                    'Rs ${_minimumPrice.toStringAsFixed(0)} '
                                    'and Rs ${_maximumPrice.toStringAsFixed(0)}.',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            Container(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: FilledButton.icon(
                  onPressed: _isSubmitting ? null : _submitOffer,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    _isSubmitting ? 'Sending Offer...' : 'Send Offer',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestSummary extends StatelessWidget {
  const _RequestSummary({required this.request});

  final WorkerJobRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.serviceName,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            request.address,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (request.description?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 14),
            Text(
              request.description!,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}
