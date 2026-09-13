import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/domain/entities/user_address.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../widgets/profile_photo_picker.dart';

class CustomerProfileSetupScreen extends StatefulWidget {
  const CustomerProfileSetupScreen({super.key});

  @override
  State<CustomerProfileSetupScreen> createState() =>
      _CustomerProfileSetupScreenState();
}

class _CustomerProfileSetupScreenState
    extends State<CustomerProfileSetupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();

  final TextEditingController _emailController = TextEditingController();

  final TextEditingController _houseController = TextEditingController();

  final TextEditingController _buildingController = TextEditingController();

  final TextEditingController _streetController = TextEditingController();

  final TextEditingController _townSectorController = TextEditingController();

  final TextEditingController _areaController = TextEditingController();

  final TextEditingController _landmarkController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();

  late final AuthController _authController;

  XFile? _selectedPhoto;
  String? _selectedCity;

  bool _isPickingPhoto = false;

  static const List<String> _supportedCities = <String>[
    'Islamabad',
    'Rawalpindi',
  ];

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _authController.addListener(_onControllerChanged);

    final user = _authController.currentUser;

    final address = user?.permanentAddress;

    _nameController.text = user?.fullName ?? '';

    _emailController.text = user?.email ?? '';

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
    _emailController.dispose();

    _houseController.dispose();
    _buildingController.dispose();
    _streetController.dispose();
    _townSectorController.dispose();
    _areaController.dispose();
    _landmarkController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  // ==========================================================================
  // VALIDATION
  // ==========================================================================

  String? _validateRequired(
    String? value,
    String emptyMessage, {
    int minimumLength = 1,
  }) {
    final normalizedValue = value?.trim() ?? '';

    if (normalizedValue.isEmpty) {
      return emptyMessage;
    }

    if (normalizedValue.length < minimumLength) {
      return 'Please provide more complete information';
    }

    return null;
  }

  String? _validateName(String? value) {
    return _validateRequired(
      value,
      'Please enter your full name',
      minimumLength: 3,
    );
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return null;
    }

    final emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

    if (!emailPattern.hasMatch(email)) {
      return 'Please enter a valid email address';
    }

    return null;
  }

  // ==========================================================================
  // PROFILE PHOTO
  // ==========================================================================

  Future<void> _showPhotoSourceSheet() async {
    if (_isPickingPhoto || _authController.isLoading) {
      return;
    }

    FocusScope.of(context).unfocus();

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _PhotoSourceSheet(
          onGallery: () {
            Navigator.pop(context, ImageSource.gallery);
          },
          onCamera: () {
            Navigator.pop(context, ImageSource.camera);
          },
        );
      },
    );

    if (source == null || !mounted) {
      return;
    }

    await _pickProfilePhoto(source);
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    if (_isPickingPhoto) {
      return;
    }

    setState(() {
      _isPickingPhoto = true;
    });

    try {
      final photo = await _imagePicker.pickImage(
        source: source,
        imageQuality: 70,
        maxWidth: 900,
        maxHeight: 900,
        preferredCameraDevice: CameraDevice.front,
      );

      if (photo == null || !mounted) {
        return;
      }

      setState(() {
        _selectedPhoto = photo;
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to access the camera or gallery.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPickingPhoto = false;
        });
      }
    }
  }

  void _removeProfilePhoto() {
    if (_isPickingPhoto || _authController.isLoading) {
      return;
    }

    setState(() {
      _selectedPhoto = null;
    });
  }

  // ==========================================================================
  // SAVE PROFILE
  // ==========================================================================

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();

    if (_authController.isLoading || _isPickingPhoto) {
      return;
    }

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      return;
    }

    final city = _selectedCity;

    if (city == null || city.trim().isEmpty) {
      _showMessage('Please select your city.');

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

    final success = await _authController.completeCustomerProfile(
      fullName: _nameController.text,

      email: _emailController.text,

      permanentAddress: permanentAddress,
    );

    if (!mounted) {
      return;
    }

    if (!success) {
      _showMessage(
        _authController.errorMessage ?? 'Unable to save your profile.',
      );

      return;
    }

    // The selected profile photo remains a local preview only.
    // The existing backend does not persist a customer photo yet.

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.customer,
      (route) => false,
    );
  }

  String? _optionalValue(String value) {
    final normalizedValue = value.trim();

    if (normalizedValue.isEmpty) {
      return null;
    }

    return normalizedValue;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final isLoading = _authController.isLoading;

    final isBusy = isLoading || _isPickingPhoto;

    final phoneNumber =
        _authController.currentUser?.phoneNumber ?? 'Verified phone number';

    return PopScope(
      canPop: !isBusy,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,

          child: SafeArea(
            bottom: false,

            child: Column(
              children: <Widget>[
                // ============================================================
                // TOP BAR
                // ============================================================
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Row(
                    children: <Widget>[
                      ServlyGlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        customerStyle: true,
                        size: 45,
                        tooltip: 'Go back',
                        onPressed: isBusy
                            ? null
                            : () {
                                Navigator.maybePop(context);
                              },
                      ),

                      const SizedBox(width: 14),

                      Expanded(
                        child: Text(
                          'Customer Profile',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.45,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // ============================================================
                // FORM
                // ============================================================
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,

                    physics: const BouncingScrollPhysics(),

                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),

                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),

                        child: Form(
                          key: _formKey,

                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,

                            children: <Widget>[
                              // ==============================================
                              // INTRO
                              // ==============================================
                              const _ProfileIntro(),

                              const SizedBox(height: 20),

                              // ==============================================
                              // PHOTO
                              // ==============================================
                              _PhotoSection(
                                selectedPhoto: _selectedPhoto,
                                isBusy: isBusy,
                                onPick: _showPhotoSourceSheet,
                                onRemove: _removeProfilePhoto,
                              ),

                              const SizedBox(height: 18),

                              // ==============================================
                              // PERSONAL INFORMATION
                              // ==============================================
                              _ProfileSectionCard(
                                icon: Icons.person_outline_rounded,
                                title: 'Personal information',
                                subtitle:
                                    'These details identify your Servly account and bookings.',

                                children: <Widget>[
                                  _CustomerTextField(
                                    controller: _nameController,
                                    enabled: !isBusy,
                                    validator: _validateName,
                                    label: 'Full name',
                                    hint: 'Enter your complete name',
                                    icon: Icons.person_outline_rounded,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const <String>[
                                      AutofillHints.name,
                                    ],
                                  ),

                                  const SizedBox(height: 12),

                                  _VerifiedPhoneField(phoneNumber: phoneNumber),

                                  const SizedBox(height: 12),

                                  _CustomerTextField(
                                    controller: _emailController,
                                    enabled: !isBusy,
                                    validator: _validateEmail,
                                    label: 'Email',
                                    hint: 'name@example.com',
                                    optional: true,
                                    icon: Icons.email_outlined,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const <String>[
                                      AutofillHints.email,
                                    ],
                                  ),
                                ],
                              ),

                              const SizedBox(height: 16),

                              // ==============================================
                              // ADDRESS
                              // ==============================================
                              _ProfileSectionCard(
                                icon: Icons.home_outlined,
                                title: 'Permanent address',
                                subtitle:
                                    'Your saved address can help fill booking location details faster.',

                                children: <Widget>[
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,

                                    children: <Widget>[
                                      Expanded(
                                        child: _CustomerTextField(
                                          controller: _houseController,
                                          enabled: !isBusy,
                                          validator: (value) {
                                            return _validateRequired(
                                              value,
                                              'Enter house or flat number',
                                            );
                                          },
                                          label: 'House / Flat',
                                          hint: '24-B',
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),

                                      const SizedBox(width: 10),

                                      Expanded(
                                        child: _CustomerTextField(
                                          controller: _buildingController,
                                          enabled: !isBusy,
                                          label: 'Building',
                                          hint: 'Apartment',
                                          optional: true,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),
                                    ],
                                  ),

                                  const SizedBox(height: 12),

                                  _CustomerTextField(
                                    controller: _streetController,
                                    enabled: !isBusy,
                                    validator: (value) {
                                      return _validateRequired(
                                        value,
                                        'Please enter your street',
                                      );
                                    },
                                    label: 'Street',
                                    hint: 'Street 6 or Main Road',
                                    icon: Icons.signpost_outlined,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                  ),

                                  const SizedBox(height: 12),

                                  _CustomerTextField(
                                    controller: _townSectorController,
                                    enabled: !isBusy,
                                    validator: (value) {
                                      return _validateRequired(
                                        value,
                                        'Enter town, sector or society',
                                      );
                                    },
                                    label: 'Town / Sector / Society',
                                    hint: 'I-10/2 or Bahria Town',
                                    icon: Icons.apartment_outlined,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                  ),

                                  const SizedBox(height: 12),

                                  _CustomerTextField(
                                    controller: _areaController,
                                    enabled: !isBusy,
                                    label: 'Area / Locality',
                                    hint: 'Markaz or nearby locality',
                                    optional: true,
                                    icon: Icons.map_outlined,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                  ),

                                  const SizedBox(height: 12),

                                  _CustomerCityField(
                                    value: _selectedCity,
                                    enabled: !isBusy,
                                    cities: _supportedCities,
                                    onChanged: (value) {
                                      setState(() {
                                        _selectedCity = value;
                                      });
                                    },
                                  ),

                                  const SizedBox(height: 12),

                                  _CustomerTextField(
                                    controller: _landmarkController,
                                    enabled: !isBusy,
                                    label: 'Landmark',
                                    hint: 'Near market, mosque or school',
                                    optional: true,
                                    icon: Icons.flag_outlined,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) {
                                      if (!isBusy) {
                                        _saveProfile();
                                      }
                                    },
                                  ),
                                ],
                              ),

                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // ============================================================
                // SAVE
                // ============================================================
                _BottomSaveSection(
                  isLoading: isLoading,
                  isPickingPhoto: _isPickingPhoto,
                  onPressed: isBusy ? null : _saveProfile,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// INTRO
// ============================================================================

class _ProfileIntro extends StatelessWidget {
  const _ProfileIntro();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: <Widget>[
        const ServlyCustomerStatusPill(
          label: 'Customer profile',
          icon: Icons.verified_user_outlined,
          emphasized: true,
        ),

        const SizedBox(height: 11),

        Text(
          'Your details, all in one place',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 22,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),

        const SizedBox(height: 6),

        Text(
          'Keep your personal information and permanent address accurate for smoother bookings.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 12.5,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// PHOTO SECTION
// ============================================================================

class _PhotoSection extends StatelessWidget {
  const _PhotoSection({
    required this.selectedPhoto,
    required this.isBusy,
    required this.onPick,
    required this.onRemove,
  });

  final XFile? selectedPhoto;
  final bool isBusy;

  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,

      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),

      child: Column(
        children: <Widget>[
          ProfilePhotoPicker(
            photo: selectedPhoto,
            isBusy: isBusy,
            onPickPressed: onPick,
            onRemovePressed: onRemove,
          ),

          const SizedBox(height: 11),

          Text(
            'Profile photo',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 3),

          Text(
            'Optional · You can choose a photo now or add one later.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),

          if (selectedPhoto != null) ...<Widget>[
            const SizedBox(height: 8),

            const ServlyCustomerStatusPill(
              label: 'Preview selected',
              icon: Icons.check_rounded,
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// SECTION CARD
// ============================================================================

class _ProfileSectionCard extends StatelessWidget {
  const _ProfileSectionCard({
    required this.title,
    required this.icon,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;

  final IconData icon;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,

      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,

      padding: const EdgeInsets.fromLTRB(15, 14, 15, 16),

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

                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.65),
                  ),
                ),

                child: Icon(icon, size: 19, color: AppColors.customerPrimary),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 8),

            Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],

          const SizedBox(height: 14),

          ...children,
        ],
      ),
    );
  }
}

// ============================================================================
// CUSTOMER TEXT FIELD
// ============================================================================

class _CustomerTextField extends StatelessWidget {
  const _CustomerTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.enabled = true,
    this.validator,
    this.icon,
    this.optional = false,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool enabled;
  final bool optional;
  final String? Function(String?)? validator;
  final IconData? icon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    final labelText = optional ? '$label Â· Optional' : label;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: TextFormField(
        controller: controller,
        enabled: enabled,
        validator: validator,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        textCapitalization: textCapitalization,
        autofillHints: autofillHints,
        onFieldSubmitted: onFieldSubmitted,
        cursorColor: AppColors.customerPrimary,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          labelText: labelText,
          hintText: hint,
          prefixIcon: icon == null
              ? null
              : Icon(icon, size: 18, color: AppColors.customerPrimary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          filled: false,
          labelStyle: const TextStyle(
            color: AppColors.customerTextSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
          hintStyle: TextStyle(
            color: AppColors.customerTextSecondary.withValues(alpha: 0.78),
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          errorMaxLines: 2,
          contentPadding: const EdgeInsets.fromLTRB(11, 13, 11, 12),
        ),
      ),
    );
  }
}

// ============================================================================
// VERIFIED PHONE
// ============================================================================

class _VerifiedPhoneField extends StatelessWidget {
  const _VerifiedPhoneField({required this.phoneNumber});

  final String phoneNumber;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 10, 10, 10),
      child: Row(
        children: <Widget>[
          const ServlyCustomerIconTile(
            icon: Icons.phone_outlined,
            size: 35,
            iconSize: 17,
            radius: 14,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Phone number',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  phoneNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const ServlyCustomerStatusPill(
            label: 'Verified',
            icon: Icons.verified_rounded,
            emphasized: true,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CITY
// ============================================================================

class _CustomerCityField extends StatelessWidget {
  const _CustomerCityField({
    required this.value,
    required this.enabled,
    required this.cities,
    required this.onChanged,
  });

  final String? value;
  final bool enabled;
  final List<String> cities;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        decoration: const InputDecoration(
          labelText: 'City',
          prefixIcon: Icon(
            Icons.location_city_outlined,
            size: 18,
            color: AppColors.customerPrimary,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          filled: false,
          contentPadding: EdgeInsets.fromLTRB(11, 13, 11, 12),
          labelStyle: TextStyle(
            color: AppColors.customerTextSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        items: cities
            .map(
              (city) =>
                  DropdownMenuItem<String>(value: city, child: Text(city)),
            )
            .toList(),
        onChanged: enabled ? onChanged : null,
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'Please select your city';
          }
          return null;
        },
      ),
    );
  }
}

// ============================================================================
// PHOTO SOURCE SHEET
// ============================================================================

class _PhotoSourceSheet extends StatelessWidget {
  const _PhotoSourceSheet({required this.onGallery, required this.onCamera});

  final VoidCallback onGallery;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,

      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,

        radius: 30,
        blur: 30,

        margin: const EdgeInsets.all(12),

        padding: const EdgeInsets.fromLTRB(17, 11, 17, 18),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: <Widget>[
            Container(
              width: 43,
              height: 4,

              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),

                color: AppColors.customerTextMuted.withValues(alpha: 0.30),
              ),
            ),

            const SizedBox(height: 15),

            Text(
              'Choose Profile Photo',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 12),

            _PhotoSourceOption(
              icon: Icons.photo_library_outlined,
              title: 'Choose from gallery',
              subtitle: 'Select an existing photo',
              onTap: onGallery,
            ),

            const SizedBox(height: 8),

            _PhotoSourceOption(
              icon: Icons.photo_camera_outlined,
              title: 'Take a photo',
              subtitle: 'Use your front camera',
              onTap: onCamera,
            ),
          ],
        ),
      ),
    );
  }
}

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
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,

      onTap: onTap,

      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),

      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),

            child: Icon(icon, size: 18, color: AppColors.customerPrimary),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13,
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
            size: 19,
            color: AppColors.customerTextMuted,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// BOTTOM SAVE
// ============================================================================

class _BottomSaveSection extends StatelessWidget {
  const _BottomSaveSection({
    required this.isLoading,
    required this.isPickingPhoto,
    required this.onPressed,
  });

  final bool isLoading;
  final bool isPickingPhoto;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final loading = isLoading || isPickingPhoto;
    final buttonText = isPickingPhoto
        ? 'Processing Photo...'
        : isLoading
        ? 'Saving Profile...'
        : 'Save Profile';

    return ServlyCustomerBottomAction(
      child: ServlyCustomerPrimaryButton(
        label: buttonText,
        icon: Icons.check_rounded,
        enabled: onPressed != null,
        loading: loading,
        onPressed: onPressed ?? () {},
      ),
    );
  }
}
