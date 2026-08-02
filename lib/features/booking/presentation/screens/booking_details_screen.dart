import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../widgets/booking_photo_picker.dart';

class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({required this.draft, super.key});

  final BookingDraft draft;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  static const int _maximumPhotos = 3;
  static const int _maximumDescriptionLength = 500;

  final TextEditingController _descriptionController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> _photos = [];

  DateTime? _scheduledDate;
  TimeOfDay? _scheduledTime;
  bool _isPickingPhoto = false;

  bool get _isScheduled => widget.draft.bookingType == BookingType.scheduled;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _showPhotoSourceSheet() async {
    if (_photos.length >= _maximumPhotos || _isPickingPhoto) {
      return;
    }

    FocusScope.of(context).unfocus();

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  subtitle: const Text('Select one or more existing photos'),
                  onTap: () {
                    Navigator.pop(context, ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Take a photo'),
                  subtitle: const Text('Use your camera to capture the issue'),
                  onTap: () {
                    Navigator.pop(context, ImageSource.camera);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) {
      return;
    }

    await _pickPhotos(source);
  }

  Future<void> _pickPhotos(ImageSource source) async {
    setState(() {
      _isPickingPhoto = true;
    });

    try {
      if (source == ImageSource.camera) {
        final photo = await _imagePicker.pickImage(
          source: ImageSource.camera,
          imageQuality: 72,
          maxWidth: 1600,
        );

        if (photo != null && _photos.length < _maximumPhotos) {
          setState(() {
            _photos.add(photo);
          });
        }

        return;
      }

      final remainingSlots = _maximumPhotos - _photos.length;

      final selectedPhotos = await _imagePicker.pickMultiImage(
        imageQuality: 72,
        maxWidth: 1600,
      );

      if (selectedPhotos.isEmpty) {
        return;
      }

      setState(() {
        _photos.addAll(selectedPhotos.take(remainingSlots));
      });

      if (selectedPhotos.length > remainingSlots && mounted) {
        _showMessage('Only $_maximumPhotos photos can be added.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to access photos. Please check app permissions.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPickingPhoto = false;
        });
      }
    }
  }

  void _removePhoto(int index) {
    if (index < 0 || index >= _photos.length) {
      return;
    }

    setState(() {
      _photos.removeAt(index);
    });
  }

  Future<void> _selectDate() async {
    FocusScope.of(context).unfocus();

    final now = DateTime.now();
    final initialDate = _scheduledDate ?? now;

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(now) ? now : initialDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );

    if (selectedDate == null) {
      return;
    }

    setState(() {
      _scheduledDate = selectedDate;
    });
  }

  Future<void> _selectTime() async {
    FocusScope.of(context).unfocus();

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: _scheduledTime ?? TimeOfDay.now(),
    );

    if (selectedTime == null) {
      return;
    }

    setState(() {
      _scheduledTime = selectedTime;
    });
  }

  DateTime? _buildScheduledDateTime() {
    final date = _scheduledDate;
    final time = _scheduledTime;

    if (date == null || time == null) {
      return null;
    }

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  void _continueToLocation() {
    FocusScope.of(context).unfocus();

    DateTime? scheduledAt;

    if (_isScheduled) {
      scheduledAt = _buildScheduledDateTime();

      if (scheduledAt == null) {
        _showMessage('Please choose your preferred date and time.');
        return;
      }

      if (!scheduledAt.isAfter(DateTime.now())) {
        _showMessage('Please choose a future date and time.');
        return;
      }
    }

    final updatedDraft = widget.draft.copyWith(
      description: _descriptionController.text.trim(),
      photoPaths: _photos.map((photo) => photo.path).toList(),
      scheduledAt: scheduledAt,
    );

    Navigator.pushNamed(
      context,
      AppRoutes.bookingLocation,
      arguments: updatedDraft,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  String _formattedDate(BuildContext context) {
    final date = _scheduledDate;

    if (date == null) {
      return 'Choose date';
    }

    return MaterialLocalizations.of(context).formatMediumDate(date);
  }

  String _formattedTime(BuildContext context) {
    final time = _scheduledTime;

    if (time == null) {
      return 'Choose time';
    }

    return MaterialLocalizations.of(context).formatTimeOfDay(time);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Booking Details')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BookingSummary(draft: widget.draft),
                        const SizedBox(height: 28),
                        Text(
                          'Tell us what you need',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'A short description helps workers send a more accurate offer.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          controller: _descriptionController,
                          minLines: 4,
                          maxLines: 7,
                          maxLength: _maximumDescriptionLength,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Problem description',
                            hintText:
                                'Example: The kitchen switch is sparking...',
                            alignLabelWithHint: true,
                          ),
                        ),
                        if (_isScheduled) ...[
                          const SizedBox(height: 22),
                          Text(
                            'Preferred schedule',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _selectDate,
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                  ),
                                  label: Text(_formattedDate(context)),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(56),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _selectTime,
                                  icon: const Icon(Icons.schedule_outlined),
                                  label: Text(_formattedTime(context)),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(56),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 28),
                        BookingPhotoPicker(
                          photos: _photos,
                          maximumPhotos: _maximumPhotos,
                          onAddPressed: _showPhotoSourceSheet,
                          onRemovePressed: _removePhoto,
                        ),
                        if (_isPickingPhoto) ...[
                          const SizedBox(height: 16),
                          const LinearProgressIndicator(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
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
                  onPressed: _isPickingPhoto ? null : _continueToLocation,
                  icon: const Icon(Icons.location_on_outlined),
                  label: const Text('Continue to Location'),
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

class _BookingSummary extends StatelessWidget {
  const _BookingSummary({required this.draft});

  final BookingDraft draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(
              draft.category.icon,
              color: colorScheme.onPrimary,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.category.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  draft.bookingType.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
