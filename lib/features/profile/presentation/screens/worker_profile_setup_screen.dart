import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/domain/entities/user_address.dart';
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

  final TextEditingController _experienceYearsController =
      TextEditingController();

  final TextEditingController _descriptionController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();

  late final AuthController _authController;

  late final WorkerDocumentStorageService _storageService;

  XFile? _profilePhoto;
  XFile? _cnicImage;
  XFile? _selfieImage;

  String? _selectedCity;

  final Set<String> _selectedServices = <String>{};

  bool _isSaving = false;

  static const List<String> _supportedCities = <String>[
    'Islamabad',
    'Rawalpindi',
  ];

  static const List<String> _availableServices = <String>[
    'Electrician',
    'Plumber',
    'AC Repair & Service',
    'House Cleaning',
    'Painter',
    'Appliance Repair',
    'Carpenter',
  ];

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _storageService = WorkerDocumentStorageService();

    _authController.addListener(_onControllerChanged);

    final user = _authController.currentUser;

    _nameController.text = user?.fullName ?? '';

    final address = user?.permanentAddress;

    _selectedServices.addAll(user?.servicesProvided ?? const <String>[]);
    if ((user?.yearsExperience ?? 0) > 0) {
      _experienceYearsController.text = user!.yearsExperience.toString();
    }
    _descriptionController.text = user?.experienceDescription ?? '';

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
    _experienceYearsController.dispose();
    _descriptionController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _pickImage(
    ImageSource source,
    void Function(XFile file) onPicked,
  ) async {
    if (_isSaving) {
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
      if (!mounted) {
        return;
      }

      _showMessage('Unable to access camera or gallery.');
    }
  }

  Future<void> _saveWorkerProfile() async {
    if (_isSaving) {
      return;
    }

    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      return;
    }

    if (_profilePhoto == null) {
      _showMessage('Please add your profile photo.');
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

    if (_selectedServices.isEmpty) {
      _showMessage('Please select at least one service provided.');
      return;
    }

    final city = _selectedCity;

    if (city == null || city.trim().isEmpty) {
      _showMessage('Please select your city.');
      return;
    }

    final currentUser = _authController.currentUser;

    if (currentUser == null) {
      _showMessage('User session expired. Please sign in again.');
      return;
    }

    if (currentUser.uid.trim().isEmpty) {
      _showMessage('Worker account could not be identified.');
      return;
    }

    final yearsExp = int.tryParse(_experienceYearsController.text.trim());

    if (yearsExp == null || yearsExp < 0 || yearsExp > 60) {
      _showMessage('Please enter valid years of experience.');
      return;
    }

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
      // ================================================================
      // STEP 1: UPLOAD PROFILE PHOTO
      // ================================================================

      final profilePhotoUrl = await _storageService.uploadProfilePhoto(
        workerId: currentUser.uid,
        filePath: _profilePhoto!.path,
      );

      // ================================================================
      // STEP 2: UPLOAD CNIC IMAGE
      // ================================================================

      final cnicStoragePath = await _storageService.uploadCnicImage(
        workerId: currentUser.uid,
        filePath: _cnicImage!.path,
      );

      // ================================================================
      // STEP 3: UPLOAD SELFIE
      // ================================================================

      final selfieStoragePath = await _storageService.uploadSelfie(
        workerId: currentUser.uid,
        filePath: _selfieImage!.path,
      );

      // ================================================================
      // STEP 4: SAVE WORKER PROFILE TO FIRESTORE
      // ================================================================

      final firestore = FirebaseFirestore.instance;
      final batch = firestore.batch();
      batch.update(firestore.collection('users').doc(currentUser.uid), {
        'fullName': _nameController.text.trim(),

        'phoneNumber': currentUser.phoneNumber,

        'profilePhotoUrl': profilePhotoUrl,

        'permanentAddress': permanentAddress.toMap(),

        'city': city.trim(),

        'servicesProvided': _selectedServices.toList(),

        'yearsExperience': yearsExp,

        'experienceDescription': _optionalValue(_descriptionController.text),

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
      });
      batch.set(
        firestore.collection('worker_verifications').doc(currentUser.uid),
        {
          'workerId': currentUser.uid,
          'cnicStoragePath': cnicStoragePath,
          'selfieStoragePath': selfieStoragePath,
          'submittedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      );
      batch.set(
        firestore.collection('worker_public_profiles').doc(currentUser.uid),
        {
          'workerId': currentUser.uid,
          'fullName': _nameController.text.trim(),
          'profilePhotoUrl': profilePhotoUrl,
          'servicesProvided': _selectedServices.toList(),
          'yearsExperience': yearsExp,
          'verificationStatus': 'pending',
          'ratingAverage': currentUser.ratingAverage,
          'ratingTotal': currentUser.ratingTotal,
          'reviewCount': currentUser.reviewCount,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      await batch.commit();

      // ================================================================
      // STEP 5: REFRESH LOCAL AUTH USER
      // ================================================================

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

      // ================================================================
      // STEP 6: WORKER HOME
      // ================================================================

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.worker,
        (route) => false,
      );
    } on WorkerDocumentStorageException catch (error) {
      if (!mounted) {
        return;
      }

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showMessage(
        'Unable to submit worker verification. Check your connection and retry.',
      );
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final phoneNumber =
        _authController.currentUser?.phoneNumber ?? 'Verified phone number';

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Worker Verification & Profile'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // =================================================
                            // HEADER
                            // =================================================
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.verified_user_outlined,
                                    size: 36,
                                    color: colorScheme.primary,
                                  ),

                                  const SizedBox(width: 14),

                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Worker Verification',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),

                                        const SizedBox(height: 4),

                                        Text(
                                          'Complete your professional profile to start receiving service jobs.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 24),

                            // =================================================
                            // PROFILE PHOTO
                            // =================================================
                            Center(
                              child: ProfilePhotoPicker(
                                photo: _profilePhoto,
                                isBusy: _isSaving,
                                onPickPressed: () {
                                  _pickImage(ImageSource.gallery, (file) {
                                    _profilePhoto = file;
                                  });
                                },
                                onRemovePressed: () {
                                  if (_isSaving) {
                                    return;
                                  }

                                  setState(() {
                                    _profilePhoto = null;
                                  });
                                },
                              ),
                            ),

                            const SizedBox(height: 8),

                            Text(
                              'Profile Photo (Required for customer view)',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),

                            const SizedBox(height: 24),

                            // =================================================
                            // PERSONAL INFORMATION
                            // =================================================
                            _SectionCard(
                              title: 'Personal Information',
                              icon: Icons.person_outline_rounded,
                              children: [
                                TextFormField(
                                  controller: _nameController,
                                  enabled: !_isSaving,
                                  textCapitalization: TextCapitalization.words,
                                  validator: (value) {
                                    final name = value?.trim() ?? '';

                                    if (name.length < 3) {
                                      return 'Enter full name';
                                    }

                                    return null;
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Full Name',
                                    prefixIcon: Icon(Icons.person_outline),
                                  ),
                                ),

                                const SizedBox(height: 16),

                                InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Phone Number',
                                    prefixIcon: Icon(Icons.phone_outlined),
                                  ),
                                  child: Text(
                                    phoneNumber,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // =================================================
                            // VERIFICATION DOCUMENTS
                            // =================================================
                            _SectionCard(
                              title: 'Identity Verification Documents',
                              icon: Icons.badge_outlined,
                              children: [
                                _DocumentPickerTile(
                                  title: 'CNIC Card Image',
                                  subtitle:
                                      'Take a clear front photo of your CNIC',
                                  file: _cnicImage,
                                  isBusy: _isSaving,
                                  onPick: () {
                                    _pickImage(ImageSource.camera, (file) {
                                      _cnicImage = file;
                                    });
                                  },
                                ),

                                const SizedBox(height: 12),

                                _DocumentPickerTile(
                                  title: 'Selfie Verification',
                                  subtitle:
                                      'Take a live selfie holding your CNIC',
                                  file: _selfieImage,
                                  isBusy: _isSaving,
                                  onPick: () {
                                    _pickImage(ImageSource.camera, (file) {
                                      _selfieImage = file;
                                    });
                                  },
                                ),

                                const SizedBox(height: 12),

                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.privacy_tip_outlined,
                                        size: 20,
                                        color: colorScheme.primary,
                                      ),

                                      const SizedBox(width: 10),

                                      Expanded(
                                        child: Text(
                                          'Your CNIC and selfie are used for worker verification and are not shown publicly to customers.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                                height: 1.35,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // =================================================
                            // SERVICES & EXPERIENCE
                            // =================================================
                            _SectionCard(
                              title: 'Services & Experience',
                              icon: Icons.handyman_outlined,
                              children: [
                                Text(
                                  'Select Services Provided:',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),

                                const SizedBox(height: 10),

                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _availableServices.map((service) {
                                    final isSelected = _selectedServices
                                        .contains(service);

                                    return FilterChip(
                                      selected: isSelected,
                                      label: Text(service),
                                      onSelected: _isSaving
                                          ? null
                                          : (selected) {
                                              setState(() {
                                                if (selected) {
                                                  _selectedServices.add(
                                                    service,
                                                  );
                                                } else {
                                                  _selectedServices.remove(
                                                    service,
                                                  );
                                                }
                                              });
                                            },
                                    );
                                  }).toList(),
                                ),

                                const SizedBox(height: 16),

                                TextFormField(
                                  controller: _experienceYearsController,
                                  enabled: !_isSaving,
                                  keyboardType: TextInputType.number,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Enter years of experience';
                                    }

                                    final years = int.tryParse(value.trim());

                                    if (years == null ||
                                        years < 0 ||
                                        years > 60) {
                                      return 'Enter valid experience';
                                    }

                                    return null;
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Years of Experience',
                                    hintText: 'e.g. 5',
                                    prefixIcon: Icon(
                                      Icons.work_history_outlined,
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 16),

                                TextFormField(
                                  controller: _descriptionController,
                                  enabled: !_isSaving,
                                  maxLines: 3,
                                  maxLength: 400,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Short Description of Skills — Optional',
                                    hintText:
                                        'Describe your experience, specialization, or certifications...',
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 20),

                            // =================================================
                            // ADDRESS
                            // =================================================
                            _SectionCard(
                              title: 'Permanent Address',
                              icon: Icons.home_outlined,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _houseController,
                                        enabled: !_isSaving,
                                        validator: (value) {
                                          if (value == null ||
                                              value.trim().isEmpty) {
                                            return 'Enter house No.';
                                          }

                                          return null;
                                        },
                                        decoration: const InputDecoration(
                                          labelText: 'House / Flat No.',
                                        ),
                                      ),
                                    ),

                                    const SizedBox(width: 12),

                                    Expanded(
                                      child: TextFormField(
                                        controller: _buildingController,
                                        enabled: !_isSaving,
                                        decoration: const InputDecoration(
                                          labelText: 'Building — Optional',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 14),

                                TextFormField(
                                  controller: _streetController,
                                  enabled: !_isSaving,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Enter street';
                                    }

                                    return null;
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Street / Road',
                                  ),
                                ),

                                const SizedBox(height: 14),

                                TextFormField(
                                  controller: _townSectorController,
                                  enabled: !_isSaving,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Enter town or sector';
                                    }

                                    return null;
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Town / Sector / Society',
                                  ),
                                ),

                                const SizedBox(height: 14),

                                TextFormField(
                                  controller: _areaController,
                                  enabled: !_isSaving,
                                  decoration: const InputDecoration(
                                    labelText: 'Area — Optional',
                                    prefixIcon: Icon(Icons.map_outlined),
                                  ),
                                ),

                                const SizedBox(height: 14),

                                TextFormField(
                                  controller: _landmarkController,
                                  enabled: !_isSaving,
                                  decoration: const InputDecoration(
                                    labelText: 'Nearby Landmark — Optional',
                                    prefixIcon: Icon(Icons.place_outlined),
                                  ),
                                ),

                                const SizedBox(height: 14),

                                DropdownButtonFormField<String>(
                                  initialValue: _selectedCity,
                                  decoration: const InputDecoration(
                                    labelText: 'City',
                                    prefixIcon: Icon(
                                      Icons.location_city_outlined,
                                    ),
                                  ),
                                  items: _supportedCities
                                      .map(
                                        (city) => DropdownMenuItem<String>(
                                          value: city,
                                          child: Text(city),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: _isSaving
                                      ? null
                                      : (value) {
                                          setState(() {
                                            _selectedCity = value;
                                          });
                                        },
                                  validator: (value) {
                                    if (value == null) {
                                      return 'Select your city';
                                    }

                                    return null;
                                  },
                                ),
                              ],
                            ),

                            const SizedBox(height: 24),

                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer.withValues(
                                  alpha: 0.35,
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 21,
                                    color: colorScheme.primary,
                                  ),

                                  const SizedBox(width: 10),

                                  Expanded(
                                    child: Text(
                                      'After submission, your worker account will be marked as pending until verification is approved.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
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

              // ===========================================================
              // SAVE BUTTON
              // ===========================================================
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
                    onPressed: _isSaving ? null : _saveWorkerProfile,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : const Icon(Icons.check_circle_outline_rounded),
                    label: Text(
                      _isSaving
                          ? 'Uploading & Submitting...'
                          : 'Submit Profile for Verification',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: colorScheme.primary),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          ...children,
        ],
      ),
    );
  }
}

class _DocumentPickerTile extends StatelessWidget {
  const _DocumentPickerTile({
    required this.title,
    required this.subtitle,
    required this.file,
    required this.isBusy,
    required this.onPick,
  });

  final String title;
  final String subtitle;
  final XFile? file;
  final bool isBusy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final hasFile = file != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasFile ? colorScheme.primary : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasFile ? Icons.check_circle_rounded : Icons.cloud_upload_outlined,
            color: hasFile ? colorScheme.primary : colorScheme.onSurfaceVariant,
            size: 28,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  hasFile ? 'Document attached' : subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          OutlinedButton(
            onPressed: isBusy ? null : onPick,
            child: Text(hasFile ? 'Retake' : 'Upload'),
          ),
        ],
      ),
    );
  }
}
