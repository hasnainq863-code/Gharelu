import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../data/services/booking_location_service.dart';

class BookingLocationPickerScreen extends StatefulWidget {
  const BookingLocationPickerScreen({this.initialLocation, super.key});

  final BookingLocationResult? initialLocation;

  @override
  State<BookingLocationPickerScreen> createState() =>
      _BookingLocationPickerScreenState();
}

class _BookingLocationPickerScreenState
    extends State<BookingLocationPickerScreen> {
  static const LatLng _defaultTarget = LatLng(33.6844, 73.0479);

  static const String _mapStyle =
      'https://tiles.openfreemap.org/styles/liberty';

  late final BookingLocationService _locationService;

  MapLibreMapController? _mapController;

  late LatLng _cameraTarget;

  BookingLocationResult? _selectedLocation;

  bool _isResolving = false;
  bool _isGettingCurrent = false;
  bool _isCameraMoving = false;
  bool _styleLoaded = false;
  bool _programmaticCamera = false;

  LatLng? _pendingCameraTarget;

  int _resolveVersion = 0;

  @override
  void initState() {
    super.initState();

    _locationService = serviceLocator<BookingLocationService>();

    final initial = widget.initialLocation;

    if (initial != null) {
      _cameraTarget = LatLng(initial.latitude, initial.longitude);

      _selectedLocation = initial;
    } else {
      _cameraTarget = _defaultTarget;
    }
  }

  @override
  void dispose() {
    _resolveVersion += 1;

    // maplibre_gl owns the platform-map lifecycle.
    _mapController = null;

    super.dispose();
  }

  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
  }

  void _onStyleLoaded() {
    _styleLoaded = true;

    final pending = _pendingCameraTarget;

    if (pending != null) {
      _pendingCameraTarget = null;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _moveCameraTo(pending);
        }
      });
    }
  }

  void _onCameraMove(CameraPosition position) {
    _cameraTarget = position.target;

    if (_programmaticCamera) {
      return;
    }

    _resolveVersion += 1;

    if (!_isCameraMoving || _selectedLocation != null) {
      setState(() {
        _isCameraMoving = true;
        _selectedLocation = null;
      });
    }
  }

  void _onCameraIdle() {
    if (!mounted) {
      return;
    }

    setState(() {
      _isCameraMoving = false;
    });

    if (_programmaticCamera) {
      return;
    }

    // The native MapLibre camera is authoritative. Do not depend solely on
    // cached onCameraMove state: a stale cached location would make the fixed
    // pin visually move while the previously detected GPS address survives.
    _resolveNativeCameraTarget();
  }

  Future<void> _resolveNativeCameraTarget() async {
    final controller = _mapController;

    if (controller == null) {
      return;
    }

    try {
      final cameraPosition = await controller.queryCameraPosition();

      if (!mounted || cameraPosition == null) {
        return;
      }

      _cameraTarget = cameraPosition.target;

      await _resolveCameraTarget();
    } catch (_) {
      if (!mounted) {
        return;
      }

      // Keep the cached target as a fallback. On Android the native query is
      // expected to be available, but manual location selection should remain
      // usable even if a platform camera query fails.
      await _resolveCameraTarget();
    }
  }

  Future<void> _resolveCameraTarget() async {
    final target = _cameraTarget;
    final version = ++_resolveVersion;

    setState(() {
      _isResolving = true;
      _selectedLocation = null;
    });

    try {
      final result = await _locationService.getLocationFromCoordinates(
        latitude: target.latitude,
        longitude: target.longitude,
      );

      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _selectedLocation = result;
        _isResolving = false;
      });
    } on BookingLocationException catch (error) {
      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _isResolving = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _isResolving = false;
      });

      _showMessage(
        'Unable to resolve this location. Move the map and try again.',
      );
    }
  }

  Future<void> _moveCameraTo(LatLng target) async {
    final controller = _mapController;

    if (controller == null || !_styleLoaded) {
      _pendingCameraTarget = target;
      return;
    }

    _programmaticCamera = true;

    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: 17),
        ),
        duration: const Duration(milliseconds: 480),
      );
    } catch (_) {
      // Camera animation failure must never prevent manual selection.
    } finally {
      _programmaticCamera = false;
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_isGettingCurrent) {
      return;
    }

    setState(() {
      _isGettingCurrent = true;
    });

    try {
      final result = await _locationService.getCurrentLocation();

      if (!mounted) {
        return;
      }

      final target = LatLng(result.latitude, result.longitude);

      _resolveVersion += 1;

      setState(() {
        _cameraTarget = target;
        _selectedLocation = result;
      });

      await _moveCameraTo(target);
    } on BookingLocationException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to get your current location. You can still choose a point on the map.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGettingCurrent = false;
        });
      }
    }
  }

  Future<void> _confirmLocation() async {
    if (_isCameraMoving || _isResolving || _isGettingCurrent) {
      return;
    }

    final controller = _mapController;

    if (controller == null) {
      _showMessage(
        'The map is still loading. Please wait a moment and try again.',
      );
      return;
    }

    final version = ++_resolveVersion;

    setState(() {
      _isResolving = true;
      _selectedLocation = null;
    });

    try {
      final cameraPosition = await controller.queryCameraPosition();

      if (!mounted || version != _resolveVersion) {
        return;
      }

      final target = cameraPosition?.target ?? _cameraTarget;

      _cameraTarget = target;

      final selected = await _locationService.getLocationFromCoordinates(
        latitude: target.latitude,
        longitude: target.longitude,
      );

      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _selectedLocation = selected;
        _isResolving = false;
      });

      Navigator.pop(context, selected);
    } on BookingLocationException catch (error) {
      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _isResolving = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted || version != _resolveVersion) {
        return;
      }

      setState(() {
        _isResolving = false;
      });

      _showMessage(
        'Unable to confirm this map point. Please move the map and try again.',
      );
    }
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
    final selected = _selectedLocation;

    final busy = _isResolving || _isGettingCurrent || _isCameraMoving;

    final statusTitle = _isGettingCurrent
        ? 'Finding your location'
        : _isCameraMoving
        ? 'Move the pin to the service point'
        : _isResolving
        ? 'Checking this location'
        : selected != null
        ? 'Service location selected'
        : 'Choose service location';

    final statusBody = _isGettingCurrent
        ? 'Getting your current GPS position...'
        : _isCameraMoving
        ? 'The pin stays fixed while you move the map.'
        : _isResolving
        ? 'Finding the address for this point...'
        : selected?.detectedAddress ??
              'Move the map until the pin is exactly where you need the service.';

    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: MapLibreMap(
              initialCameraPosition: CameraPosition(
                target: _cameraTarget,
                zoom: widget.initialLocation == null ? 12.8 : 16.5,
              ),
              styleString: _mapStyle,
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
              onCameraMove: _onCameraMove,
              onCameraIdle: _onCameraIdle,
              trackCameraPosition: true,
              myLocationEnabled: false,
              compassEnabled: true,
            ),
          ),

          // Fixed center pin. The map moves underneath it.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 34),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.customerButton,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.92),
                          width: 3,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppColors.customerPrimary.withValues(
                              alpha: 0.28,
                            ),
                            blurRadius: 22,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    Container(
                      width: 16,
                      height: 5,
                      margin: const EdgeInsets.only(top: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: Colors.black.withValues(alpha: 0.18),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 24,
                blur: 25,
                animateBorder: false,
                padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: ServlyGlassSurface(
                        level: ServlyGlassLevel.customerLiquid,
                        radius: 999,
                        blur: 16,
                        animateBorder: false,
                        padding: EdgeInsets.zero,
                        onTap: () => Navigator.pop(context),
                        child: const Center(
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: AppColors.customerTextPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            'Choose location',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Move the map under the fixed pin',
                            style: TextStyle(
                              color: AppColors.customerTextSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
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

          // Current-location control
          Positioned(
            right: 16,
            bottom: 210,
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: 50,
                height: 50,
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 999,
                  blur: 20,
                  animateBorder: false,
                  padding: EdgeInsets.zero,
                  onTap: _isGettingCurrent ? null : _useCurrentLocation,
                  child: Center(
                    child: Icon(
                      _isGettingCurrent
                          ? Icons.location_searching_rounded
                          : Icons.my_location_rounded,
                      color: AppColors.customerPrimary,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Selection card
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            child: SafeArea(
              top: false,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 27,
                blur: 27,
                animateBorder: false,
                padding: const EdgeInsets.fromLTRB(17, 15, 17, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.customerPrimary.withValues(
                              alpha: 0.09,
                            ),
                          ),
                          child: const Icon(
                            Icons.pin_drop_outlined,
                            color: AppColors.customerPrimary,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                statusTitle,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      color: AppColors.customerTextPrimary,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                statusBody,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.customerTextSecondary,
                                      height: 1.35,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 13),
                    SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: selected != null && !busy
                            ? _confirmLocation
                            : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.customerPrimary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppColors.customerPrimary
                              .withValues(alpha: 0.30),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(17),
                          ),
                        ),
                        icon: Icon(
                          busy
                              ? Icons.location_searching_rounded
                              : Icons.check_circle_outline_rounded,
                        ),
                        label: Text(
                          _isCameraMoving
                              ? 'Move map to choose'
                              : _isResolving
                              ? 'Checking location...'
                              : _isGettingCurrent
                              ? 'Finding location...'
                              : 'Use this location',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
