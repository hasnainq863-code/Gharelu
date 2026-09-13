import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/discovery_map_state.dart';
import '../../domain/entities/worker_discovery_presence.dart';

const _openFreeMapStyle = 'https://tiles.openfreemap.org/styles/positron';
const _customerIcon = 'servly-customer';
const _workerIcon = 'servly-worker';
const _selectedWorkerIcon = 'servly-worker-selected';

class InstantWorkerDiscoveryMap extends StatefulWidget {
  const InstantWorkerDiscoveryMap({
    required this.customerLatitude,
    required this.customerLongitude,
    required this.workers,
    required this.radiusKm,
    required this.selectedWorkerId,
    required this.onWorkerTap,
    super.key,
  });

  final double customerLatitude;
  final double customerLongitude;
  final List<NearbyWorkerPresence> workers;
  final double radiusKm;
  final String? selectedWorkerId;
  final ValueChanged<String> onWorkerTap;

  @override
  State<InstantWorkerDiscoveryMap> createState() =>
      _InstantWorkerDiscoveryMapState();
}

class _InstantWorkerDiscoveryMapState extends State<InstantWorkerDiscoveryMap> {
  MapLibreMapController? _controller;
  Fill? _radiusFill;
  Fill? _radarSweepFill;
  Symbol? _customerSymbol;

  static const Duration _ambientFrameInterval = Duration(milliseconds: 180);

  Timer? _ambientTimer;
  bool _ambientUpdateQueued = false;
  final Map<String, Symbol> _workerSymbols = <String, Symbol>{};
  Map<String, DiscoveryMapWorker> _renderedWorkers =
      const <String, DiscoveryMapWorker>{};
  Future<void> _annotationQueue = Future<void>.value();

  bool _styleLoaded = false;
  bool _disposed = false;
  bool _programmaticCamera = true;
  bool _followSuppressed = false;
  String? _renderedSelectedWorkerId;

  LatLng get _customer =>
      LatLng(widget.customerLatitude, widget.customerLongitude);

  @override
  void didUpdateWidget(covariant InstantWorkerDiscoveryMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _queueReconciliation();

    if (oldWidget.selectedWorkerId != widget.selectedWorkerId) {
      unawaited(_frameSelection());
    } else if (oldWidget.radiusKm != widget.radiusKm && !_followSuppressed) {
      unawaited(_frameCoverage());
    }
  }

  void _onMapCreated(MapLibreMapController controller) {
    _controller = controller;
    controller.onSymbolTapped.add(_onSymbolTapped);
  }

  Future<void> _onStyleLoaded() async {
    _ambientTimer?.cancel();
    _styleLoaded = true;
    _radiusFill = null;
    _radarSweepFill = null;
    _customerSymbol = null;
    _workerSymbols.clear();
    _renderedWorkers = const <String, DiscoveryMapWorker>{};

    final controller = _controller;
    if (controller == null) return;

    try {
      await Future.wait(<Future<void>>[
        controller.addImage(
          _customerIcon,
          await _DiscoveryMarkerCache.customer,
        ),
        controller.addImage(_workerIcon, await _DiscoveryMarkerCache.worker),
        controller.addImage(
          _selectedWorkerIcon,
          await _DiscoveryMarkerCache.selectedWorker,
        ),
      ]);
      await _reconcileAnnotations();
      await _frameCoverage();
      _startAmbientAnimation();
    } catch (_) {
      _programmaticCamera = false;
    }
  }

  void _queueReconciliation() {
    _annotationQueue = _annotationQueue
        .then((_) => _reconcileAnnotations())
        .catchError((_) {});
  }

  void _startAmbientAnimation() {
    _ambientTimer?.cancel();

    _ambientTimer = Timer.periodic(
      _ambientFrameInterval,
      (_) => _queueAmbientVisuals(),
    );

    _queueAmbientVisuals();
  }

  void _queueAmbientVisuals() {
    if (_disposed ||
        !_styleLoaded ||
        _ambientUpdateQueued ||
        _controller == null ||
        _radiusFill == null) {
      return;
    }

    _ambientUpdateQueued = true;

    _annotationQueue = _annotationQueue
        .then((_) => _updateAmbientVisuals())
        .catchError((_) {})
        .whenComplete(() {
          _ambientUpdateQueued = false;
        });
  }

  Future<void> _updateAmbientVisuals() async {
    final controller = _controller;
    final radiusFill = _radiusFill;

    if (_disposed ||
        !_styleLoaded ||
        controller == null ||
        radiusFill == null) {
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;

    final pulsePhase = (nowMs % 2400) / 2400.0;
    final pulse = (math.sin(pulsePhase * 2 * math.pi) + 1.0) / 2.0;
    final radiusOpacity = 0.075 + (0.03 * pulse);

    final sweepPhase = (nowMs % 3400) / 3400.0;
    final sweepBearing = sweepPhase * 2 * math.pi;

    final sweep = radarSectorPolygon(
      center: _customer,
      radiusKm: widget.radiusKm * 0.96,
      centerBearingRadians: sweepBearing,
      sweepRadians: math.pi / 5,
    );

    await controller.updateFill(
      radiusFill,
      FillOptions(fillOpacity: radiusOpacity),
    );

    if (_radarSweepFill == null) {
      _radarSweepFill = await controller.addFill(
        FillOptions(
          geometry: <List<LatLng>>[sweep],
          fillColor: '#32BFD1',
          fillOpacity: 0.04,
        ),
      );
    } else {
      await controller.updateFill(
        _radarSweepFill!,
        FillOptions(geometry: <List<LatLng>>[sweep], fillOpacity: 0.04),
      );
    }
  }

  Future<void> _reconcileAnnotations() async {
    final controller = _controller;
    if (_disposed || !_styleLoaded || controller == null) return;

    final polygon = radiusPolygon(center: _customer, radiusKm: widget.radiusKm);
    if (_radiusFill == null) {
      _radiusFill = await controller.addFill(
        FillOptions(
          geometry: <List<LatLng>>[polygon],
          fillColor: '#32BFD1',
          fillOpacity: 0.09,
          fillOutlineColor: '#1D8FA7',
        ),
      );
    } else {
      await controller.updateFill(
        _radiusFill!,
        FillOptions(geometry: <List<LatLng>>[polygon]),
      );
    }

    if (_customerSymbol == null) {
      _customerSymbol = await controller.addSymbol(
        SymbolOptions(
          geometry: _customer,
          iconImage: _customerIcon,
          iconSize: 0.72,
          iconAnchor: 'center',
          zIndex: 3,
        ),
      );
    } else if (_customerSymbol!.options.geometry != _customer) {
      await controller.updateSymbol(
        _customerSymbol!,
        SymbolOptions(geometry: _customer),
      );
    }

    final next = <String, DiscoveryMapWorker>{};
    for (final worker in widget.workers) {
      final snapshot = DiscoveryMapWorker(
        workerId: worker.workerId,
        latitude: worker.latitude,
        longitude: worker.longitude,
      );
      if (snapshot.hasValidCoordinate) {
        next[snapshot.workerId] = snapshot;
      }
    }

    final diff = DiscoveryWorkerReconciliation.between(
      previous: _renderedWorkers,
      next: next,
    );

    for (final workerId in diff.removedWorkerIds) {
      final symbol = _workerSymbols.remove(workerId);
      if (symbol != null) await controller.removeSymbol(symbol);
    }

    for (final entry in diff.updated.entries) {
      final symbol = _workerSymbols[entry.key];
      if (symbol != null) {
        await controller.updateSymbol(
          symbol,
          SymbolOptions(
            geometry: LatLng(entry.value.latitude, entry.value.longitude),
          ),
        );
      }
    }

    for (final entry in diff.added.entries) {
      _workerSymbols[entry.key] = await controller.addSymbol(
        SymbolOptions(
          geometry: LatLng(entry.value.latitude, entry.value.longitude),
          iconImage: entry.key == widget.selectedWorkerId
              ? _selectedWorkerIcon
              : _workerIcon,
          iconSize: 0.72,
          iconAnchor: 'center',
          zIndex: entry.key == widget.selectedWorkerId ? 4 : 2,
        ),
        <String, dynamic>{'workerId': entry.key},
      );
    }

    final selectionChanges = <String?>{
      _renderedSelectedWorkerId,
      widget.selectedWorkerId,
    };
    for (final workerId in selectionChanges.whereType<String>()) {
      final symbol = _workerSymbols[workerId];
      if (symbol != null) {
        final selected = workerId == widget.selectedWorkerId;
        await controller.updateSymbol(
          symbol,
          SymbolOptions(
            iconImage: selected ? _selectedWorkerIcon : _workerIcon,
            zIndex: selected ? 4 : 2,
          ),
        );
      }
    }

    _renderedWorkers = Map<String, DiscoveryMapWorker>.unmodifiable(next);
    _renderedSelectedWorkerId = widget.selectedWorkerId;
  }

  void _onSymbolTapped(Symbol symbol) {
    final workerId = symbol.data?['workerId'] as String?;
    if (workerId != null && workerId.isNotEmpty) {
      widget.onWorkerTap(workerId);
    }
  }

  void _onCameraMove(CameraPosition _) {
    if (_programmaticCamera || _followSuppressed || !mounted) return;
    setState(() => _followSuppressed = true);
  }

  Future<void> _animateCamera(CameraUpdate update) async {
    final controller = _controller;
    if (controller == null || !_styleLoaded) return;
    _programmaticCamera = true;
    try {
      await controller.animateCamera(
        update,
        duration: const Duration(milliseconds: 520),
      );
    } catch (_) {
      // Map camera failure never blocks offers.
    } finally {
      _programmaticCamera = false;
    }
  }

  Future<void> _frameCoverage() async {
    if (_followSuppressed) return;
    final points = radiusPolygon(center: _customer, radiusKm: widget.radiusKm);
    for (final worker in widget.workers) {
      final point = DiscoveryMapWorker(
        workerId: worker.workerId,
        latitude: worker.latitude,
        longitude: worker.longitude,
      );
      if (point.hasValidCoordinate) {
        points.add(LatLng(point.latitude, point.longitude));
      }
    }
    await _animateCamera(_boundsUpdate(points, bottom: 230));
  }

  Future<void> _frameSelection() async {
    final workerId = widget.selectedWorkerId;
    if (workerId == null) return;
    final worker = widget.workers
        .where((item) => item.workerId == workerId)
        .firstOrNull;
    if (worker == null) return;

    await _animateCamera(
      _boundsUpdate(<LatLng>[
        _customer,
        LatLng(worker.latitude, worker.longitude),
      ], bottom: 230),
    );
  }

  Future<void> _recenter() async {
    if (mounted) setState(() => _followSuppressed = false);
    if (widget.selectedWorkerId != null) {
      await _frameSelection();
    } else {
      await _frameCoverage();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ambientTimer?.cancel();
    _ambientTimer = null;
    _controller?.onSymbolTapped.remove(_onSymbolTapped);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: MapLibreMap(
            initialCameraPosition: CameraPosition(
              target: _customer,
              zoom: 13.1,
            ),
            styleString: _openFreeMapStyle,
            onMapCreated: _onMapCreated,
            onStyleLoadedCallback: _onStyleLoaded,
            onCameraMove: _onCameraMove,
            myLocationEnabled: false,
            compassEnabled: true,
          ),
        ),
        if (_followSuppressed)
          Positioned(
            right: 14,
            bottom: 190,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 20,
              onTap: _recenter,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.my_location_rounded,
                    size: 17,
                    color: AppColors.customerPrimary,
                  ),
                  SizedBox(width: 6),
                  Text('Recenter'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class ScheduledSearchRadiusMap extends StatefulWidget {
  const ScheduledSearchRadiusMap({
    required this.customerLatitude,
    required this.customerLongitude,
    required this.radiusKm,
    super.key,
  });

  final double customerLatitude;
  final double customerLongitude;
  final double radiusKm;

  @override
  State<ScheduledSearchRadiusMap> createState() =>
      _ScheduledSearchRadiusMapState();
}

class _ScheduledSearchRadiusMapState extends State<ScheduledSearchRadiusMap> {
  static const Duration _scheduledVisualFrameInterval = Duration(
    milliseconds: 150,
  );
  static const Duration _scheduledVisualStepDuration = Duration(seconds: 15);
  static const double _scheduledVisualMaxRadiusKm = 10;

  MapLibreMapController? _controller;
  Fill? _fill;
  Timer? _visualTimer;
  Future<void> _renderQueue = Future<void>.value();

  bool _styleLoaded = false;
  bool _disposed = false;
  bool _visualUpdateQueued = false;

  late double _visualRadiusKm;
  late double _stepStartRadiusKm;
  late double _stepTargetRadiusKm;
  late DateTime _stepStartedAt;

  LatLng get _customer =>
      LatLng(widget.customerLatitude, widget.customerLongitude);

  @override
  void initState() {
    super.initState();

    _resetVisualStep(widget.radiusKm);

    _visualTimer = Timer.periodic(
      _scheduledVisualFrameInterval,
      (_) => _tickVisualFrame(),
    );
  }

  @override
  void didUpdateWidget(covariant ScheduledSearchRadiusMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.radiusKm != widget.radiusKm) {
      _resetVisualStep(widget.radiusKm);
      _queueVisualFrame();

      if (_styleLoaded) {
        unawaited(_animateCameraToStepTarget());
      }
    }
  }

  void _resetVisualStep(double checkpointRadiusKm) {
    _visualRadiusKm = checkpointRadiusKm;
    _stepStartRadiusKm = checkpointRadiusKm;
    _stepTargetRadiusKm = math.min(
      checkpointRadiusKm + 1,
      _scheduledVisualMaxRadiusKm,
    );
    _stepStartedAt = DateTime.now();
  }

  void _tickVisualFrame() {
    if (_disposed) {
      return;
    }

    if (_stepTargetRadiusKm > _stepStartRadiusKm) {
      final elapsedMs = DateTime.now()
          .difference(_stepStartedAt)
          .inMilliseconds;

      var progress = elapsedMs / _scheduledVisualStepDuration.inMilliseconds;

      if (progress < 0) {
        progress = 0;
      } else if (progress > 1) {
        progress = 1;
      }

      _visualRadiusKm =
          _stepStartRadiusKm +
          ((_stepTargetRadiusKm - _stepStartRadiusKm) * progress);
    } else {
      _visualRadiusKm = _scheduledVisualMaxRadiusKm;
    }

    _queueVisualFrame();
  }

  void _queueVisualFrame() {
    if (_disposed ||
        !_styleLoaded ||
        _visualUpdateQueued ||
        _controller == null) {
      return;
    }

    _visualUpdateQueued = true;

    _renderQueue = _renderQueue
        .then((_) => _renderVisualFrame())
        .catchError((_) {})
        .whenComplete(() {
          _visualUpdateQueued = false;
        });
  }

  Future<void> _styleReady() async {
    _styleLoaded = true;
    _fill = null;

    await _renderVisualFrame();
    await _animateCameraToStepTarget();
  }

  Future<void> _renderVisualFrame() async {
    final controller = _controller;

    if (_disposed || !_styleLoaded || controller == null) {
      return;
    }

    final geometry = <List<LatLng>>[
      radiusPolygon(center: _customer, radiusKm: _visualRadiusKm),
    ];

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final pulsePhase = (nowMs % 2600) / 2600.0;
    final pulse = (math.sin(pulsePhase * 2 * math.pi) + 1.0) / 2.0;
    final fillOpacity = 0.085 + (0.025 * pulse);

    if (_fill == null) {
      _fill = await controller.addFill(
        FillOptions(
          geometry: geometry,
          fillColor: '#32BFD1',
          fillOpacity: fillOpacity,
          fillOutlineColor: '#1D8FA7',
        ),
      );
    } else {
      await controller.updateFill(
        _fill!,
        FillOptions(geometry: geometry, fillOpacity: fillOpacity),
      );
    }
  }

  Future<void> _animateCameraToStepTarget() async {
    final controller = _controller;

    if (_disposed ||
        !_styleLoaded ||
        controller == null ||
        _stepTargetRadiusKm <= _stepStartRadiusKm) {
      return;
    }

    final targetGeometry = radiusPolygon(
      center: _customer,
      radiusKm: _stepTargetRadiusKm,
    );

    final elapsedMs = DateTime.now().difference(_stepStartedAt).inMilliseconds;
    var remainingMs = _scheduledVisualStepDuration.inMilliseconds - elapsedMs;

    if (remainingMs < 300) {
      remainingMs = 300;
    }

    try {
      await controller.animateCamera(
        _boundsUpdate(targetGeometry, bottom: 48),
        duration: Duration(milliseconds: remainingMs),
      );
    } catch (_) {
      // An interrupted camera animation must never block visual search motion.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _visualTimer?.cancel();
    _visualTimer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 25,
      blur: 22,
      padding: const EdgeInsets.all(6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 225,
          child: MapLibreMap(
            initialCameraPosition: CameraPosition(
              target: _customer,
              zoom: 12.8,
            ),
            styleString: _openFreeMapStyle,
            onMapCreated: (controller) => _controller = controller,
            onStyleLoadedCallback: _styleReady,
            myLocationEnabled: false,
            scrollGesturesEnabled: false,
            zoomGesturesEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            compassEnabled: false,
          ),
        ),
      ),
    );
  }
}

CameraUpdate _boundsUpdate(List<LatLng> points, {required double bottom}) {
  var south = points.first.latitude;
  var north = points.first.latitude;
  var west = points.first.longitude;
  var east = points.first.longitude;
  for (final point in points.skip(1)) {
    south = math.min(south, point.latitude);
    north = math.max(north, point.latitude);
    west = math.min(west, point.longitude);
    east = math.max(east, point.longitude);
  }
  if ((north - south).abs() < 0.0008 && (east - west).abs() < 0.0008) {
    return CameraUpdate.newLatLngZoom(points.first, 15.3);
  }
  return CameraUpdate.newLatLngBounds(
    LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    ),
    left: 42,
    top: 70,
    right: 42,
    bottom: bottom,
  );
}

List<LatLng> radarSectorPolygon({
  required LatLng center,
  required double radiusKm,
  required double centerBearingRadians,
  required double sweepRadians,
}) {
  const earthRadiusKm = 6371.0088;
  const segmentCount = 8;

  final angularDistance = radiusKm / earthRadiusKm;
  final latitude = center.latitude * math.pi / 180;
  final longitude = center.longitude * math.pi / 180;
  final startBearing = centerBearingRadians - (sweepRadians / 2);

  return <LatLng>[
    center,
    for (var index = 0; index <= segmentCount; index += 1)
      _radiusPoint(
        latitude,
        longitude,
        angularDistance,
        startBearing + (sweepRadians * index / segmentCount),
      ),
    center,
  ];
}

List<LatLng> radiusPolygon({required LatLng center, required double radiusKm}) {
  const earthRadiusKm = 6371.0088;
  const pointCount = 48;
  final angularDistance = radiusKm / earthRadiusKm;
  final latitude1 = center.latitude * math.pi / 180;
  final longitude1 = center.longitude * math.pi / 180;
  return <LatLng>[
    for (var index = 0; index <= pointCount; index += 1)
      _radiusPoint(
        latitude1,
        longitude1,
        angularDistance,
        2 * math.pi * index / pointCount,
      ),
  ];
}

LatLng _radiusPoint(
  double latitude,
  double longitude,
  double distance,
  double bearing,
) {
  final latitude2 = math.asin(
    math.sin(latitude) * math.cos(distance) +
        math.cos(latitude) * math.sin(distance) * math.cos(bearing),
  );
  final longitude2 =
      longitude +
      math.atan2(
        math.sin(bearing) * math.sin(distance) * math.cos(latitude),
        math.cos(distance) - math.sin(latitude) * math.sin(latitude2),
      );
  return LatLng(latitude2 * 180 / math.pi, longitude2 * 180 / math.pi);
}

class _DiscoveryMarkerCache {
  _DiscoveryMarkerCache._();

  static final Future<Uint8List> customer = _marker(
    fill: const ui.Color(0xFF167DB5),
    selected: false,
    customer: true,
  );
  static final Future<Uint8List> worker = _marker(
    fill: const ui.Color(0xFF0E9BAD),
    selected: false,
    customer: false,
  );
  static final Future<Uint8List> selectedWorker = _marker(
    fill: const ui.Color(0xFF087F96),
    selected: true,
    customer: false,
  );

  static Future<Uint8List> _marker({
    required ui.Color fill,
    required bool selected,
    required bool customer,
  }) async {
    const size = 72.0;
    const center = ui.Offset(size / 2, size / 2);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    if (selected) {
      canvas.drawCircle(
        center,
        33,
        ui.Paint()..color = const ui.Color(0x6632BFD1),
      );
    }
    canvas.drawCircle(
      center,
      selected ? 28 : 25,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.drawCircle(center, selected ? 24 : 21, ui.Paint()..color = fill);

    final glyph = ui.Paint()
      ..color = const ui.Color(0xFFFFFFFF)
      ..style = ui.PaintingStyle.fill;
    if (customer) {
      canvas.drawCircle(center, 8, glyph);
      canvas.drawCircle(center, 3.5, ui.Paint()..color = fill);
    } else {
      canvas.drawCircle(const ui.Offset(36, 29), 6.5, glyph);
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          const ui.Rect.fromLTWH(26, 37, 20, 14),
          const ui.Radius.circular(8),
        ),
        glyph,
      );
      canvas.drawCircle(
        const ui.Offset(54, 19),
        7,
        ui.Paint()..color = const ui.Color(0xFF32BFD1),
      );
      final check = ui.Path()
        ..moveTo(50.5, 19)
        ..lineTo(53, 21.5)
        ..lineTo(57.5, 16.5);
      canvas.drawPath(
        check,
        ui.Paint()
          ..color = const ui.Color(0xFFFFFFFF)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = ui.StrokeCap.round,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) {
      throw StateError('Unable to create map marker.');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}
