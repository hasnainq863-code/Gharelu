import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../data/services/booking_photo_storage_service.dart';

class BookingPhotoGallery extends StatefulWidget {
  const BookingPhotoGallery({
    required this.bookingId,
    required this.photoCount,
    required this.isWorker,
    super.key,
  });

  final String bookingId;
  final int photoCount;
  final bool isWorker;

  static int countFromBooking(Map<String, dynamic>? booking) {
    final raw = booking?['photoPaths'];

    if (raw is! List) {
      return 0;
    }

    return raw
        .whereType<String>()
        .map((path) => path.trim())
        .where((path) => path.isNotEmpty)
        .take(BookingPhotoStorageService.maximumPhotos)
        .length;
  }

  @override
  State<BookingPhotoGallery> createState() => _BookingPhotoGalleryState();
}

class _BookingPhotoGalleryState extends State<BookingPhotoGallery> {
  final BookingPhotoStorageService _storage = BookingPhotoStorageService();

  List<String> _signedUrls = const <String>[];
  bool _isLoading = false;
  String? _errorMessage;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();

    if (widget.photoCount > 0) {
      unawaited(_load());
    }
  }

  @override
  void didUpdateWidget(covariant BookingPhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.bookingId != widget.bookingId ||
        oldWidget.photoCount != widget.photoCount) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final version = ++_requestVersion;

    if (widget.photoCount <= 0) {
      if (!mounted) {
        return;
      }

      setState(() {
        _signedUrls = const <String>[];
        _isLoading = false;
        _errorMessage = null;
      });

      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _signedUrls = const <String>[];
    });

    try {
      final urls = await _storage.fetchSignedPhotoUrls(
        bookingId: widget.bookingId,
      );

      if (!mounted || version != _requestVersion) {
        return;
      }

      if (urls.length != widget.photoCount) {
        throw const BookingPhotoStorageException(
          'Secure booking photos are temporarily unavailable.',
        );
      }

      setState(() {
        _signedUrls = urls;
        _isLoading = false;
      });
    } on BookingPhotoStorageException catch (error) {
      if (!mounted || version != _requestVersion) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted || version != _requestVersion) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load booking photos.';
      });
    }
  }

  Future<void> _openPhoto(int index) async {
    try {
      // Refresh the short-lived link before opening the full image.
      final urls = await _storage.fetchSignedPhotoUrls(
        bookingId: widget.bookingId,
      );

      if (!mounted) {
        return;
      }

      if (index < 0 || index >= urls.length) {
        _showMessage('This booking photo is unavailable.');
        return;
      }

      final url = urls[index];

      await showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.78),
        builder: (dialogContext) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(18),
            child: Stack(
              children: <Widget>[
                Center(
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: 320,
                            height: 260,
                            alignment: Alignment.center,
                            color: Colors.black.withValues(alpha: 0.65),
                            child: const Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white70,
                              size: 44,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton.filledTonal(
                    tooltip: 'Close photo',
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          );
        },
      );
    } on BookingPhotoStorageException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to open this booking photo.');
      }
    }
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);

    if (messenger == null) {
      return;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.photoCount <= 0) {
      return const SizedBox.shrink();
    }

    final primary = widget.isWorker
        ? AppColors.primary
        : AppColors.customerPrimary;

    final titleColor = widget.isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final subtitleColor = widget.isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: widget.isWorker
          ? ServlyGlassLevel.card
          : ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.09),
                ),
                child: Icon(
                  Icons.photo_library_outlined,
                  size: 18,
                  color: primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Booking photos',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: titleColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.isWorker
                          ? 'Customer-provided problem photos'
                          : 'Photos securely attached to this booking',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: subtitleColor,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${widget.photoCount}',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoading)
            Container(
              height: 102,
              alignment: Alignment.center,
              child: Text(
                'Loading secure photos...',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: subtitleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else if (_errorMessage != null)
            Column(
              children: <Widget>[
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: subtitleColor,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 7),
                TextButton.icon(
                  onPressed: () {
                    unawaited(_load());
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Retry'),
                  style: TextButton.styleFrom(foregroundColor: primary),
                ),
              ],
            )
          else
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _signedUrls.length,
                separatorBuilder: (context, index) => const SizedBox(width: 9),
                itemBuilder: (context, index) {
                  final url = _signedUrls[index];

                  return GestureDetector(
                    onTap: () {
                      unawaited(_openPhoto(index));
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: SizedBox(
                        width: 112,
                        height: 112,
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) {
                              return child;
                            }

                            return Container(
                              alignment: Alignment.center,
                              color: primary.withValues(alpha: 0.05),
                              child: Icon(
                                Icons.image_outlined,
                                size: 28,
                                color: primary.withValues(alpha: 0.55),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              alignment: Alignment.center,
                              color: primary.withValues(alpha: 0.05),
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 28,
                                color: primary,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
