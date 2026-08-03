import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';

class WorkerActiveJobScreen extends StatefulWidget {
  const WorkerActiveJobScreen({
    required this.bookingId,
    super.key,
  });

  final String bookingId;

  @override
  State<WorkerActiveJobScreen> createState() =>
      _WorkerActiveJobScreenState();
}

class _WorkerActiveJobScreenState
    extends State<WorkerActiveJobScreen> {
  late final FirestoreBookingService _bookingService;
  late final AuthController _authController;

  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();

    _bookingService =
        serviceLocator<FirestoreBookingService>();

    _authController =
        serviceLocator<AuthController>();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior:
          SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _cancelJob() async {
    if (_isProcessing) {
      return;
    }

    final workerId =
        _authController.currentUser?.uid;

    if (workerId == null) {
      _showMessage(
        'Worker account not found.',
      );
      return;
    }

    final confirmed =
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Cancel this job?',
          ),
          content: const Text(
            'The customer will be informed that you cancelled this booking.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text(
                'Keep Job',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              child: const Text(
                'Cancel Job',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted ||
        confirmed != true) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      await _bookingService
          .cancelBookingByWorker(
        bookingId:
        widget.bookingId,
        workerId:
        workerId,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isProcessing = false;
      });

      _showMessage(
        'Unable to cancel job: $error',
      );

      return;
    }

    if (!mounted) {
      return;
    }

    Navigator.pop(context);
  }

  Future<void> _completeJob() async {
    if (_isProcessing) {
      return;
    }

    final workerId =
        _authController.currentUser?.uid;

    if (workerId == null) {
      _showMessage(
        'Worker account not found.',
      );
      return;
    }

    final confirmed =
    await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Complete service?',
          ),
          content: const Text(
            'Confirm that the service has been completed.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text(
                'Not Yet',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              child: const Text(
                'Complete',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted ||
        confirmed != true) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      await _bookingService
          .completeBookingByWorker(
        bookingId:
        widget.bookingId,
        workerId:
        workerId,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isProcessing = false;
      });

      _showMessage(
        'Unable to complete job: $error',
      );

      return;
    }

    if (!mounted) {
      return;
    }

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    return PopScope(
      canPop: !_isProcessing,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Active Job',
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding:
            const EdgeInsets.all(
              20,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints:
                const BoxConstraints(
                  maxWidth: 620,
                ),
                child: Column(
                  crossAxisAlignment:
                  CrossAxisAlignment
                      .stretch,
                  children: [
                    Container(
                      padding:
                      const EdgeInsets.all(
                        20,
                      ),
                      decoration:
                      BoxDecoration(
                        color: colorScheme
                            .primaryContainer,
                        borderRadius:
                        BorderRadius
                            .circular(
                          22,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons
                                    .work_history_rounded,
                                color:
                                colorScheme
                                    .primary,
                                size:
                                30,
                              ),
                              const SizedBox(
                                width:
                                10,
                              ),
                              Expanded(
                                child:
                                Text(
                                  'Active Service',
                                  style: theme
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                    fontWeight:
                                    FontWeight
                                        .w800,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(
                            height:
                            20,
                          ),

                          Text(
                            'Booking ID',
                            style: theme
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                              color:
                              colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),

                          const SizedBox(
                            height:
                            4,
                          ),

                          Text(
                            widget.bookingId,
                            style: theme
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                              fontWeight:
                              FontWeight
                                  .w700,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(
                      height:
                      24,
                    ),

                    FilledButton.icon(
                      onPressed:
                      _isProcessing
                          ? null
                          : () {
                        // Next step:
                        // workerArriving
                        // + Supabase GPS.
                      },
                      icon: const Icon(
                        Icons
                            .navigation_rounded,
                      ),
                      label:
                      const Text(
                        'Start Journey',
                      ),
                      style:
                      FilledButton
                          .styleFrom(
                        minimumSize:
                        const Size
                            .fromHeight(
                          56,
                        ),
                      ),
                    ),

                    const SizedBox(
                      height:
                      12,
                    ),

                    FilledButton.icon(
                      onPressed:
                      _isProcessing
                          ? null
                          : _completeJob,
                      icon: const Icon(
                        Icons
                            .check_circle_outline_rounded,
                      ),
                      label:
                      const Text(
                        'Complete Service',
                      ),
                      style:
                      FilledButton
                          .styleFrom(
                        minimumSize:
                        const Size
                            .fromHeight(
                          56,
                        ),
                      ),
                    ),

                    const SizedBox(
                      height:
                      12,
                    ),

                    OutlinedButton.icon(
                      onPressed:
                      _isProcessing
                          ? null
                          : _cancelJob,
                      icon: const Icon(
                        Icons
                            .close_rounded,
                      ),
                      label:
                      const Text(
                        'Cancel Job',
                      ),
                      style:
                      OutlinedButton
                          .styleFrom(
                        minimumSize:
                        const Size
                            .fromHeight(
                          56,
                        ),
                      ),
                    ),

                    if (_isProcessing) ...[
                      const SizedBox(
                        height:
                        22,
                      ),
                      const Center(
                        child:
                        CircularProgressIndicator(),
                      ),
                    ],

                    const SizedBox(
                      height:
                      24,
                    ),

                    Text(
                      'You can go back to Worker Home at any time. '
                          'Your active job will remain available until it is completed or cancelled.',
                      textAlign:
                      TextAlign
                          .center,
                      style: theme
                          .textTheme
                          .bodySmall
                          ?.copyWith(
                        color:
                        colorScheme
                            .onSurfaceVariant,
                        height:
                        1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}