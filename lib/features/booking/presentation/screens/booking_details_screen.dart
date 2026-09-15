import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../data/services/booking_location_service.dart';
import '../../data/services/booking_photo_storage_service.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/cook_pricing_rules.dart';
import '../../domain/driver_pricing_rules.dart';
import '../../domain/trade_negotiation_rules.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/entities/worker_search_arguments.dart';
import '../controllers/booking_controller.dart';
import '../controllers/booking_location_controller.dart';
import '../widgets/booking_photo_picker.dart';
import 'booking_location_picker_screen.dart';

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
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _landmarkController = TextEditingController();

  late final BookingLocationController _locationController;
  late final BookingController _bookingController;
  late final BookingPhotoStorageService _photoStorageService;

  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> _photos = [];

  DateTime? _scheduledDate;
  TimeOfDay? _scheduledTime;

  bool _isPickingPhoto = false;
  bool _isUploadingPhotos = false;
  bool _locationSelectedOnMap = false;

  int _durationHours = CleaningPricingRules.supportedDurationHours.first;
  int _hourlyRate = CleaningPricingRules.minimumHourlyRate;
  int _cookPeopleCount = 1;
  int _cookOffer = CookPricingRules.minimumMealOffer;

  String _driverTripType = 'local';
  String _driverVehicleType = 'sedan';
  String _driverTransmission = 'automatic';
  int _driverDurationHours = 2;
  int _driverDrivingDays = 1;
  int _driverOffer = DriverPricingRules.localMinimumForHours(2);
  TradeRequestType _tradeRequestType = TradeRequestType.repair;
  int _tradeOffer = TradeNegotiationRules.minimumCustomerOffer;

  @override
  void initState() {
    super.initState();

    _locationController = serviceLocator<BookingLocationController>();
    _bookingController = serviceLocator<BookingController>();
    _photoStorageService = BookingPhotoStorageService();

    _locationController.addListener(_onLocationControllerChanged);
    _bookingController.addListener(_onBookingControllerChanged);

    _descriptionController.text = widget.draft.description;
    _addressController.text = widget.draft.completeAddress;
    _landmarkController.text = widget.draft.landmark;

    final existingSchedule = widget.draft.scheduledAt;
    if (_isScheduled && existingSchedule != null) {
      _scheduledDate = DateTime(
        existingSchedule.year,
        existingSchedule.month,
        existingSchedule.day,
      );
      _scheduledTime = TimeOfDay.fromDateTime(existingSchedule);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _detectLocation();
    });
    final draftDuration = widget.draft.durationHours;
    if (CleaningPricingRules.isValidDuration(draftDuration)) {
      _durationHours = draftDuration!;
    }
    final draftRate = widget.draft.customerHourlyRate;
    if (CleaningPricingRules.isValidCustomerHourlyRate(draftRate)) {
      _hourlyRate = draftRate!;
    }
    final draftPeople = widget.draft.cookPeopleCount;
    if (CookPricingRules.isValidPeopleCount(draftPeople)) {
      _cookPeopleCount = draftPeople!;
    }
    final draftCookOffer = widget.draft.customerCookOffer;
    if (CookPricingRules.isValidCustomerMealOffer(draftCookOffer)) {
      _cookOffer = draftCookOffer!;
    }

    if (widget.draft.isDriver) {
      if (DriverPricingRules.isValidTripType(widget.draft.driverTripType)) {
        _driverTripType = widget.draft.driverTripType!.trim().toLowerCase();
      }
      if (DriverPricingRules.isValidVehicleType(
        widget.draft.driverVehicleType,
      )) {
        _driverVehicleType = widget.draft.driverVehicleType!
            .trim()
            .toLowerCase();
      }
      if (DriverPricingRules.isValidTransmission(
        widget.draft.driverTransmission,
      )) {
        _driverTransmission = widget.draft.driverTransmission!
            .trim()
            .toLowerCase();
      }
      if (DriverPricingRules.localDurationOptions.contains(
        widget.draft.driverDurationHours,
      )) {
        _driverDurationHours = widget.draft.driverDurationHours!;
      }
      if ((widget.draft.driverDrivingDays ?? 0) >= 1) {
        _driverDrivingDays = widget.draft.driverDrivingDays!;
      }
      final draftOffer = widget.draft.customerDriverOffer;
      if (DriverPricingRules.isValidCustomerOffer(
        tripType: _driverTripType,
        durationHours: _driverDurationHours,
        drivingDays: _driverDrivingDays,
        offer: draftOffer,
      )) {
        _driverOffer = draftOffer!;
      } else {
        _driverOffer = DriverPricingRules.minimumOffer(
          tripType: _driverTripType,
          durationHours: _driverDurationHours,
          drivingDays: _driverDrivingDays,
        );
      }
    }

    _tradeRequestType = widget.draft.tradeRequestType;
    final draftTradeOffer = widget.draft.customerTradeOffer;
    if (TradeNegotiationRules.isValidCustomerTradeOffer(
      requestType: _tradeRequestType,
      amount: draftTradeOffer,
    )) {
      _tradeOffer = draftTradeOffer!;
    } else {
      _tradeOffer = _tradeRequestType == TradeRequestType.inspection
          ? TradeNegotiationRules.minimumInspectionOffer
          : TradeNegotiationRules.minimumCustomerOffer;
    }
  }

  bool get _isScheduled => widget.draft.bookingType == BookingType.scheduled;

  @override
  void dispose() {
    _locationController.removeListener(_onLocationControllerChanged);
    _bookingController.removeListener(_onBookingControllerChanged);

    _locationController.dispose();
    _bookingController.dispose();

    _descriptionController.dispose();
    _addressController.dispose();
    _landmarkController.dispose();

    super.dispose();
  }

  void _onLocationControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onBookingControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _detectLocation() async {
    if (_bookingController.isCreating || _locationController.isLoading) {
      return;
    }

    final success = await _locationController.detectCurrentLocation();

    if (!mounted) {
      return;
    }

    if (success) {
      setState(() {
        _locationSelectedOnMap = false;
      });
      return;
    }

    // A GPS request can legitimately be superseded when the customer confirms
    // a point on the map. In that case there is no GPS error to show and the
    // manually selected location must remain authoritative.
    final errorMessage = _locationController.errorMessage;
    if (errorMessage == null || errorMessage.trim().isEmpty) {
      return;
    }

    _showMessage(errorMessage);
  }

  Future<void> _chooseLocationOnMap() async {
    if (_bookingController.isCreating) {
      return;
    }

    FocusScope.of(context).unfocus();

    final selected = await Navigator.push<BookingLocationResult>(
      context,
      MaterialPageRoute<BookingLocationResult>(
        builder: (_) => BookingLocationPickerScreen(
          initialLocation: _locationController.location,
        ),
      ),
    );

    if (!mounted || selected == null) {
      return;
    }

    _locationController.useSelectedLocation(selected);

    setState(() {
      _locationSelectedOnMap = true;
    });
  }

  // ==========================================================================
  // PHOTOS
  // ==========================================================================

  Future<void> _showPhotoSourceSheet() async {
    if (_photos.length >= _maximumPhotos || _isPickingPhoto) {
      return;
    }

    FocusScope.of(context).unfocus();

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.customerBackgroundLight,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'Add a photo',
                  style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 16),

                _PhotoSourceOption(
                  icon: Icons.photo_library_outlined,
                  title: 'Choose from gallery',
                  subtitle: 'Select one or more existing photos',
                  onTap: () {
                    Navigator.pop(sheetContext, ImageSource.gallery);
                  },
                ),

                const SizedBox(height: 10),

                _PhotoSourceOption(
                  icon: Icons.photo_camera_outlined,
                  title: 'Take a photo',
                  subtitle: 'Use your camera to capture the issue',
                  onTap: () {
                    Navigator.pop(sheetContext, ImageSource.camera);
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

  // ==========================================================================
  // SCHEDULE
  // ==========================================================================

  Future<void> _selectScheduledDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _scheduledDate ?? today;

    final selected = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );

    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      _scheduledDate = selected;
    });
  }

  Future<void> _selectScheduledTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _scheduledTime ?? TimeOfDay.now(),
    );

    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      _scheduledTime = selected;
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

  // ==========================================================================
  // CONTINUE
  // ==========================================================================

  Future<void> _createBooking() async {
    if (_isPickingPhoto ||
        _isUploadingPhotos ||
        _locationController.isLoading ||
        _bookingController.isCreating) {
      return;
    }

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

    if (widget.draft.isCleaning &&
        (!CleaningPricingRules.isValidDuration(_durationHours) ||
            !CleaningPricingRules.isValidCustomerHourlyRate(_hourlyRate))) {
      _showMessage('Choose a valid Cleaning duration and hourly offer.');
      return;
    }

    if (widget.draft.isCook && _descriptionController.text.trim().isEmpty) {
      _showMessage('Please describe the complete meal you want prepared.');
      return;
    }

    if (widget.draft.isCook &&
        (!CookPricingRules.isValidPeopleCount(_cookPeopleCount) ||
            !CookPricingRules.isValidCustomerMealOffer(_cookOffer))) {
      _showMessage(
        'Choose at least 1 person and a starting offer of Rs 1,000 or more.',
      );
      return;
    }

    if (widget.draft.isDriver && _descriptionController.text.trim().isEmpty) {
      _showMessage('Please describe the Driver trip or duty.');
      return;
    }

    if (widget.draft.isDriver &&
        (!DriverPricingRules.isValidVehicleType(_driverVehicleType) ||
            !DriverPricingRules.isValidTransmission(_driverTransmission) ||
            !DriverPricingRules.isValidCustomerOffer(
              tripType: _driverTripType,
              durationHours: _driverDurationHours,
              drivingDays: _driverDrivingDays,
              offer: _driverOffer,
            ))) {
      _showMessage('Choose valid Driver details and a valid starting offer.');
      return;
    }

    if (widget.draft.isTradeService &&
        _descriptionController.text.trim().isEmpty) {
      _showMessage('Please describe the plumbing/electrical problem.');
      return;
    }

    if (widget.draft.isTradeService &&
        !TradeNegotiationRules.isValidCustomerTradeOffer(
          requestType: _tradeRequestType,
          amount: _tradeOffer,
        )) {
      _showMessage(
        _tradeRequestType == TradeRequestType.inspection
            ? 'Choose an inspection offer from Rs 350 to Rs 1,500.'
            : 'Choose a starting offer from Rs 500 to Rs 10,000.',
      );
      return;
    }

    final location = _locationController.location;

    if (location == null) {
      _showMessage(
        'Choose a service location using GPS or the map before searching for workers.',
      );
      return;
    }

    if (_isScheduled && location.serviceCity == null) {
      _showMessage(
        'Scheduled service is currently available only in Islamabad or Rawalpindi. Choose a supported service location.',
      );
      return;
    }

    final updatedDraft = widget.draft.copyWith(
      description: _descriptionController.text.trim(),
      // Never persist local phone filesystem paths in Firestore.
      // Secure storage references are attached after booking creation.
      photoPaths: const <String>[],
      scheduledAt: scheduledAt,
      durationHours: widget.draft.isCleaning ? _durationHours : null,
      customerHourlyRate: widget.draft.isCleaning ? _hourlyRate : null,
      customerTradeOffer: widget.draft.isTradeService ? _tradeOffer : null,
      tradeRequestType: widget.draft.isTradeService
          ? _tradeRequestType
          : widget.draft.tradeRequestType,
      cookPeopleCount: widget.draft.isCook ? _cookPeopleCount : null,
      customerCookOffer: widget.draft.isCook ? _cookOffer : null,
      driverTripType: widget.draft.isDriver ? _driverTripType : null,
      driverVehicleType: widget.draft.isDriver ? _driverVehicleType : null,
      driverTransmission: widget.draft.isDriver ? _driverTransmission : null,
      driverDurationHours: widget.draft.isDriver && _driverTripType == 'local'
          ? _driverDurationHours
          : null,
      driverDrivingDays: widget.draft.isDriver && _driverTripType == 'intercity'
          ? _driverDrivingDays
          : null,
      customerDriverOffer: widget.draft.isDriver ? _driverOffer : null,
      latitude: location.latitude,
      longitude: location.longitude,
      detectedAddress: location.detectedAddress,
      serviceCity: location.serviceCity,
      completeAddress: _addressController.text.trim(),
      landmark: _landmarkController.text.trim(),
    );

    final bookingId = await _bookingController.createBooking(updatedDraft);

    if (!mounted) {
      return;
    }

    if (bookingId == null || bookingId.trim().isEmpty) {
      _showMessage(
        _bookingController.errorMessage ??
            'Unable to create this booking. Please try again.',
      );
      return;
    }

    String? photoUploadWarning;

    if (_photos.isNotEmpty) {
      setState(() {
        _isUploadingPhotos = true;
      });

      try {
        await _photoStorageService.uploadBookingPhotos(
          bookingId: bookingId,
          filePaths: _photos.map((photo) => photo.path).toList(growable: false),
        );
      } on BookingPhotoStorageException catch (error) {
        photoUploadWarning = error.message;
      } catch (_) {
        photoUploadWarning = 'Unable to upload the selected booking photos.';
      } finally {
        if (mounted) {
          setState(() {
            _isUploadingPhotos = false;
          });
        }
      }
    }

    if (!mounted) {
      return;
    }

    if (photoUploadWarning != null) {
      _showMessage('$photoUploadWarning Booking will continue without photos.');
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.workerSearch,
      (route) => route.settings.name == AppRoutes.customer,
      arguments: WorkerSearchArguments(
        bookingId: bookingId,
        draft: updatedDraft,
      ),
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

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final location = _locationController.location;
    final locationBusy =
        _locationController.isLoading ||
        _bookingController.isCreating ||
        _isUploadingPhotos;

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // TOP BAR
              // ==============================================================
              ServlyCustomerPageHeader(
                title: 'Booking Details',
                onBack: () => Navigator.pop(context),
              ),

              // ==============================================================
              // SCROLLABLE CONTENT
              // ==============================================================
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // ======================================================
                      // SUMMARY
                      // ======================================================
                      _BookingSummary(draft: widget.draft),

                      if (widget.draft.isCleaning) ...<Widget>[
                        const SizedBox(height: 18),
                        _CleaningPricingSelector(
                          durationHours: _durationHours,
                          hourlyRate: _hourlyRate,
                          onDurationChanged: (value) {
                            setState(() {
                              _durationHours = value;
                            });
                          },
                          onHourlyRateChanged: (value) {
                            setState(() {
                              _hourlyRate = value;
                            });
                          },
                        ),
                      ],

                      if (widget.draft.isCook) ...<Widget>[
                        const SizedBox(height: 18),
                        _CookMealPricingSelector(
                          peopleCount: _cookPeopleCount,
                          offer: _cookOffer,
                          onPeopleChanged: (value) {
                            setState(() {
                              _cookPeopleCount = value;
                            });
                          },
                          onOfferChanged: (value) {
                            setState(() {
                              _cookOffer = value;
                            });
                          },
                        ),
                      ],

                      if (widget.draft.isDriver) ...<Widget>[
                        const SizedBox(height: 18),
                        _DriverPricingSelector(
                          tripType: _driverTripType,
                          vehicleType: _driverVehicleType,
                          transmission: _driverTransmission,
                          durationHours: _driverDurationHours,
                          drivingDays: _driverDrivingDays,
                          offer: _driverOffer,
                          onTripTypeChanged: (value) {
                            setState(() {
                              _driverTripType = value;
                              _driverOffer = DriverPricingRules.minimumOffer(
                                tripType: value,
                                durationHours: _driverDurationHours,
                                drivingDays: _driverDrivingDays,
                              );
                            });
                          },
                          onVehicleTypeChanged: (value) =>
                              setState(() => _driverVehicleType = value),
                          onTransmissionChanged: (value) =>
                              setState(() => _driverTransmission = value),
                          onDurationChanged: (value) {
                            setState(() {
                              _driverDurationHours = value;
                              final minimum = DriverPricingRules.minimumOffer(
                                tripType: _driverTripType,
                                durationHours: value,
                                drivingDays: _driverDrivingDays,
                              );
                              if (_driverOffer < minimum) {
                                _driverOffer = minimum;
                              }
                            });
                          },
                          onDrivingDaysChanged: (value) {
                            setState(() {
                              _driverDrivingDays = value;
                              final minimum = DriverPricingRules.minimumOffer(
                                tripType: _driverTripType,
                                durationHours: _driverDurationHours,
                                drivingDays: value,
                              );
                              if (_driverOffer < minimum) {
                                _driverOffer = minimum;
                              }
                            });
                          },
                          onOfferChanged: (value) =>
                              setState(() => _driverOffer = value),
                        ),
                      ],

                      if (widget.draft.isTradeService) ...<Widget>[
                        const SizedBox(height: 18),
                        _TradePricingSelector(
                          requestType: _tradeRequestType,
                          offer: _tradeOffer,
                          onRequestTypeChanged: (value) {
                            if (value == _tradeRequestType) return;
                            setState(() {
                              _tradeRequestType = value;
                              _tradeOffer = value == TradeRequestType.inspection
                                  ? TradeNegotiationRules.minimumInspectionOffer
                                  : TradeNegotiationRules.minimumCustomerOffer;
                            });
                          },
                          onOfferChanged: (value) {
                            setState(() {
                              _tradeOffer = value;
                            });
                          },
                        ),
                      ],

                      const SizedBox(height: 26),

                      // ======================================================
                      // DESCRIPTION TITLE
                      // ======================================================
                      Text(
                        widget.draft.isCook
                            ? 'Describe the complete meal'
                            : widget.draft.isDriver
                            ? 'Describe the trip or Driver duty'
                            : 'Tell us what you need',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 24,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.65,
                        ),
                      ),

                      const SizedBox(height: 7),

                      Text(
                        widget.draft.isCook
                            ? 'List the whole meal in one description. The Rs 1,000 floor covers the complete agreed meal, not each dish.'
                            : widget.draft.isDriver
                            ? 'Describe pickup/drop, waiting, route, or duty expectations. You provide the vehicle; fuel, tolls and parking remain your responsibility.'
                            : 'A short description helps workers understand the job and send a better offer.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 17),

                      // ======================================================
                      // DESCRIPTION GLASS BOX
                      // ======================================================
                      ServlyCustomerGlassField(
                        controller: _descriptionController,
                        hintText: widget.draft.isDriver
                            ? 'Trip / duty details: pickup, destinations, stops, timing, and any important driving instructions.'
                            : 'Example: The kitchen switch is sparking...',
                        minLines: 4,
                        maxLines: 6,
                        maxLength: _maximumDescriptionLength,
                        showCounter: true,
                        textCapitalization: TextCapitalization.sentences,
                      ),

                      // ======================================================
                      // SCHEDULE
                      // ======================================================
                      if (_isScheduled) ...<Widget>[
                        const SizedBox(height: 24),

                        const ServlyCustomerSectionHeader(
                          title: 'Schedule service',
                          subtitle:
                              'Choose the date and time you want the professional to arrive.',
                        ),

                        const SizedBox(height: 13),

                        _ScheduleChoiceCard(
                          icon: Icons.calendar_month_rounded,
                          title: 'Date',
                          value: _formattedDate(context),
                          onTap: _selectScheduledDate,
                        ),

                        const SizedBox(height: 10),

                        _ScheduleChoiceCard(
                          icon: Icons.schedule_rounded,
                          title: 'Time',
                          value: _formattedTime(context),
                          onTap: _selectScheduledTime,
                        ),

                        const SizedBox(height: 12),

                        const ServlyCustomerInfoCard(
                          title: 'Scheduled request',
                          body:
                              'Worker offers are collected after you submit the complete request. Scheduled search stays open for 30 minutes.',
                          icon: Icons.info_outline_rounded,
                        ),
                      ],

                      const SizedBox(height: 25),

                      // ======================================================
                      // LOCATION
                      // ======================================================
                      const ServlyCustomerSectionHeader(
                        title: 'Service location',
                        subtitle:
                            'Use your current GPS location or choose the exact service point on the map. Address details are optional.',
                      ),

                      const SizedBox(height: 13),

                      ServlyGlassSurface(
                        level: location != null
                            ? ServlyGlassLevel.customerLiquid
                            : ServlyGlassLevel.customerCard,
                        radius: ServlyCustomerMetrics.cardRadius,
                        blur: location != null
                            ? ServlyCustomerMetrics.interactiveBlur
                            : ServlyCustomerMetrics.cardBlur,
                        animateBorder: false,
                        padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.customerPrimary.withValues(
                                  alpha: 0.08,
                                ),
                              ),
                              child: Center(
                                child: _locationController.isLoading
                                    ? const ServlyProcessingPulse(
                                        icon: Icons.my_location_rounded,
                                        color: AppColors.customerPrimary,
                                        size: 24,
                                      )
                                    : Icon(
                                        location != null
                                            ? (_locationSelectedOnMap
                                                  ? Icons.pin_drop_rounded
                                                  : Icons.my_location_rounded)
                                            : Icons.location_off_outlined,
                                        size: 20,
                                        color: AppColors.customerPrimary,
                                      ),
                              ),
                            ),

                            const SizedBox(width: 11),

                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    _locationController.isLoading
                                        ? 'Detecting your location'
                                        : location != null
                                        ? (_locationSelectedOnMap
                                              ? 'Selected location'
                                              : 'Current location detected')
                                        : 'Location unavailable',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: AppColors.customerTextPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 2),

                                  Text(
                                    _locationController.isLoading
                                        ? 'Getting your current GPS position...'
                                        : location?.detectedAddress ??
                                              'Enable location services and retry.',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppColors.customerTextSecondary,
                                      fontSize: 10.5,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            IconButton(
                              onPressed: locationBusy ? null : _detectLocation,
                              icon: const Icon(Icons.refresh_rounded),
                              color: AppColors.customerPrimary,
                              tooltip: 'Use current location',
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      ServlyCustomerSecondaryButton(
                        label: _locationSelectedOnMap
                            ? 'Change location on map'
                            : 'Choose location on map',
                        icon: Icons.map_outlined,
                        enabled: !_bookingController.isCreating,
                        onPressed: _chooseLocationOnMap,
                      ),

                      const SizedBox(height: 12),

                      ServlyCustomerGlassField(
                        controller: _addressController,
                        label: 'Complete address (optional)',
                        hintText: 'House 24, Street 6, Floor 2',
                        maxLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                      ),

                      const SizedBox(height: 10),

                      ServlyCustomerGlassField(
                        controller: _landmarkController,
                        label: 'Landmark (optional)',
                        hintText: 'Near market, mosque or school',
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (location != null && !locationBusy) {
                            _createBooking();
                          }
                        },
                      ),

                      const SizedBox(height: 25),

                      // ======================================================
                      // PHOTOS
                      // ======================================================
                      if (!widget.draft.isCook) ...<Widget>[
                        BookingPhotoPicker(
                          photos: _photos,
                          maximumPhotos: _maximumPhotos,
                          onAddPressed: _showPhotoSourceSheet,
                          onRemovePressed: _removePhoto,
                        ),

                        if (_isPickingPhoto) ...<Widget>[
                          const SizedBox(height: 14),

                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              minHeight: 4,
                              color: AppColors.customerPrimary,
                              backgroundColor: AppColors.customerGlassBlue,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),

              // ==============================================================
              // BOTTOM BUTTON
              // ==============================================================
              ServlyCustomerBottomAction(
                child: ServlyCustomerPrimaryButton(
                  label: _isUploadingPhotos
                      ? 'Uploading photos...'
                      : _isScheduled
                      ? 'Send Request'
                      : 'Find Workers',
                  icon: _isScheduled
                      ? Icons.send_rounded
                      : Icons.search_rounded,
                  enabled:
                      !_isPickingPhoto &&
                      !_isUploadingPhotos &&
                      !_bookingController.isCreating &&
                      !_locationController.isLoading &&
                      _locationController.location != null,
                  loading: _bookingController.isCreating,
                  onPressed: _createBooking,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// ============================================================================
class _DriverPricingSelector extends StatelessWidget {
  const _DriverPricingSelector({
    required this.tripType,
    required this.vehicleType,
    required this.transmission,
    required this.durationHours,
    required this.drivingDays,
    required this.offer,
    required this.onTripTypeChanged,
    required this.onVehicleTypeChanged,
    required this.onTransmissionChanged,
    required this.onDurationChanged,
    required this.onDrivingDaysChanged,
    required this.onOfferChanged,
  });

  final String tripType;
  final String vehicleType;
  final String transmission;
  final int durationHours;
  final int drivingDays;
  final int offer;
  final ValueChanged<String> onTripTypeChanged;
  final ValueChanged<String> onVehicleTypeChanged;
  final ValueChanged<String> onTransmissionChanged;
  final ValueChanged<int> onDurationChanged;
  final ValueChanged<int> onDrivingDaysChanged;
  final ValueChanged<int> onOfferChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final minimum = DriverPricingRules.minimumOffer(
      tripType: tripType,
      durationHours: durationHours,
      drivingDays: drivingDays,
    );

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const ServlyCustomerIconTile(
                icon: Icons.drive_eta_rounded,
                size: 42,
                iconSize: 21,
                radius: 14,
                selected: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Driver booking',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'You provide the vehicle. Choose the duty details and your whole-duty offer.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 11.3,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Trip type',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: _DriverBookingChoice(
                  label: 'Local',
                  icon: Icons.location_city_rounded,
                  selected: tripType == 'local',
                  onTap: () => onTripTypeChanged('local'),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _DriverBookingChoice(
                  label: 'Intercity',
                  icon: Icons.route_rounded,
                  selected: tripType == 'intercity',
                  onTap: () => onTripTypeChanged('intercity'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _DriverBookingDropdown<String>(
                  value: vehicleType,
                  icon: Icons.directions_car_outlined,
                  values: DriverPricingRules.vehicleTypes,
                  text: (value) => switch (value) {
                    'suv' => 'SUV / 4x4',
                    'hatchback' => 'Hatchback',
                    'van' => 'Van',
                    'other' => 'Other',
                    _ => 'Sedan',
                  },
                  onChanged: onVehicleTypeChanged,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _DriverBookingDropdown<String>(
                  value: transmission,
                  icon: Icons.settings_suggest_outlined,
                  values: DriverPricingRules.transmissions,
                  text: (value) => value == 'manual' ? 'Manual' : 'Automatic',
                  onChanged: onTransmissionChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          if (tripType == 'local') ...<Widget>[
            Text(
              'Estimated duty',
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: DriverPricingRules.localDurationOptions.map((hours) {
                return _DriverBookingChoice(
                  label: 'Up to $hours h',
                  selected: durationHours == hours,
                  compact: true,
                  onTap: () => onDurationChanged(hours),
                );
              }).toList(),
            ),
          ] else ...<Widget>[
            Text(
              'Driving days',
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            _DriverBookingStepper(
              value: drivingDays,
              label: drivingDays == 1 ? 'driving day' : 'driving days',
              canDecrease: drivingDays > 1,
              onDecrease: () => onDrivingDaysChanged(drivingDays - 1),
              onIncrease: () => onDrivingDaysChanged(drivingDays + 1),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Your starting offer',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ServlyCustomerStatusPill(
                label: 'Min ${DriverPriceFormatter.amount(minimum)}',
                icon: Icons.shield_outlined,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              _PricingStepButton(
                icon: Icons.remove_rounded,
                enabled: offer > minimum,
                onPressed: () => onOfferChanged(
                  (offer - DriverPricingRules.suggestedOfferIncrement)
                      .clamp(minimum, offer)
                      .toInt(),
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      DriverPriceFormatter.amount(offer),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Rs ${DriverPricingRules.suggestedOfferIncrement} steps',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              _PricingStepButton(
                icon: Icons.add_rounded,
                enabled: true,
                onPressed: () => onOfferChanged(
                  offer + DriverPricingRules.suggestedOfferIncrement,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            tripType == 'intercity'
                ? 'Intercity minimum is Rs 3,000 per driving day. You pay fuel, tolls and parking. When required, reasonable Driver accommodation, meals, and one-way return transport are also your responsibility.'
                : 'The Driver can accept this whole-duty offer or counter higher. Local Driver pricing is based on duty time, not distance.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 11.5,
              height: 1.42,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverBookingChoice extends StatelessWidget {
  const _DriverBookingChoice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: selected
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: compact
          ? ServlyCustomerMetrics.pillRadius
          : ServlyCustomerMetrics.cardRadius,
      blur: selected
          ? ServlyCustomerMetrics.interactiveBlur
          : ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 11,
        vertical: compact ? 8 : 10,
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(
              icon,
              size: compact ? 14 : 17,
              color: selected
                  ? AppColors.customerPrimary
                  : AppColors.customerTextSecondary,
            ),
            const SizedBox(width: 5),
          ],
          if (selected) ...<Widget>[
            const Icon(
              Icons.check_rounded,
              size: 13,
              color: AppColors.customerPrimary,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected
                    ? AppColors.customerPrimary
                    : AppColors.customerTextPrimary,
                fontSize: compact ? 10.5 : 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverBookingDropdown<T> extends StatelessWidget {
  const _DriverBookingDropdown({
    required this.value,
    required this.icon,
    required this.values,
    required this.text,
    required this.onChanged,
  });

  final T value;
  final IconData icon;
  final List<T> values;
  final String Function(T value) text;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(10, 8, 7, 8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 17, color: AppColors.customerPrimary),
          const SizedBox(width: 7),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                borderRadius: BorderRadius.circular(
                  ServlyCustomerMetrics.cardRadius,
                ),
                icon: const Icon(
                  Icons.expand_more_rounded,
                  color: AppColors.customerPrimary,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                items: values
                    .map(
                      (item) => DropdownMenuItem<T>(
                        value: item,
                        child: Text(
                          text(item),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (next) {
                  if (next != null) onChanged(next);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverBookingStepper extends StatelessWidget {
  const _DriverBookingStepper({
    required this.value,
    required this.label,
    required this.canDecrease,
    required this.onDecrease,
    required this.onIncrease,
  });

  final int value;
  final String label;
  final bool canDecrease;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      child: Row(
        children: <Widget>[
          _PricingStepButton(
            icon: Icons.remove_rounded,
            enabled: canDecrease,
            onPressed: onDecrease,
          ),
          Expanded(
            child: Column(
              children: <Widget>[
                Text(
                  '$value',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _PricingStepButton(
            icon: Icons.add_rounded,
            enabled: true,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _CookMealPricingSelector extends StatelessWidget {
  const _CookMealPricingSelector({
    required this.peopleCount,
    required this.offer,
    required this.onPeopleChanged,
    required this.onOfferChanged,
  });

  final int peopleCount;
  final int offer;
  final ValueChanged<int> onPeopleChanged;
  final ValueChanged<int> onOfferChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const ServlyCustomerIconTile(
                icon: Icons.soup_kitchen_rounded,
                size: ServlyCustomerMetrics.compactIconTile,
                iconSize: 20,
                radius: 14,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Complete meal offer',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'You provide all ingredients and normal kitchen equipment. The cook provides labor and cooking skill.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 12,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Text(
            'People',
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              _PricingStepButton(
                icon: Icons.remove_rounded,
                enabled: peopleCount > 1,
                onPressed: () => onPeopleChanged(peopleCount - 1),
              ),
              SizedBox(
                width: 104,
                child: Column(
                  children: <Widget>[
                    Text(
                      '$peopleCount',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      peopleCount == 1 ? 'person' : 'people',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              _PricingStepButton(
                icon: Icons.add_rounded,
                enabled: true,
                onPressed: () => onPeopleChanged(peopleCount + 1),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Starting offer',
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: <Widget>[
              _PricingStepButton(
                icon: Icons.remove_rounded,
                enabled: offer > CookPricingRules.minimumMealOffer,
                onPressed: () => onOfferChanged(
                  (offer - CookPricingRules.suggestedOfferIncrement)
                      .clamp(CookPricingRules.minimumMealOffer, offer)
                      .toInt(),
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      CookPriceFormatter.amount(offer),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Minimum Rs 1,000 for the whole meal',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              _PricingStepButton(
                icon: Icons.add_rounded,
                enabled: true,
                onPressed: () => onOfferChanged(
                  offer + CookPricingRules.suggestedOfferIncrement,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            'Cooks can accept this amount or counter higher after seeing the number of people and your complete meal description.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 12,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _TradePricingSelector extends StatelessWidget {
  const _TradePricingSelector({
    required this.requestType,
    required this.offer,
    required this.onRequestTypeChanged,
    required this.onOfferChanged,
  });

  final TradeRequestType requestType;
  final int offer;
  final ValueChanged<TradeRequestType> onRequestTypeChanged;
  final ValueChanged<int> onOfferChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inspectionFirst = requestType == TradeRequestType.inspection;
    final minimum = inspectionFirst
        ? TradeNegotiationRules.minimumInspectionOffer
        : TradeNegotiationRules.minimumCustomerOffer;
    final maximum = inspectionFirst
        ? TradeNegotiationRules.maximumInspectionOffer
        : TradeNegotiationRules.maximumCustomerOffer;
    final increment = inspectionFirst
        ? TradeNegotiationRules.inspectionOfferIncrement
        : TradeNegotiationRules.normalOfferIncrement;
    final canDecrease = offer > minimum;
    final canIncrease = offer < maximum;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ServlyCustomerSectionHeader(title: 'How do you want to hire?'),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: _TradeHireTypeCard(
                selected: !inspectionFirst,
                icon: Icons.handyman_outlined,
                title: 'Service / Repair',
                subtitle: 'Start with a repair offer.',
                onTap: () => onRequestTypeChanged(TradeRequestType.repair),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: _TradeHireTypeCard(
                selected: inspectionFirst,
                icon: Icons.manage_search_rounded,
                title: 'Inspection First',
                subtitle: 'Diagnose first, then quote repair if needed.',
                onTap: () => onRequestTypeChanged(TradeRequestType.inspection),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyCustomerMetrics.optionRadius,
          blur: ServlyCustomerMetrics.interactiveBlur,
          animateBorder: false,
          padding: const EdgeInsets.fromLTRB(15, 14, 15, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ServlyCustomerIconTile(
                    icon: inspectionFirst
                        ? Icons.search_rounded
                        : Icons.local_offer_outlined,
                    selected: true,
                    size: 44,
                    iconSize: 21,
                    radius: 15,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          inspectionFirst
                              ? 'Inspection offer'
                              : 'Starting offer',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppColors.customerTextPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          inspectionFirst
                              ? 'This pays for diagnosis. After inspection, the worker can finish the job or send a repair quote.'
                              : 'This is your starting offer, not necessarily the final service price.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.customerTextSecondary,
                            fontSize: 11.5,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ServlyCustomerStatusPill(
                    label: inspectionFirst ? 'Inspection' : 'Repair',
                    icon: inspectionFirst
                        ? Icons.manage_search_rounded
                        : Icons.handyman_outlined,
                    emphasized: true,
                  ),
                ],
              ),
              const SizedBox(height: 15),
              Row(
                children: <Widget>[
                  _PricingStepButton(
                    icon: Icons.remove_rounded,
                    enabled: canDecrease,
                    onPressed: () => onOfferChanged(offer - increment),
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        Text(
                          TradePriceFormatter.amount(offer),
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppColors.customerPrimary,
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ServlyCustomerStatusPill(
                          label: inspectionFirst
                              ? 'Rs 350–1,500 · Rs 50 steps'
                              : 'Rs 500–10,000 · Rs 100 steps',
                          icon: Icons.tune_rounded,
                        ),
                      ],
                    ),
                  ),
                  _PricingStepButton(
                    icon: Icons.add_rounded,
                    enabled: canIncrease,
                    onPressed: () => onOfferChanged(offer + increment),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Text(
                inspectionFirst
                    ? 'After Inspection Completed, the worker chooses Send Repair Quote or Finish Inspection. The 30-minute negotiation starts only after a repair quote is sent.'
                    : 'Workers can accept your offer, counter higher, or request inspection if diagnosis is needed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10.5,
                  height: 1.42,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TradeHireTypeCard extends StatelessWidget {
  const _TradeHireTypeCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedScale(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      scale: selected ? 1.008 : 1,
      child: SizedBox(
        height: 136,
        child: ServlyGlassSurface(
          level: selected
              ? ServlyGlassLevel.customerLiquid
              : ServlyGlassLevel.customerCard,
          radius: ServlyCustomerMetrics.compactCardRadius,
          blur: selected
              ? ServlyCustomerMetrics.interactiveBlur
              : ServlyCustomerMetrics.cardBlur,
          animateBorder: false,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  ServlyCustomerIconTile(
                    icon: icon,
                    selected: selected,
                    size: 38,
                    iconSize: 18,
                    radius: 13,
                  ),
                  const Spacer(),
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: selected
                        ? AppColors.customerPrimary
                        : AppColors.customerTextMuted,
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.3,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CleaningPricingSelector extends StatelessWidget {
  const _CleaningPricingSelector({
    required this.durationHours,
    required this.hourlyRate,
    required this.onDurationChanged,
    required this.onHourlyRateChanged,
  });

  final int durationHours;
  final int hourlyRate;
  final ValueChanged<int> onDurationChanged;
  final ValueChanged<int> onHourlyRateChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = CleaningPricingRules.customerTotal(
      durationHours: durationHours,
      hourlyRate: hourlyRate,
    );
    final canDecrease = hourlyRate > CleaningPricingRules.minimumHourlyRate;
    final canIncrease = hourlyRate < CleaningPricingRules.maximumHourlyRate;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 25,
      blur: 24,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.customerPrimary.withValues(alpha: 0.08),
                ),
                child: const Icon(
                  Icons.cleaning_services_outlined,
                  size: 20,
                  color: AppColors.customerPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Cleaning price',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Choose the duration and your hourly offer.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Duration',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: CleaningPricingRules.supportedDurationHours.map((hours) {
              final selected = hours == durationHours;
              return GestureDetector(
                onTap: () => onDurationChanged(hours),
                child: AnimatedContainer(
                  duration: AppAnimations.fast,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: selected
                        ? AppColors.customerPrimary.withValues(alpha: 0.11)
                        : Colors.white.withValues(alpha: 0.42),
                    border: Border.all(
                      color: selected
                          ? AppColors.customerPrimary.withValues(alpha: 0.28)
                          : Colors.white.withValues(alpha: 0.68),
                    ),
                  ),
                  child: Text(
                    '$hours ${hours == 1 ? 'hour' : 'hours'}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected
                          ? AppColors.customerPrimary
                          : AppColors.customerTextPrimary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text(
            'Your hourly offer',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _PricingStepButton(
                icon: Icons.remove_rounded,
                enabled: canDecrease,
                onPressed: () => onHourlyRateChanged(
                  hourlyRate - CleaningPricingRules.priceIncrement,
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      CleaningPriceFormatter.hourly(hourlyRate),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Rs 50 increments',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
              _PricingStepButton(
                icon: Icons.add_rounded,
                enabled: canIncrease,
                onPressed: () => onHourlyRateChanged(
                  hourlyRate + CleaningPricingRules.priceIncrement,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            height: 1,
            color: AppColors.customerCyan.withValues(alpha: 0.13),
          ),
          const SizedBox(height: 13),
          Row(
            children: <Widget>[
              Expanded(
                child: _PricingMetric(
                  label: 'Hourly rate',
                  value: CleaningPriceFormatter.amount(hourlyRate),
                ),
              ),
              Expanded(
                child: _PricingMetric(
                  label: 'Duration',
                  value:
                      '$durationHours ${durationHours == 1 ? 'hour' : 'hours'}',
                ),
              ),
              Expanded(
                child: _PricingMetric(
                  label: 'Estimated total',
                  value: CleaningPriceFormatter.amount(total),
                  emphasized: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PricingStepButton extends StatelessWidget {
  const _PricingStepButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: enabled ? 1 : 0.38,
      child: SizedBox(
        width: 43,
        height: 43,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 15,
          blur: 14,
          padding: EdgeInsets.zero,
          onTap: enabled ? onPressed : null,
          child: Center(
            child: Icon(icon, size: 20, color: AppColors.customerPrimary),
          ),
        ),
      ),
    );
  }
}

class _PricingMetric extends StatelessWidget {
  const _PricingMetric({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.customerTextMuted,
            fontSize: 8.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          style: theme.textTheme.labelMedium?.copyWith(
            color: emphasized
                ? AppColors.customerPrimary
                : AppColors.customerTextPrimary,
            fontSize: 10.5,
            height: 1.2,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

// BOOKING SUMMARY
// ============================================================================

class _BookingSummary extends StatelessWidget {
  const _BookingSummary({required this.draft});

  final BookingDraft draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bool instant = draft.bookingType == BookingType.instant;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 25,
      blur: 25,
      padding: const EdgeInsets.fromLTRB(13, 12, 15, 12),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 66,
            height: 66,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 13,
              animateBorder: false,
              child: Center(
                child: Image.asset(
                  AppAssets.serviceForId(draft.category.id),
                  width: 55,
                  height: 55,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  draft.category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                  ),
                ),

                const SizedBox(height: 6),

                ServlyCustomerStatusPill(
                  label: draft.bookingType.title,
                  icon: instant
                      ? Icons.bolt_rounded
                      : Icons.calendar_month_rounded,
                ),
              ],
            ),
          ),

          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.customerPrimary,
            size: 25,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DESCRIPTION FIELD
// ============================================================================

class _ScheduleChoiceCard extends StatelessWidget {
  const _ScheduleChoiceCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 15, 14, 15),
        child: Row(
          children: <Widget>[
            ServlyCustomerIconTile(
              icon: icon,
              size: ServlyCustomerMetrics.compactIconTile,
              iconSize: 20,
              radius: 14,
            ),
            const SizedBox(width: ServlyCustomerMetrics.relatedGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.customerPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// OPTIONAL / REQUIRED BADGE
// ============================================================================

// ============================================================================
// PHOTO SOURCE OPTION
// ============================================================================

class _PhotoSourceOption extends StatelessWidget {
  const _PhotoSourceOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 15,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      child: Row(
        children: <Widget>[
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: Icon(icon, color: AppColors.customerPrimary, size: 21),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),

          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.customerPrimary,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// BOTTOM CONTINUE BUTTON
// ============================================================================
