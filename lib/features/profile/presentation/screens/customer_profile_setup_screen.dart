import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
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

  Future<void> _showPhotoSourceSheet() async {
    if (_isPickingPhoto || _authController.isLoading) {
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
                  subtitle: const Text('Select an existing profile photo'),
                  onTap: () {
                    Navigator.pop(context, ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Take a photo'),
                  subtitle: const Text('Use your front camera'),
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

    // The selected photo is currently only shown as a local preview.
    // Do not save its device path in Firestore.
    // Later it can be uploaded to Supabase Storage and the URL saved.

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isLoading = _authController.isLoading;
    final isBusy = isLoading || _isPickingPhoto;

    final phoneNumber =
        _authController.currentUser?.phoneNumber ?? 'Verified phone number';

    return PopScope(
      canPop: !isBusy,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Complete Your Profile'),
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
                            _ProgressHeader(
                              theme: theme,
                              colorScheme: colorScheme,
                            ),
                            const SizedBox(height: 28),
                            ProfilePhotoPicker(
                              photo: _selectedPhoto,
                              isBusy: isBusy,
                              onPickPressed: _showPhotoSourceSheet,
                              onRemovePressed: _removeProfilePhoto,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Profile photo — Optional',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'You can skip this and add a photo later.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 28),
                            _ProfileSectionCard(
                              title: 'Personal information',
                              subtitle:
                                  'Your name will be shown on bookings and account details.',
                              icon: Icons.person_outline_rounded,
                              children: [
                                TextFormField(
                                  controller: _nameController,
                                  enabled: !isBusy,
                                  validator: _validateName,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: const InputDecoration(
                                    labelText: 'Full name',
                                    hintText: 'Enter your complete name',
                                    prefixIcon: Icon(
                                      Icons.person_outline_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _VerifiedPhoneField(phoneNumber: phoneNumber),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _emailController,
                                  enabled: !isBusy,
                                  validator: _validateEmail,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  decoration: const InputDecoration(
                                    labelText: 'Email — Optional',
                                    hintText: 'name@example.com',
                                    prefixIcon: Icon(Icons.email_outlined),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            _ProfileSectionCard(
                              title: 'Permanent address',
                              subtitle:
                                  'This saved address can automatically fill the complete-location section during a booking. You can still change it for any service.',
                              icon: Icons.home_outlined,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _houseController,
                                        enabled: !isBusy,
                                        validator: (value) {
                                          return _validateRequired(
                                            value,
                                            'Enter house or flat number',
                                          );
                                        },
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        textInputAction: TextInputAction.next,
                                        decoration: const InputDecoration(
                                          labelText: 'House / Flat No.',
                                          hintText: '24-B',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _buildingController,
                                        enabled: !isBusy,
                                        textCapitalization:
                                            TextCapitalization.words,
                                        textInputAction: TextInputAction.next,
                                        decoration: const InputDecoration(
                                          labelText: 'Building — Optional',
                                          hintText: 'Apartment name',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _streetController,
                                  enabled: !isBusy,
                                  validator: (value) {
                                    return _validateRequired(
                                      value,
                                      'Please enter your street',
                                    );
                                  },
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Street',
                                    hintText: 'Street 6 or Main Road',
                                    prefixIcon: Icon(Icons.signpost_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _townSectorController,
                                  enabled: !isBusy,
                                  validator: (value) {
                                    return _validateRequired(
                                      value,
                                      'Enter town, sector or society',
                                    );
                                  },
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Town / Sector / Society',
                                    hintText: 'I-10/2 or Bahria Town',
                                    prefixIcon: Icon(Icons.apartment_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _areaController,
                                  enabled: !isBusy,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Area / Locality — Optional',
                                    hintText: 'Markaz or nearby locality',
                                    prefixIcon: Icon(Icons.map_outlined),
                                  ),
                                ),
                                const SizedBox(height: 16),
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
                                  onChanged: isBusy
                                      ? null
                                      : (value) {
                                          setState(() {
                                            _selectedCity = value;
                                          });
                                        },
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please select your city';
                                    }

                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _landmarkController,
                                  enabled: !isBusy,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                    labelText: 'Landmark — Optional',
                                    hintText: 'Near market, mosque or school',
                                    prefixIcon: Icon(Icons.flag_outlined),
                                  ),
                                  onFieldSubmitted: (_) {
                                    if (!isBusy) {
                                      _saveProfile();
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _BottomSaveSection(
                isLoading: isLoading,
                isPickingPhoto: _isPickingPhoto,
                onPressed: isBusy ? null : _saveProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.theme, required this.colorScheme});

  final ThemeData theme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Text(
            'Final setup',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Let’s set up your customer account',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Add your basic information and permanent address before starting your first booking.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _VerifiedPhoneField extends StatelessWidget {
  const _VerifiedPhoneField({required this.phoneNumber});

  final String phoneNumber;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Phone number',
        prefixIcon: Icon(Icons.phone_outlined),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              phoneNumber,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Verified',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w800,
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
    final colorScheme = Theme.of(context).colorScheme;

    String buttonText = 'Save and Continue';

    if (isPickingPhoto) {
      buttonText = 'Processing Photo...';
    } else if (isLoading) {
      buttonText = 'Saving Profile...';
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: isLoading || isPickingPhoto
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : const Icon(Icons.arrow_forward_rounded),
          label: Text(buttonText),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
        ),
      ),
    );
  }
}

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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: colorScheme.primary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 10),
            Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }
}
