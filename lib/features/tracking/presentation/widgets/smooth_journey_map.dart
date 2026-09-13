import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/design_system/design_system.dart';
import '../../domain/entities/worker_location.dart';
import '../../domain/presentation/tracking_geo.dart';
import '../../domain/presentation/tracking_interpolation.dart';

class SmoothJourneyMap extends StatefulWidget {
  const SmoothJourneyMap({
    required this.destination,
    required this.workerLocation,
    required this.isStale,
    required this.customerStyle,
    this.fullScreen = false,
    this.padding = EdgeInsets.zero,
    this.routePoints = const <TrackingGeoPoint>[],
    super.key,
  });

  final LatLng? destination;
  final WorkerLocation? workerLocation;
  final bool isStale;
  final bool customerStyle;
  final bool fullScreen;
  final EdgeInsets padding;
  final List<TrackingGeoPoint> routePoints;

  @override
  State<SmoothJourneyMap> createState() => _SmoothJourneyMapState();
}

class _SmoothJourneyMapState extends State<SmoothJourneyMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;

  GoogleMapController? _mapController;
  TrackingGeoPoint? _renderedPoint;
  TrackingGeoPoint? _animationFrom;
  TrackingGeoPoint? _animationTo;
  double? _renderedHeading;
  double? _headingFrom;
  double? _headingTo;
  DateTime? _lastTargetUpdatedAt;

  bool _initialCameraApplied = false;
  bool _programmaticCameraMove = false;
  bool _userMovedCamera = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(vsync: this)
      ..addListener(_renderAnimationFrame);
    _setInitialWorker(widget.workerLocation);
  }

  @override
  void didUpdateWidget(covariant SmoothJourneyMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final location = widget.workerLocation;
    if (location != null &&
        (_lastTargetUpdatedAt != location.updatedAt ||
            oldWidget.workerLocation?.latitude != location.latitude ||
            oldWidget.workerLocation?.longitude != location.longitude)) {
      _animateTo(location);
    }

    if (!_initialCameraApplied &&
        (location != null || widget.destination != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_fitJourney());
        }
      });
    }
  }

  void _setInitialWorker(WorkerLocation? location) {
    if (location == null) {
      return;
    }

    _renderedPoint = TrackingGeoPoint(location.latitude, location.longitude);
    _renderedHeading = location.heading;
    _lastTargetUpdatedAt = location.updatedAt;
  }

  void _animateTo(WorkerLocation location) {
    final target = TrackingGeoPoint(location.latitude, location.longitude);
    if (!target.isValid) {
      return;
    }

    final current = _renderedPoint;
    _lastTargetUpdatedAt = location.updatedAt;
    if (current == null) {
      setState(() {
        _renderedPoint = target;
        _renderedHeading = location.heading;
      });
      return;
    }

    final duration = TrackingInterpolation.duration(from: current, to: target);
    if (duration == Duration.zero) {
      _animationController.stop();
      setState(() {
        _renderedPoint = target;
        _renderedHeading = location.heading;
      });
      return;
    }

    _animationFrom = current;
    _animationTo = target;
    _headingFrom = _renderedHeading;
    _headingTo = location.heading;
    _animationController.duration = duration;
    _animationController.forward(from: 0);
  }

  void _renderAnimationFrame() {
    final from = _animationFrom;
    final to = _animationTo;
    if (!mounted || from == null || to == null) {
      return;
    }

    final progress = Curves.easeOutCubic.transform(_animationController.value);
    setState(() {
      _renderedPoint = TrackingInterpolation.position(from, to, progress);
      _renderedHeading = TrackingInterpolation.heading(
        _headingFrom,
        _headingTo,
        progress,
      );
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _fitJourney() async {
    final controller = _mapController;
    if (controller == null) {
      return;
    }

    final worker = _renderedPoint;
    final destination = widget.destination;
    _programmaticCameraMove = true;
    try {
      if (worker != null && destination != null) {
        final latitudeDelta = (worker.latitude - destination.latitude).abs();
        final longitudeDelta = (worker.longitude - destination.longitude).abs();
        if (latitudeDelta < 0.00005 && longitudeDelta < 0.00005) {
          await controller.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: destination, zoom: 16),
            ),
          );
        } else {
          await controller.animateCamera(
            CameraUpdate.newLatLngBounds(
              LatLngBounds(
                southwest: LatLng(
                  math.min(worker.latitude, destination.latitude),
                  math.min(worker.longitude, destination.longitude),
                ),
                northeast: LatLng(
                  math.max(worker.latitude, destination.latitude),
                  math.max(worker.longitude, destination.longitude),
                ),
              ),
              72,
            ),
          );
        }
      } else {
        final target = worker == null
            ? destination
            : LatLng(worker.latitude, worker.longitude);
        if (target != null) {
          await controller.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: target, zoom: 15.5),
            ),
          );
        }
      }

      if (mounted) {
        setState(() {
          _initialCameraApplied = true;
          _userMovedCamera = false;
        });
      }
    } finally {
      if (mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        _programmaticCameraMove = false;
      }
    }
  }

  void _onCameraMoveStarted() {
    if (!_programmaticCameraMove && !_userMovedCamera) {
      setState(() {
        _userMovedCamera = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final worker = _renderedPoint;
    final workerLatLng = worker == null
        ? null
        : LatLng(worker.latitude, worker.longitude);
    final destination = widget.destination;
    final initial =
        workerLatLng ?? destination ?? const LatLng(33.6844, 73.0479);
    final accent = widget.customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;
    final recenterBottom = widget.customerStyle
        ? MediaQuery.sizeOf(context).height * 0.43
        : widget.fullScreen
        ? 246.0
        : 14.0;

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: RepaintBoundary(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: initial,
                zoom: 15.2,
              ),
              polylines: <Polyline>{
                if (widget.routePoints.length >= 2)
                  Polyline(
                    polylineId: const PolylineId('journey-route'),
                    points: widget.routePoints
                        .where((point) => point.isValid)
                        .map((point) => LatLng(point.latitude, point.longitude))
                        .toList(growable: false),
                    color: accent,
                    width: 5,
                    geodesic: true,
                    startCap: Cap.roundCap,
                    endCap: Cap.roundCap,
                  ),
              },
              markers: <Marker>{
                if (destination != null)
                  Marker(
                    markerId: const MarkerId('destination'),
                    position: destination,
                    infoWindow: const InfoWindow(title: 'Service location'),
                    icon: BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueOrange,
                    ),
                  ),
                if (workerLatLng != null)
                  Marker(
                    markerId: const MarkerId('worker'),
                    position: workerLatLng,
                    infoWindow: InfoWindow(
                      title: widget.isStale
                          ? 'Worker - last known'
                          : 'Worker - live',
                    ),
                    icon: BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueAzure,
                    ),
                    rotation: _renderedHeading ?? 0,
                    flat: true,
                    anchor: const Offset(0.5, 0.5),
                  ),
              },
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              compassEnabled: true,
              buildingsEnabled: true,
              trafficEnabled: false,
              padding: widget.padding,
              onCameraMoveStarted: _onCameraMoveStarted,
              onMapCreated: (controller) {
                _mapController = controller;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    unawaited(_fitJourney());
                  }
                });
              },
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: recenterBottom,
          child: Material(
            color: Colors.white.withValues(alpha: 0.91),
            elevation: 3,
            shadowColor: accent.withValues(alpha: 0.22),
            shape: const CircleBorder(),
            child: InkWell(
              onTap: _fitJourney,
              customBorder: const CircleBorder(),
              child: Tooltip(
                message: _userMovedCamera
                    ? 'Recenter and resume'
                    : 'Recenter journey',
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: Icon(
                    _userMovedCamera
                        ? Icons.center_focus_strong_rounded
                        : Icons.my_location_rounded,
                    size: 21,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
