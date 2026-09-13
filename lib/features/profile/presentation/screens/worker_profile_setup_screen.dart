import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/domain/entities/user_address.dart';
import '../../../auth/domain/entities/worker_service_profile.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/worker_document_storage_service.dart';
import '../widgets/profile_photo_picker.dart';

class WorkerProfileSetupScreen extends StatefulWidget {
  const WorkerProfileSetupScreen({super.key});

  @override
  State<WorkerProfileSetupScreen> createState() =>
      _WorkerProfileSetupScreenState();
}

class _WorkerProfileSetupScreenState extends State<WorkerProfileSetupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _houseController = TextEditingController();
  final TextEditingController _buildingController = TextEditingController();
  final TextEditingController _streetController = TextEditingController();
  final TextEditingController _townSectorController = TextEditingController();
  final TextEditingController _areaController = TextEditingController();
  final TextEditingController _landmarkController = TextEditingController();
  String _drivingLicenseCategory = 'car_ltv';
  DateTime? _drivingLicenseExpiry;

  final Map<String, TextEditingController> _serviceYearsControllers =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _serviceQualificationControllers =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _serviceDescriptionControllers =
      <String, TextEditingController>{};
  final Map<String, Set<String>> _serviceWorkTypes = <String, Set<String>>{};
  final Map<String, Set<String>> _serviceCuisineTypes = <String, Set<String>>{};
  final Map<String, bool?> _serviceBooleanAnswers = <String, bool?>{};

  final ImagePicker _imagePicker = ImagePicker();

  late final AuthController _authController;
  late final WorkerDocumentStorageService _storageService;

  XFile? _profilePhoto;
  XFile? _cnicImage;
  XFile? _selfieImage;
  XFile? _drivingLicenseImage;

  String? _selectedCity;
  final Set<String> _selectedServices = <String>{};

  bool _isSaving = false;
  bool _isLeaving = false;

  static const List<String> _supportedCities = <String>[
    'Islamabad',
    'Rawalpindi',
  ];

  static const List<_WorkerServiceDefinition>
  _serviceDefinitions = <_WorkerServiceDefinition>[
    _WorkerServiceDefinition(
      id: WorkerServiceIds.electrician,
      label: 'Electrician',
      icon: Icons.electrical_services_rounded,
      experienceTitle: 'Electrician Experience',
      workQuestion: 'Electrical work you can perform',
      workOptions: <_WorkerOption>[
        _WorkerOption('fault_diagnosis', 'Electrical fault diagnosis'),
        _WorkerOption('wiring_rewiring', 'Wiring / rewiring'),
        _WorkerOption('switches_sockets', 'Switches & sockets'),
        _WorkerOption('lights_fans', 'Lights & fans'),
        _WorkerOption('breaker_db', 'Breaker / DB work'),
        _WorkerOption('ups_inverter', 'UPS / inverter related work'),
      ],
      booleanField: 'hasOwnTools',
      booleanQuestion: 'Do you have your own basic electrical tools?',
      qualificationLabel: 'Qualification / Certification — Optional',
      descriptionHint:
          'Describe your electrical experience, specialization, or certifications...',
    ),
    _WorkerServiceDefinition(
      id: WorkerServiceIds.plumber,
      label: 'Plumber',
      icon: Icons.plumbing_rounded,
      experienceTitle: 'Plumbing Experience',
      workQuestion: 'Plumbing work you can perform',
      workOptions: <_WorkerOption>[
        _WorkerOption('leaks_taps', 'Leaks & taps'),
        _WorkerOption('pipes', 'Pipe repair / installation'),
        _WorkerOption('sanitary_fittings', 'Sanitary fittings'),
        _WorkerOption('drain_blockage', 'Drain blockage'),
        _WorkerOption('tank_pump', 'Water tank / pump work'),
      ],
      booleanField: 'hasOwnTools',
      booleanQuestion: 'Do you have your own basic plumbing tools?',
      qualificationLabel: 'Training / Certification — Optional',
      descriptionHint:
          'Describe your plumbing experience, specialization, or training...',
    ),
    _WorkerServiceDefinition(
      id: WorkerServiceIds.cleaner,
      label: 'Cleaner',
      icon: Icons.cleaning_services_rounded,
      experienceTitle: 'Cleaning Experience',
      workQuestion: 'Cleaning work you provide',
      workOptions: <_WorkerOption>[
        _WorkerOption('regular_home', 'Regular home cleaning'),
        _WorkerOption('deep_cleaning', 'Deep cleaning'),
        _WorkerOption('kitchen', 'Kitchen cleaning'),
        _WorkerOption('bathroom', 'Bathroom cleaning'),
        _WorkerOption('move_in_out', 'Move-in / move-out cleaning'),
      ],
      booleanField: 'canBringSupplies',
      booleanQuestion: 'Can you bring cleaning tools/supplies when required?',
      descriptionHint:
          'Describe your cleaning experience, preferred work, or special skills...',
    ),
    _WorkerServiceDefinition(
      id: WorkerServiceIds.cook,
      label: 'Cook',
      icon: Icons.soup_kitchen_rounded,
      experienceTitle: 'Cooking Experience',
      workQuestion: 'Cooking services you provide',
      workOptions: <_WorkerOption>[
        _WorkerOption('one_time_meal', 'One-time meal preparation'),
        _WorkerOption('regular_daily', 'Regular / daily cooking'),
      ],
      cuisineQuestion: 'Cuisines / cooking skills',
      cuisineOptions: <_WorkerOption>[
        _WorkerOption('pakistani', 'Pakistani'),
        _WorkerOption('continental', 'Continental'),
        _WorkerOption('chinese', 'Chinese'),
        _WorkerOption('baking', 'Baking'),
        _WorkerOption('other', 'Other'),
      ],
      descriptionHint:
          'Mention specialties such as biryani, BBQ, traditional meals, baking, etc...',
    ),
    _WorkerServiceDefinition(
      id: WorkerServiceIds.driver,
      label: 'Driver',
      icon: Icons.drive_eta_rounded,
      experienceTitle: 'Driving Experience',
      workQuestion: 'Driving work and vehicles you can handle',
      workOptions: <_WorkerOption>[
        _WorkerOption('local', 'Local city driving'),
        _WorkerOption('intercity', 'Intercity driving'),
        _WorkerOption('motorway', 'Motorway driving'),
        _WorkerOption('night', 'Night driving'),
        _WorkerOption('manual', 'Manual transmission'),
        _WorkerOption('automatic', 'Automatic transmission'),
        _WorkerOption('sedan', 'Sedan'),
        _WorkerOption('hatchback', 'Hatchback'),
        _WorkerOption('suv', 'SUV / 4x4'),
        _WorkerOption('van', 'Van'),
      ],
      qualificationLabel: 'Driving Training / Certification — Optional',
      descriptionHint:
          'Describe household, office, local, intercity, motorway, or professional driving experience...',
    ),
  ];

  static _WorkerServiceDefinition _definitionFor(String serviceId) {
    return _serviceDefinitions.firstWhere(
      (definition) => definition.id == serviceId,
    );
  }

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();
    _storageService = WorkerDocumentStorageService();
    _authController.addListener(_onControllerChanged);

    final user = _authController.currentUser;
    _nameController.text = user?.fullName ?? '';

    final address = user?.permanentAddress;
    if (address != null) {
      _houseController.text = address.houseNumber;
      _buildingController.text = address.buildingName ?? '';
      _streetController.text = address.street;
      _townSectorController.text = address.townSector;
      _areaController.text = address.area ?? '';
      _landmarkController.text = address.landmark ?? '';
      if (_supportedCities.contains(address.city)) {
        _selectedCity = address.city;
      }
    }

    for (final rawService in user?.servicesProvided ?? const <String>[]) {
      final serviceId = WorkerServiceIds.normalize(rawService);
      if (serviceId != null) {
        _selectedServices.add(serviceId);
      }
    }

    for (final serviceId in _selectedServices) {
      final existing = user?.serviceProfiles[serviceId];
      _ensureServiceState(
        serviceId,
        profile: existing,
        legacyYears: user?.yearsExperience ?? 0,
        legacyDescription: user?.experienceDescription,
      );
    }
  }

  @override
  void dispose() {
    _authController.removeListener(_onControllerChanged);

    _nameController.dispose();
    _houseController.dispose();
    _buildingController.dispose();
    _streetController.dispose();
    _townSectorController.dispose();
    _areaController.dispose();
    _landmarkController.dispose();

    for (final controller in _serviceYearsControllers.values) {
      controller.dispose();
    }
    for (final controller in _serviceQualificationControllers.values) {
      controller.dispose();
    }
    for (final controller in _serviceDescriptionControllers.values) {
      controller.dispose();
    }

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _ensureServiceState(
    String serviceId, {
    WorkerServiceProfile? profile,
    int legacyYears = 0,
    String? legacyDescription,
  }) {
    _serviceYearsControllers.putIfAbsent(
      serviceId,
      () => TextEditingController(
        text: (profile?.yearsExperience ?? legacyYears) > 0
            ? (profile?.yearsExperience ?? legacyYears).toString()
            : '',
      ),
    );
    _serviceQualificationControllers.putIfAbsent(
      serviceId,
      () => TextEditingController(text: profile?.qualification ?? ''),
    );
    _serviceDescriptionControllers.putIfAbsent(
      serviceId,
      () => TextEditingController(
        text: profile?.description ?? legacyDescription ?? '',
      ),
    );
    _serviceWorkTypes.putIfAbsent(
      serviceId,
      () => <String>{...?profile?.workTypes},
    );
    _serviceCuisineTypes.putIfAbsent(
      serviceId,
      () => <String>{...?profile?.cuisineTypes},
    );

    final definition = _definitionFor(serviceId);
    if (definition.booleanField != null) {
      _serviceBooleanAnswers.putIfAbsent(
        serviceId,
        () => switch (definition.booleanField) {
          'hasOwnTools' => profile?.hasOwnTools,
          'canBringSupplies' => profile?.canBringSupplies,
          _ => null,
        },
      );
    }
  }

  void _toggleService(String serviceId, bool selected) {
    if (_isSaving || _isLeaving) {
      return;
    }

    setState(() {
      if (selected) {
        _selectedServices.add(serviceId);
        _ensureServiceState(serviceId);
      } else {
        _selectedServices.remove(serviceId);
      }
    });
  }

  Future<void> _pickImage(
    ImageSource source,
    void Function(XFile file) onPicked,
  ) async {
    if (_isSaving || _isLeaving) {
      return;
    }

    try {
      final image = await _imagePicker.pickImage(
        source: source,
        imageQuality: 70,
        maxWidth: 900,
        maxHeight: 900,
      );

      if (image == null || !mounted) {
        return;
      }

      setState(() {
        onPicked(image);
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to access camera or gallery.');
      }
    }
  }

  Future<void> _pickDrivingLicenseExpiry() async {
    if (_isSaving || _isLeaving) return;
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _drivingLicenseExpiry ?? now.add(const Duration(days: 365)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10, 12, 31),
    );
    if (selected != null && mounted) {
      setState(() => _drivingLicenseExpiry = selected);
    }
  }

  Future<void> _handleBack() async {
    if (_isSaving || _isLeaving) {
      return;
    }

    FocusScope.of(context).unfocus();

    final user = _authController.currentUser;
    final existingProfile = user?.workerProfileComplete == true;

    if (existingProfile) {
      final popped = await Navigator.maybePop(context);
      if (!popped && mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.worker,
          (route) => false,
        );
      }
      return;
    }

    setState(() {
      _isLeaving = true;
    });

    final success = await _authController.updateMode('customer');

    if (!mounted) {
      return;
    }

    if (!success) {
      setState(() {
        _isLeaving = false;
      });
      _showMessage(
        _authController.errorMessage ??
            'Unable to return to Customer mode. Please try again.',
      );
      return;
    }

    final refreshedUser = _authController.currentUser;
    final destination = refreshedUser?.isProfileComplete == true
        ? AppRoutes.customer
        : AppRoutes.customerProfileSetup;

    Navigator.pushNamedAndRemoveUntil(context, destination, (route) => false);
  }

  String? _validateYears(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter years of experience';
    }
    final years = int.tryParse(value.trim());
    if (years == null || years < 0 || years > 60) {
      return 'Enter valid experience';
    }
    return null;
  }

  String? _validateServiceDetails() {
    if (_selectedServices.isEmpty) {
      return 'Please select at least one service provided.';
    }

    for (final serviceId in _selectedServices) {
      final definition = _definitionFor(serviceId);
      final workTypes = _serviceWorkTypes[serviceId] ?? const <String>{};
      if (workTypes.isEmpty) {
        return 'Select at least one ${definition.label.toLowerCase()} skill or work type.';
      }
      if (definition.cuisineOptions.isNotEmpty &&
          (_serviceCuisineTypes[serviceId]?.isEmpty ?? true)) {
        return 'Select at least one cuisine or cooking skill.';
      }
      if (definition.booleanField != null &&
          _serviceBooleanAnswers[serviceId] == null) {
        return 'Please answer the ${definition.label.toLowerCase()} equipment/capability question.';
      }
    }

    return null;
  }

  Map<String, WorkerServiceProfile> _buildServiceProfiles() {
    return <String, WorkerServiceProfile>{
      for (final serviceId in _selectedServices)
        serviceId: WorkerServiceProfile(
          yearsExperience: int.parse(
            _serviceYearsControllers[serviceId]!.text.trim(),
          ),
          workTypes: (_serviceWorkTypes[serviceId] ?? const <String>{}).toList()
            ..sort(),
          cuisineTypes:
              (_serviceCuisineTypes[serviceId] ?? const <String>{}).toList()
                ..sort(),
          hasOwnTools: _definitionFor(serviceId).booleanField == 'hasOwnTools'
              ? _serviceBooleanAnswers[serviceId]
              : null,
          canBringSupplies:
              _definitionFor(serviceId).booleanField == 'canBringSupplies'
              ? _serviceBooleanAnswers[serviceId]
              : null,
          qualification: _optionalValue(
            _serviceQualificationControllers[serviceId]?.text ?? '',
          ),
          description: _optionalValue(
            _serviceDescriptionControllers[serviceId]?.text ?? '',
          ),
        ),
    };
  }

  Future<void> _saveWorkerProfile() async {
    if (_isSaving || _isLeaving) {
      return;
    }

    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    final detailError = _validateServiceDetails();
    if (detailError != null) {
      _showMessage(detailError);
      return;
    }

    final currentUser = _authController.currentUser;
    if (currentUser == null || currentUser.uid.trim().isEmpty) {
      _showMessage('Worker account could not be identified.');
      return;
    }

    final existingPhotoUrl = currentUser.profilePhotoUrl?.trim() ?? '';
    if (_profilePhoto == null && existingPhotoUrl.isEmpty) {
      _showMessage('Please add your professional profile photo.');
      return;
    }

    if (_cnicImage == null) {
      _showMessage('Please upload your CNIC image.');
      return;
    }

    if (_selfieImage == null) {
      _showMessage('Please take your verification selfie.');
      return;
    }

    final isDriver = _selectedServices.contains(WorkerServiceIds.driver);
    if (isDriver && _drivingLicenseImage == null) {
      _showMessage('Please upload your driving licence image.');
      return;
    }
    if (isDriver && _drivingLicenseExpiry == null) {
      _showMessage('Please select your driving licence expiry date.');
      return;
    }
    if (isDriver && !_drivingLicenseExpiry!.isAfter(DateTime.now())) {
      _showMessage('Your driving licence must not be expired.');
      return;
    }

    final city = _selectedCity;
    if (city == null || city.trim().isEmpty) {
      _showMessage('Please select your city.');
      return;
    }

    final serviceProfiles = _buildServiceProfiles();
    final legacyYears = serviceProfiles.values
        .map((profile) => profile.yearsExperience)
        .fold<int>(0, (highest, value) => value > highest ? value : highest);

    final permanentAddress = UserAddress(
      houseNumber: _houseController.text.trim(),
      buildingName: _optionalValue(_buildingController.text),
      street: _streetController.text.trim(),
      townSector: _townSectorController.text.trim(),
      area: _optionalValue(_areaController.text),
      city: city.trim(),
      landmark: _optionalValue(_landmarkController.text),
    );

    setState(() {
      _isSaving = true;
    });

    try {
      final profilePhotoUrl = _profilePhoto == null
          ? existingPhotoUrl
          : await _storageService.uploadProfilePhoto(
              workerId: currentUser.uid,
              filePath: _profilePhoto!.path,
            );

      final cnicStoragePath = await _storageService.uploadCnicImage(
        workerId: currentUser.uid,
        filePath: _cnicImage!.path,
      );
      final selfieStoragePath = await _storageService.uploadSelfie(
        workerId: currentUser.uid,
        filePath: _selfieImage!.path,
      );
      final drivingLicenseStoragePath = isDriver
          ? await _storageService.uploadDrivingLicense(
              workerId: currentUser.uid,
              filePath: _drivingLicenseImage!.path,
            )
          : null;

      final services = _selectedServices.toList()..sort();
      final serviceProfilesMap = WorkerServiceProfile.mapToValue(
        serviceProfiles,
      );

      final firestore = FirebaseFirestore.instance;
      final batch = firestore.batch();

      batch.update(
        firestore.collection('users').doc(currentUser.uid),
        <String, dynamic>{
          'fullName': _nameController.text.trim(),
          'profilePhotoUrl': profilePhotoUrl,
          'permanentAddress': permanentAddress.toMap(),
          'city': city.trim(),
          'servicesProvided': services,
          'serviceProfiles': serviceProfilesMap,
          // Kept temporarily for old offer/profile readers.
          'yearsExperience': legacyYears,
          'experienceDescription': FieldValue.delete(),
          'workerProfileComplete': true,
          'verificationStatus': 'pending',
          'verificationRejectionReason': FieldValue.delete(),
          'verificationReviewedAt': FieldValue.delete(),
          'verificationApprovedAt': FieldValue.delete(),
          'approvedAt': FieldValue.delete(),
          'isProfileComplete': true,
          'verificationSubmittedAt': FieldValue.serverTimestamp(),
          'cnicImageUrl': FieldValue.delete(),
          'selfieImageUrl': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );

      batch.set(
        firestore.collection('worker_verifications').doc(currentUser.uid),
        <String, dynamic>{
          'workerId': currentUser.uid,
          'cnicStoragePath': cnicStoragePath,
          'selfieStoragePath': selfieStoragePath,
          if (isDriver) 'drivingLicenseStoragePath': drivingLicenseStoragePath,
          if (isDriver) 'drivingLicenseCategory': _drivingLicenseCategory,
          if (isDriver)
            'drivingLicenseExpiry': Timestamp.fromDate(_drivingLicenseExpiry!),
          'submittedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );

      batch.set(
        firestore.collection('worker_public_profiles').doc(currentUser.uid),
        <String, dynamic>{
          'workerId': currentUser.uid,
          'fullName': _nameController.text.trim(),
          'profilePhotoUrl': profilePhotoUrl,
          'servicesProvided': services,
          'serviceProfiles': serviceProfilesMap,
          // Backward-compatible aggregate; offers now prefer serviceProfiles.
          'yearsExperience': legacyYears,
          'verificationStatus': 'pending',
          'ratingAverage': currentUser.ratingAverage,
          'ratingTotal': currentUser.ratingTotal,
          'reviewCount': currentUser.reviewCount,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      await batch.commit();

      final refreshed = await _authController.refreshUserProfile();
      if (!mounted) {
        return;
      }
      if (!refreshed) {
        _showMessage(
          _authController.errorMessage ??
              'Profile saved, but account information could not be refreshed.',
        );
        return;
      }

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.worker,
        (route) => false,
      );
    } on WorkerDocumentStorageException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to submit worker verification. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  String? _optionalValue(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Widget _buildServiceProfessionalCard(String serviceId) {
    final definition = _definitionFor(serviceId);
    final workTypes = _serviceWorkTypes[serviceId]!;
    final cuisineTypes = _serviceCuisineTypes[serviceId]!;

    return _SectionCard(
      title: definition.experienceTitle,
      subtitle: 'Complete the professional details for ${definition.label}.',
      icon: definition.icon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextFormField(
            controller: _serviceYearsControllers[serviceId],
            enabled: !_isSaving && !_isLeaving,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            validator: _validateYears,
            decoration: _workerFieldDecoration(
              labelText: 'Years of ${definition.label} Experience',
              hintText: 'e.g. 5',
              prefixIcon: Icons.work_history_outlined,
            ),
          ),
          const SizedBox(height: 16),
          _WorkerQuestionLabel(definition.workQuestion),
          const SizedBox(height: 9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: definition.workOptions.map((option) {
              return _ServiceChip(
                service: option.label,
                selected: workTypes.contains(option.id),
                enabled: !_isSaving && !_isLeaving,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      workTypes.add(option.id);
                    } else {
                      workTypes.remove(option.id);
                    }
                  });
                },
              );
            }).toList(),
          ),
          if (definition.cuisineOptions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _WorkerQuestionLabel(definition.cuisineQuestion!),
            const SizedBox(height: 9),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: definition.cuisineOptions.map((option) {
                return _ServiceChip(
                  service: option.label,
                  selected: cuisineTypes.contains(option.id),
                  enabled: !_isSaving && !_isLeaving,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        cuisineTypes.add(option.id);
                      } else {
                        cuisineTypes.remove(option.id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
          if (definition.booleanField != null) ...<Widget>[
            const SizedBox(height: 16),
            _WorkerQuestionLabel(definition.booleanQuestion!),
            const SizedBox(height: 9),
            _YesNoSelector(
              value: _serviceBooleanAnswers[serviceId],
              enabled: !_isSaving && !_isLeaving,
              onChanged: (value) {
                setState(() {
                  _serviceBooleanAnswers[serviceId] = value;
                });
              },
            ),
          ],
          if (definition.qualificationLabel != null) ...<Widget>[
            const SizedBox(height: 16),
            TextFormField(
              controller: _serviceQualificationControllers[serviceId],
              enabled: !_isSaving && !_isLeaving,
              maxLength: 120,
              decoration: _workerFieldDecoration(
                labelText: definition.qualificationLabel!,
                prefixIcon: Icons.school_outlined,
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: _serviceDescriptionControllers[serviceId],
            enabled: !_isSaving && !_isLeaving,
            maxLines: 4,
            maxLength: 400,
            decoration: _workerFieldDecoration(
              labelText: 'About ${definition.label} Experience — Optional',
              hintText: definition.descriptionHint,
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;
    final phoneNumber = user?.phoneNumber ?? 'Verified phone number';
    final existingProfile = user?.workerProfileComplete == true;
    final verificationStatus = user?.verificationStatus;
    final existingPhotoUrl = user?.profilePhotoUrl;

    return PopScope(
      canPop: existingProfile && !_isSaving && !_isLeaving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: AppColors.customerBackground,
        body: ServlyBackground(
          customerStyle: true,
          child: SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: _WorkerGlassHeader(
                    existingProfile: existingProfile,
                    verificationStatus: verificationStatus,
                    isSaving: _isSaving || _isLeaving,
                    onBack: _handleBack,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _VerificationHero(
                                status: verificationStatus,
                                existingProfile: existingProfile,
                              ),
                              const SizedBox(height: 15),
                              _SectionCard(
                                title: 'Professional Photo',
                                subtitle:
                                    'Customers will see this photo with your offers.',
                                icon: Icons.account_circle_outlined,
                                child: Column(
                                  children: <Widget>[
                                    const SizedBox(height: 3),
                                    ServlyGlassSurface(
                                      level: ServlyGlassLevel.customerCard,
                                      radius: 22,
                                      blur: 18,
                                      animateBorder: false,
                                      padding: const EdgeInsets.all(12),
                                      child: Theme(
                                        data: Theme.of(context).copyWith(
                                          colorScheme: Theme.of(context)
                                              .colorScheme
                                              .copyWith(
                                                primary:
                                                    AppColors.customerPrimary,
                                                primaryContainer: AppColors
                                                    .customerBackgroundBlue,
                                                onPrimary: Colors.white,
                                              ),
                                        ),
                                        child: ProfilePhotoPicker(
                                          photo: _profilePhoto,
                                          existingPhotoUrl: existingPhotoUrl,
                                          isBusy: _isSaving || _isLeaving,
                                          onPickPressed: () {
                                            _pickImage(ImageSource.gallery, (
                                              file,
                                            ) {
                                              _profilePhoto = file;
                                            });
                                          },
                                          onRemovePressed: () {
                                            if (_isSaving || _isLeaving) {
                                              return;
                                            }
                                            setState(() {
                                              _profilePhoto = null;
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _profilePhoto != null
                                          ? 'New professional photo selected.'
                                          : (existingPhotoUrl
                                                    ?.trim()
                                                    .isNotEmpty ??
                                                false)
                                          ? 'Your existing professional photo will be kept unless you replace it.'
                                          : 'Add a clear, professional photo of yourself.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color:
                                                AppColors.customerTextSecondary,
                                            fontSize: 9.5,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 13),
                              _SectionCard(
                                title: 'Personal Information',
                                subtitle:
                                    'Your account identity. Professional photo is kept separately above.',
                                icon: Icons.person_outline_rounded,
                                child: Column(
                                  children: <Widget>[
                                    TextFormField(
                                      controller: _nameController,
                                      enabled: !_isSaving && !_isLeaving,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      validator: (value) {
                                        final name = value?.trim() ?? '';
                                        return name.length < 3
                                            ? 'Enter full name'
                                            : null;
                                      },
                                      decoration: _workerFieldDecoration(
                                        labelText: 'Full Name',
                                        prefixIcon: Icons.person_outline,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _VerifiedPhoneField(
                                      phoneNumber: phoneNumber,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 13),
                              _SectionCard(
                                title: 'Identity Verification',
                                subtitle:
                                    'Private documents used only for worker verification.',
                                icon: Icons.badge_outlined,
                                child: Column(
                                  children: <Widget>[
                                    _DocumentPickerTile(
                                      icon: Icons.credit_card_rounded,
                                      title: 'CNIC Card Image',
                                      subtitle:
                                          'Take a clear front photo of your CNIC',
                                      file: _cnicImage,
                                      isBusy: _isSaving || _isLeaving,
                                      onPick: () {
                                        _pickImage(ImageSource.camera, (file) {
                                          _cnicImage = file;
                                        });
                                      },
                                    ),
                                    const SizedBox(height: 10),
                                    _DocumentPickerTile(
                                      icon:
                                          Icons.face_retouching_natural_rounded,
                                      title: 'Selfie Verification',
                                      subtitle:
                                          'Take a live selfie holding your CNIC',
                                      file: _selfieImage,
                                      isBusy: _isSaving || _isLeaving,
                                      onPick: () {
                                        _pickImage(ImageSource.camera, (file) {
                                          _selfieImage = file;
                                        });
                                      },
                                    ),
                                    if (_selectedServices.contains(
                                      WorkerServiceIds.driver,
                                    )) ...<Widget>[
                                      const SizedBox(height: 10),
                                      _DocumentPickerTile(
                                        icon: Icons.drive_eta_rounded,
                                        title: 'Driving Licence',
                                        subtitle:
                                            'Private licence image required for Driver verification',
                                        file: _drivingLicenseImage,
                                        isBusy: _isSaving || _isLeaving,
                                        onPick: () {
                                          _pickImage(ImageSource.camera, (
                                            file,
                                          ) {
                                            _drivingLicenseImage = file;
                                          });
                                        },
                                      ),
                                      const SizedBox(height: 10),
                                      DropdownButtonFormField<String>(
                                        initialValue: _drivingLicenseCategory,
                                        decoration: _workerFieldDecoration(
                                          labelText: 'Driving Licence Category',
                                          prefixIcon: Icons.badge_outlined,
                                        ),
                                        items: const <DropdownMenuItem<String>>[
                                          DropdownMenuItem(
                                            value: 'car_ltv',
                                            child: Text('Car / LTV'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'htv',
                                            child: Text('HTV'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'psv',
                                            child: Text('PSV'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'other',
                                            child: Text('Other'),
                                          ),
                                        ],
                                        onChanged: _isSaving || _isLeaving
                                            ? null
                                            : (value) {
                                                if (value != null) {
                                                  setState(() {
                                                    _drivingLicenseCategory =
                                                        value;
                                                  });
                                                }
                                              },
                                      ),
                                      const SizedBox(height: 10),
                                      ServlyWorkerSecondaryButton(
                                        label: _drivingLicenseExpiry == null
                                            ? 'Select Licence Expiry'
                                            : 'Licence expires ${_drivingLicenseExpiry!.day}/${_drivingLicenseExpiry!.month}/${_drivingLicenseExpiry!.year}',
                                        icon: Icons.event_rounded,
                                        enabled: !_isSaving && !_isLeaving,
                                        onPressed: _pickDrivingLicenseExpiry,
                                      ),
                                    ],
                                    const SizedBox(height: 11),
                                    const _PrivacyNotice(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 13),
                              _SectionCard(
                                title: 'Services You Provide',
                                subtitle:
                                    'Choose only the Servly services you genuinely provide. Each selection requires its own professional details.',
                                icon: Icons.handyman_outlined,
                                child: Wrap(
                                  spacing: 7,
                                  runSpacing: 7,
                                  children: _serviceDefinitions.map((
                                    definition,
                                  ) {
                                    return _ServiceChip(
                                      service: definition.label,
                                      selected: _selectedServices.contains(
                                        definition.id,
                                      ),
                                      enabled: !_isSaving && !_isLeaving,
                                      onSelected: (selected) => _toggleService(
                                        definition.id,
                                        selected,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              for (final definition in _serviceDefinitions)
                                if (_selectedServices.contains(
                                  definition.id,
                                )) ...<Widget>[
                                  const SizedBox(height: 13),
                                  _buildServiceProfessionalCard(definition.id),
                                ],
                              const SizedBox(height: 13),
                              _SectionCard(
                                title: 'Permanent Address',
                                subtitle:
                                    'Your private account address for worker verification.',
                                icon: Icons.home_outlined,
                                child: Column(
                                  children: <Widget>[
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Expanded(
                                          child: TextFormField(
                                            controller: _houseController,
                                            enabled: !_isSaving && !_isLeaving,
                                            validator: (value) =>
                                                value == null ||
                                                    value.trim().isEmpty
                                                ? 'Enter house No.'
                                                : null,
                                            decoration: _workerFieldDecoration(
                                              labelText: 'House / Flat No.',
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: TextFormField(
                                            controller: _buildingController,
                                            enabled: !_isSaving && !_isLeaving,
                                            decoration: _workerFieldDecoration(
                                              labelText: 'Building — Optional',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 13),
                                    TextFormField(
                                      controller: _streetController,
                                      enabled: !_isSaving && !_isLeaving,
                                      validator: (value) =>
                                          value == null || value.trim().isEmpty
                                          ? 'Enter street'
                                          : null,
                                      decoration: _workerFieldDecoration(
                                        labelText: 'Street / Road',
                                        prefixIcon: Icons.signpost_outlined,
                                      ),
                                    ),
                                    const SizedBox(height: 13),
                                    TextFormField(
                                      controller: _townSectorController,
                                      enabled: !_isSaving && !_isLeaving,
                                      validator: (value) =>
                                          value == null || value.trim().isEmpty
                                          ? 'Enter town or sector'
                                          : null,
                                      decoration: _workerFieldDecoration(
                                        labelText: 'Town / Sector / Society',
                                        prefixIcon:
                                            Icons.location_city_outlined,
                                      ),
                                    ),
                                    const SizedBox(height: 13),
                                    TextFormField(
                                      controller: _areaController,
                                      enabled: !_isSaving && !_isLeaving,
                                      decoration: _workerFieldDecoration(
                                        labelText: 'Area — Optional',
                                        prefixIcon: Icons.map_outlined,
                                      ),
                                    ),
                                    const SizedBox(height: 13),
                                    TextFormField(
                                      controller: _landmarkController,
                                      enabled: !_isSaving && !_isLeaving,
                                      decoration: _workerFieldDecoration(
                                        labelText: 'Nearby Landmark — Optional',
                                        prefixIcon: Icons.place_outlined,
                                      ),
                                    ),
                                    const SizedBox(height: 13),
                                    DropdownButtonFormField<String>(
                                      initialValue: _selectedCity,
                                      decoration: _workerFieldDecoration(
                                        labelText: 'City',
                                        prefixIcon:
                                            Icons.location_city_outlined,
                                      ),
                                      items: _supportedCities.map((city) {
                                        return DropdownMenuItem<String>(
                                          value: city,
                                          child: Text(city),
                                        );
                                      }).toList(),
                                      onChanged: _isSaving || _isLeaving
                                          ? null
                                          : (value) {
                                              setState(() {
                                                _selectedCity = value;
                                              });
                                            },
                                      validator: (value) => value == null
                                          ? 'Select your city'
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              _SubmissionNotice(
                                existingProfile: existingProfile,
                                status: verificationStatus,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _VerificationBottomAction(
                  isSaving: _isSaving,
                  existingProfile: existingProfile,
                  onPressed: _isSaving || _isLeaving
                      ? null
                      : _saveWorkerProfile,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkerOption {
  const _WorkerOption(this.id, this.label);

  final String id;
  final String label;
}

class _WorkerServiceDefinition {
  const _WorkerServiceDefinition({
    required this.id,
    required this.label,
    required this.icon,
    required this.experienceTitle,
    required this.workQuestion,
    required this.workOptions,
    required this.descriptionHint,
    this.booleanField,
    this.booleanQuestion,
    this.cuisineQuestion,
    this.cuisineOptions = const <_WorkerOption>[],
    this.qualificationLabel,
  });

  final String id;
  final String label;
  final IconData icon;
  final String experienceTitle;
  final String workQuestion;
  final List<_WorkerOption> workOptions;
  final String descriptionHint;
  final String? booleanField;
  final String? booleanQuestion;
  final String? cuisineQuestion;
  final List<_WorkerOption> cuisineOptions;
  final String? qualificationLabel;
}

class _WorkerQuestionLabel extends StatelessWidget {
  const _WorkerQuestionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: AppColors.customerTextPrimary,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _YesNoSelector extends StatelessWidget {
  const _YesNoSelector({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool? value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: _YesNoChoice(
            label: 'Yes',
            selected: value == true,
            enabled: enabled,
            onTap: () => onChanged(true),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _YesNoChoice(
            label: 'No',
            selected: value == false,
            enabled: enabled,
            onTap: () => onChanged(false),
          ),
        ),
      ],
    );
  }
}

class _YesNoChoice extends StatelessWidget {
  const _YesNoChoice({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: AppAnimations.fast,
        height: 45,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          color: selected
              ? AppColors.customerPrimary.withValues(alpha: 0.11)
              : Colors.white.withValues(alpha: 0.35),
          border: Border.all(
            color: selected
                ? AppColors.customerPrimary.withValues(alpha: 0.45)
                : AppColors.customerBorder.withValues(alpha: 0.55),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected
                ? AppColors.customerPrimary
                : AppColors.customerTextSecondary,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// WORKER GLASS HEADER
// ============================================================================

class _WorkerGlassHeader extends StatelessWidget {
  const _WorkerGlassHeader({
    required this.existingProfile,
    required this.verificationStatus,
    required this.isSaving,
    required this.onBack,
  });

  final bool existingProfile;
  final String? verificationStatus;
  final bool isSaving;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 28,
      blur: 28,
      animateBorder: true,
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
      child: Row(
        children: <Widget>[
          ServlyGlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Go back',
            customerStyle: true,
            isSelected: true,
            onPressed: isSaving ? null : onBack,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: AppColors.customerPrimary.withValues(alpha: 0.075),
                    border: Border.all(
                      color: AppColors.customerPrimary.withValues(alpha: 0.14),
                    ),
                  ),
                  child: const Text(
                    'WORKER VERIFICATION',
                    style: TextStyle(
                      color: AppColors.customerPrimary,
                      fontSize: 7.6,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.55,
                    ),
                  ),
                ),

                const SizedBox(height: 7),

                Text(
                  existingProfile ? 'Worker Profile' : 'Become a Servly Pro',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 19.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  existingProfile
                      ? 'Profile & verification details'
                      : 'Complete verification to start receiving work',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.2,
                  ),
                ),
              ],
            ),
          ),

          if (existingProfile) ...<Widget>[
            const SizedBox(width: 8),
            _VerificationPill(status: verificationStatus),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// WORKER GLASS INPUT DECORATION
// ============================================================================

InputDecoration _workerFieldDecoration({
  required String labelText,
  String? hintText,
  IconData? prefixIcon,
  bool alignLabelWithHint = false,
}) {
  final enabledBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(17),
    borderSide: BorderSide(
      color: AppColors.customerBorder.withValues(alpha: 0.62),
      width: 1,
    ),
  );

  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    alignLabelWithHint: alignLabelWithHint,
    prefixIcon: prefixIcon == null
        ? null
        : Icon(prefixIcon, size: 19, color: AppColors.customerPrimary),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.42),
    labelStyle: const TextStyle(
      color: AppColors.customerTextSecondary,
      fontSize: 10.4,
      fontWeight: FontWeight.w600,
    ),
    floatingLabelStyle: const TextStyle(
      color: AppColors.customerPrimary,
      fontSize: 10.4,
      fontWeight: FontWeight.w700,
    ),
    hintStyle: const TextStyle(
      color: AppColors.customerTextMuted,
      fontSize: 9.6,
      height: 1.35,
    ),
    counterStyle: const TextStyle(
      color: AppColors.customerTextMuted,
      fontSize: 8.5,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    enabledBorder: enabledBorder,
    disabledBorder: enabledBorder.copyWith(
      borderSide: BorderSide(
        color: AppColors.customerBorder.withValues(alpha: 0.38),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(
        color: AppColors.customerPrimary.withValues(alpha: 0.58),
        width: 1.35,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(color: AppColors.error.withValues(alpha: 0.72)),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: const BorderSide(color: AppColors.error, width: 1.3),
    ),
  );
}

// ============================================================================
// HERO
// ============================================================================

class _VerificationHero extends StatelessWidget {
  const _VerificationHero({
    required this.status,
    required this.existingProfile,
  });

  final String? status;
  final bool existingProfile;

  @override
  Widget build(BuildContext context) {
    final rejected = status == 'rejected';
    final pending = status == 'pending';
    final approved = status == 'approved';

    final icon = rejected
        ? Icons.error_outline_rounded
        : pending
        ? Icons.hourglass_top_rounded
        : approved
        ? Icons.verified_rounded
        : Icons.verified_user_outlined;

    final title = rejected
        ? 'Verification needs attention'
        : pending
        ? 'Verification under review'
        : approved
        ? 'Verified Servly professional'
        : 'Build customer trust';

    final subtitle = rejected
        ? 'Review your details, add the required documents again and resubmit for verification.'
        : pending
        ? 'Your worker profile has been submitted and is waiting for admin review.'
        : approved
        ? 'Your identity has been approved and your worker account can receive work.'
        : 'Complete your identity, professional services and address before you can receive jobs.';

    final color = rejected
        ? AppColors.error
        : pending
        ? AppColors.warning
        : approved
        ? AppColors.success
        : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 30,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.customerButton,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: color.withValues(alpha: 0.18),
                      blurRadius: 22,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Icon(icon, size: 29, color: Colors.white),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (existingProfile)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: color.withValues(alpha: 0.08),
                          border: Border.all(
                            color: color.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Text(
                          (status ?? 'profile').toUpperCase(),
                          style: TextStyle(
                            color: color,
                            fontSize: 7.8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.45,
                          ),
                        ),
                      ),

                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.25,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.6,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  Colors.transparent,
                  Colors.white.withValues(alpha: 0.72),
                  AppColors.customerPrimary.withValues(alpha: 0.16),
                  Colors.transparent,
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _VerificationStepChip(
                icon: Icons.account_circle_outlined,
                label: 'Photo',
              ),
              _VerificationStepChip(
                icon: Icons.badge_outlined,
                label: 'Identity',
              ),
              _VerificationStepChip(
                icon: Icons.handyman_outlined,
                label: 'Services',
              ),
              _VerificationStepChip(
                icon: Icons.home_outlined,
                label: 'Address',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerificationStepChip extends StatelessWidget {
  const _VerificationStepChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 13,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: AppColors.customerPrimary),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 8.6,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// VERIFICATION PILL
// ============================================================================

class _VerificationPill extends StatelessWidget {
  const _VerificationPill({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final color = status == 'approved'
        ? AppColors.success
        : status == 'rejected'
        ? AppColors.error
        : AppColors.warning;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 12,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: <BoxShadow>[
                BoxShadow(color: color.withValues(alpha: 0.30), blurRadius: 8),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status == null
                ? 'Setup'
                : status![0].toUpperCase() + status!.substring(1),
            style: TextStyle(
              color: color,
              fontSize: 8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SECTION
// ============================================================================

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 27,
      blur: 25,
      animateBorder: true,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 42,
                height: 42,
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerCard,
                  radius: 15,
                  blur: 15,
                  animateBorder: false,
                  padding: EdgeInsets.zero,
                  child: Center(
                    child: Icon(
                      icon,
                      size: 18,
                      color: AppColors.customerPrimary,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 2),

                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 8.9,
                        height: 1.32,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 13),

          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  Colors.transparent,
                  Colors.white.withValues(alpha: 0.62),
                  AppColors.customerPrimary.withValues(alpha: 0.10),
                  Colors.transparent,
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          child,
        ],
      ),
    );
  }
}

// ============================================================================
// PHONE
// ============================================================================

class _VerifiedPhoneField extends StatelessWidget {
  const _VerifiedPhoneField({required this.phoneNumber});

  final String phoneNumber;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: 16,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success.withValues(alpha: 0.08),
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.12),
              ),
            ),
            child: const Icon(
              Icons.phone_iphone_rounded,
              size: 17,
              color: AppColors.success,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Verified Phone',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextMuted,
                    fontSize: 8,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  phoneNumber,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 10.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          const Icon(
            Icons.verified_rounded,
            size: 18,
            color: AppColors.success,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DOCUMENT
// ============================================================================

class _DocumentPickerTile extends StatelessWidget {
  const _DocumentPickerTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.file,
    required this.isBusy,
    required this.onPick,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final XFile? file;
  final bool isBusy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final hasFile = file != null;
    final color = hasFile ? AppColors.success : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: hasFile
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 20,
      blur: hasFile ? 19 : 15,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      child: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.08),
              border: Border.all(color: color.withValues(alpha: 0.12)),
              boxShadow: hasFile
                  ? <BoxShadow>[
                      BoxShadow(
                        color: color.withValues(alpha: 0.11),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              hasFile ? Icons.check_rounded : icon,
              size: 19,
              color: color,
            ),
          ),

          const SizedBox(width: 11),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  hasFile ? 'Document ready for verification' : subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: hasFile
                        ? AppColors.success
                        : AppColors.customerTextSecondary,
                    fontSize: 8.8,
                    height: 1.34,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          GestureDetector(
            onTap: isBusy ? null : onPick,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                color: color.withValues(alpha: 0.08),
                border: Border.all(color: color.withValues(alpha: 0.14)),
              ),
              child: Text(
                hasFile ? 'Retake' : 'Capture',
                style: TextStyle(
                  color: color,
                  fontSize: 8.9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// PRIVATE DOCUMENT NOTICE
// ============================================================================

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 14,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.07),
            ),
            child: const Icon(
              Icons.privacy_tip_outlined,
              size: 16,
              color: AppColors.customerPrimary,
            ),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Text(
              'Your CNIC, verification selfie, and Driver licence evidence (when Driver is selected) are private verification documents and are not shown publicly to customers.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 8.7,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SERVICE CHIP
// ============================================================================

class _ServiceChip extends StatelessWidget {
  const _ServiceChip({
    required this.service,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final String service;
  final bool selected;
  final bool enabled;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: GestureDetector(
        onTap: enabled
            ? () {
                onSelected(!selected);
              }
            : null,
        child: AnimatedContainer(
          duration: AppAnimations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: selected
                ? AppColors.customerPrimary.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.42),
            border: Border.all(
              color: selected
                  ? AppColors.customerPrimary.withValues(alpha: 0.27)
                  : AppColors.customerBorder.withValues(alpha: 0.56),
            ),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppColors.customerPrimary.withValues(alpha: 0.11),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (selected) ...<Widget>[
                const Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: AppColors.customerPrimary,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                service,
                style: TextStyle(
                  color: selected
                      ? AppColors.customerPrimary
                      : AppColors.customerTextSecondary,
                  fontSize: 9.1,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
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
// SUBMISSION NOTICE
// ============================================================================

class _SubmissionNotice extends StatelessWidget {
  const _SubmissionNotice({
    required this.existingProfile,
    required this.status,
  });

  final bool existingProfile;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final approved = status == 'approved';

    final message = approved
        ? 'Submitting changes will send this worker profile for verification review again.'
        : existingProfile
        ? 'Submitting these details will update the worker profile and set verification status to pending.'
        : 'After submission, your account will remain pending until Servly approves your worker verification.';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 21,
      blur: 20,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.warning.withValues(alpha: 0.08),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.12),
              ),
            ),
            child: const Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.warning,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 9,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// BOTTOM ACTION
// ============================================================================

class _VerificationBottomAction extends StatelessWidget {
  const _VerificationBottomAction({
    required this.isSaving,
    required this.existingProfile,
    required this.onPressed,
  });

  final bool isSaving;
  final bool existingProfile;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: 26,
        blur: 27,
        padding: const EdgeInsets.all(8),
        child: GestureDetector(
          onTap: onPressed,
          child: AnimatedOpacity(
            duration: AppAnimations.fast,
            opacity: onPressed == null ? 0.58 : 1,
            child: Container(
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: AppGradients.customerButton,
                border: Border.all(color: Colors.white.withValues(alpha: 0.66)),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: AppColors.customerPrimary.withValues(alpha: 0.18),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (isSaving)
                    const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  else
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: Colors.white,
                    ),

                  const SizedBox(width: 8),

                  Text(
                    isSaving
                        ? 'Uploading & Submitting...'
                        : existingProfile
                        ? 'Submit Updated Verification'
                        : 'Submit for Verification',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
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
