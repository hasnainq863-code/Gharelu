import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:maplibre_gl/maplibre_gl.dart' as ml;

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

  // Keep the existing public contract so Customer/Worker screens do not need
  // to change in this targeted Phase-1 repair. No GoogleMap widget is created.
  final gmaps.LatLng? destination;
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
  static const String _openFreeMapStyle =
      'https://tiles.openfreemap.org/styles/liberty';

  static const Duration _mapAnimationWriteInterval = Duration(
    milliseconds: 100,
  );

  late final AnimationController _animationController;

  ml.MapLibreMapController? _mapController;
  ml.Circle? _destinationCircle;
  ml.Circle? _workerCircle;
  ml.Line? _routeLine;

  TrackingGeoPoint? _renderedPoint;
  TrackingGeoPoint? _animationFrom;
  TrackingGeoPoint? _animationTo;
  double? _renderedHeading;
  double? _headingFrom;
  double? _headingTo;
  DateTime? _lastTargetUpdatedAt;
  DateTime? _lastMapAnnotationWriteAt;

  bool _initialCameraApplied = false;
  bool _programmaticCameraMove = false;
  bool _userMovedCamera = false;
  bool _styleLoaded = false;
  bool _disposed = false;

  Future<void> _annotationQueue = Future<void>.value();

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

    if (oldWidget.isStale != widget.isStale ||
        oldWidget.destination?.latitude != widget.destination?.latitude ||
        oldWidget.destination?.longitude != widget.destination?.longitude ||
        oldWidget.routePoints != widget.routePoints) {
      _scheduleAnnotationReconcile(force: true);
    }

    if (oldWidget.padding != widget.padding) {
      final controller = _mapController;
      if (_styleLoaded && controller != null) {
        unawaited(controller.updateContentInsets(widget.padding, false));
      }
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
    if (location == null) return;

    _renderedPoint = TrackingGeoPoint(location.latitude, location.longitude);
    _renderedHeading = location.heading;
    _lastTargetUpdatedAt = location.updatedAt;
  }

  void _animateTo(WorkerLocation location) {
    final target = TrackingGeoPoint(location.latitude, location.longitude);
    if (!target.isValid) return;

    final current = _renderedPoint;
    _lastTargetUpdatedAt = location.updatedAt;

    if (current == null) {
      setState(() {
        _renderedPoint = target;
        _renderedHeading = location.heading;
      });
      _scheduleAnnotationReconcile(force: true);
      return;
    }

    final duration = TrackingInterpolation.duration(from: current, to: target);
    if (duration == Duration.zero) {
      _animationController.stop();
      setState(() {
        _renderedPoint = target;
        _renderedHeading = location.heading;
      });
      _scheduleAnnotationReconcile(force: true);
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
    if (!mounted || from == null || to == null) return;

    final progress = Curves.easeOutCubic.transform(_animationController.value);

    setState(() {
      _renderedPoint = TrackingInterpolation.position(from, to, progress);
      _renderedHeading = TrackingInterpolation.heading(
        _headingFrom,
        _headingTo,
        progress,
      );
    });

    // Keep the existing local interpolation, but bound native annotation
    // updates to ~10 fps so the platform channel is not flooded.
    _scheduleAnnotationReconcile();
  }

  void _onMapCreated(ml.MapLibreMapController controller) {
    _mapController = controller;
  }

  Future<void> _onStyleLoaded() async {
    if (_disposed) return;

    _styleLoaded = true;
    _destinationCircle = null;
    _workerCircle = null;
    _routeLine = null;

    final controller = _mapController;
    if (controller == null) return;

    try {
      await controller.updateContentInsets(widget.padding, false);
      await _reconcileAnnotations();
    } catch (_) {
      // Rendering failure must not crash the booking lifecycle.
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_fitJourney());
      }
    });
  }

  void _scheduleAnnotationReconcile({bool force = false}) {
    if (_disposed || !_styleLoaded) return;

    final now = DateTime.now();
    final previous = _lastMapAnnotationWriteAt;

    if (!force &&
        previous != null &&
        now.difference(previous) < _mapAnimationWriteInterval) {
      return;
    }

    _lastMapAnnotationWriteAt = now;

    _annotationQueue = _annotationQueue
        .then((_) => _reconcileAnnotations())
        .catchError((Object _) {
          // A transient map annotation error must not crash tracking.
        });
  }

  Future<void> _reconcileAnnotations() async {
    if (_disposed || !_styleLoaded) return;

    final controller = _mapController;
    if (controller == null) return;

    final destination = _destinationLatLng;
    final worker = _renderedPoint == null
        ? null
        : ml.LatLng(_renderedPoint!.latitude, _renderedPoint!.longitude);

    if (destination == null) {
      final existing = _destinationCircle;
      if (existing != null) {
        await controller.removeCircle(existing);
        _destinationCircle = null;
      }
    } else {
      final options = ml.CircleOptions(
        geometry: destination,
        circleRadius: 9,
        circleColor: '#F59E0B',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
        circleOpacity: 0.96,
      );

      if (_destinationCircle == null) {
        _destinationCircle = await controller.addCircle(options);
      } else {
        await controller.updateCircle(_destinationCircle!, options);
      }
    }

    if (worker == null) {
      final existing = _workerCircle;
      if (existing != null) {
        await controller.removeCircle(existing);
        _workerCircle = null;
      }
    } else {
      final workerColor = widget.isStale
          ? '#78909C'
          : _colorToHex(
              widget.customerStyle
                  ? AppColors.customerPrimary
                  : AppColors.primary,
            );

      final options = ml.CircleOptions(
        geometry: worker,
        circleRadius: 10,
        circleColor: workerColor,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
        circleOpacity: widget.isStale ? 0.76 : 0.98,
      );

      if (_workerCircle == null) {
        _workerCircle = await controller.addCircle(options);
      } else {
        await controller.updateCircle(_workerCircle!, options);
      }
    }

    final route = widget.routePoints
        .where((point) => point.isValid)
        .map((point) => ml.LatLng(point.latitude, point.longitude))
        .toList(growable: false);

    if (route.length < 2) {
      final existing = _routeLine;
      if (existing != null) {
        await controller.removeLine(existing);
        _routeLine = null;
      }
    } else {
      final accent = widget.customerStyle
          ? AppColors.customerPrimary
          : AppColors.primary;

      final options = ml.LineOptions(
        geometry: route,
        lineColor: _colorToHex(accent),
        lineWidth: 5,
        lineOpacity: 0.90,
        lineJoin: 'round',
      );

      if (_routeLine == null) {
        _routeLine = await controller.addLine(options);
      } else {
        await controller.updateLine(_routeLine!, options);
      }
    }
  }

  ml.LatLng? get _destinationLatLng {
    final destination = widget.destination;
    if (destination == null) return null;

    return ml.LatLng(destination.latitude, destination.longitude);
  }

  Future<void> _fitJourney() async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded || _disposed) return;

    final worker = _renderedPoint;
    final destination = _destinationLatLng;

    _programmaticCameraMove = true;

    try {
      if (worker != null && destination != null) {
        final latitudeDelta = (worker.latitude - destination.latitude).abs();
        final longitudeDelta = (worker.longitude - destination.longitude).abs();

        if (latitudeDelta < 0.00005 && longitudeDelta < 0.00005) {
          await controller.animateCamera(
            ml.CameraUpdate.newLatLngZoom(destination, 16),
            duration: const Duration(milliseconds: 480),
          );
        } else {
          await controller.animateCamera(
            ml.CameraUpdate.newLatLngBounds(
              ml.LatLngBounds(
                southwest: ml.LatLng(
                  math.min(worker.latitude, destination.latitude),
                  math.min(worker.longitude, destination.longitude),
                ),
                northeast: ml.LatLng(
                  math.max(worker.latitude, destination.latitude),
                  math.max(worker.longitude, destination.longitude),
                ),
              ),
              left: 72 + widget.padding.left,
              top: 72 + widget.padding.top,
              right: 72 + widget.padding.right,
              bottom: 72 + widget.padding.bottom,
            ),
            duration: const Duration(milliseconds: 480),
          );
        }
      } else {
        final target = worker == null
            ? destination
            : ml.LatLng(worker.latitude, worker.longitude);

        if (target != null) {
          await controller.animateCamera(
            ml.CameraUpdate.newLatLngZoom(target, 15.5),
            duration: const Duration(milliseconds: 480),
          );
        }
      }

      if (mounted) {
        setState(() {
          _initialCameraApplied = true;
          _userMovedCamera = false;
        });
      }
    } catch (_) {
      // Map camera failure must never crash or stop the live booking.
    } finally {
      if (mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        _programmaticCameraMove = false;
      }
    }
  }

  void _onCameraMove(ml.CameraPosition _) {
    if (_programmaticCameraMove || _userMovedCamera || !mounted) return;

    setState(() {
      _userMovedCamera = true;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _animationController.dispose();

    // maplibre_gl owns the native platform-view lifecycle.
    _mapController = null;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final worker = _renderedPoint;
    final destination = _destinationLatLng;
    final initial = worker != null
        ? ml.LatLng(worker.latitude, worker.longitude)
        : destination ?? const ml.LatLng(33.6844, 73.0479);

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
            child: ml.MapLibreMap(
              initialCameraPosition: ml.CameraPosition(
                target: initial,
                zoom: 15.2,
              ),
              styleString: _openFreeMapStyle,
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
              onCameraMove: _onCameraMove,
              myLocationEnabled: false,
              compassEnabled: true,
              rotateGesturesEnabled: true,
              scrollGesturesEnabled: true,
              zoomGesturesEnabled: true,
              tiltGesturesEnabled: false,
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

  String _colorToHex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
