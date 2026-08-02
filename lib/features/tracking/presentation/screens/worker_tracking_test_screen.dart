import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../controllers/tracking_controller.dart';

class WorkerTrackingTestScreen extends StatefulWidget {
  const WorkerTrackingTestScreen({
    required this.bookingId,
    required this.workerId,
    super.key,
  });

  final String bookingId;
  final String workerId;

  @override
  State<WorkerTrackingTestScreen> createState() =>
      _WorkerTrackingTestScreenState();
}

class _WorkerTrackingTestScreenState extends State<WorkerTrackingTestScreen> {
  late final TrackingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = serviceLocator<TrackingController>();
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _startTracking() async {
    final success = await _controller.startWorkerTracking(
      bookingId: widget.bookingId,
      workerId: widget.workerId,
    );

    if (!mounted) {
      return;
    }

    if (!success) {
      _showMessage(
        _controller.errorMessage ?? 'Unable to start worker tracking.',
      );
    }
  }

  Future<void> _stopTracking() async {
    final success = await _controller.stopWorkerTracking(
      bookingId: widget.bookingId,
    );

    if (!mounted) {
      return;
    }

    if (!success) {
      _showMessage(
        _controller.errorMessage ?? 'Unable to stop worker tracking.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isPublishing = _controller.isWorkerPublishing;
    final error = _controller.errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('Worker Tracking Test')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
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
                          'Tracking test',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _InfoRow(label: 'Booking ID', value: widget.bookingId),
                        const SizedBox(height: 10),
                        _InfoRow(label: 'Worker ID', value: widget.workerId),
                        const SizedBox(height: 10),
                        _InfoRow(
                          label: 'Status',
                          value: isPublishing
                              ? 'Publishing live GPS'
                              : 'Stopped',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (error != null)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        error,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  if (error != null) const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: isPublishing ? null : _startTracking,
                    icon: const Icon(Icons.my_location_rounded),
                    label: const Text('Start Live Tracking'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: isPublishing ? _stopTracking : null,
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('Stop Tracking'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class WorkerTrackingTestArguments {
  const WorkerTrackingTestArguments({
    required this.bookingId,
    required this.workerId,
  });

  final String bookingId;
  final String workerId;
}
