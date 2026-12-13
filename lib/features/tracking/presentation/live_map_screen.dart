import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fmap;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart' as ll;

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/config/env_config.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/loading_skeleton.dart';
import '../../../core/widgets/map_attribution_layer.dart';
import '../../../shared/models/geofence_zone.dart';
import '../../../shared/models/location_point.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../auth/auth_controller.dart';
import '../../dashboard/dashboard_providers.dart';
import '../tracking_providers.dart';
import 'widgets/map_telemetry_overlay.dart';
import 'widgets/stale_location_banner.dart';

enum ActiveMapEngine {
  liveMap, // 100% Free, zero-billing, high-res OpenStreetMap & CartoDB tiles
  googleSdk, // Official Google Maps Android SDK (requires active GCP billing)
}

class LiveMapScreen extends ConsumerStatefulWidget {
  const LiveMapScreen({super.key});

  @override
  ConsumerState<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends ConsumerState<LiveMapScreen> {
  final fmap.MapController _flutterMapController = fmap.MapController();
  gmaps.GoogleMapController? _googleMapController;

  ActiveMapEngine _mapEngine = ActiveMapEngine.liveMap;
  gmaps.MapType _googleMapType = gmaps.MapType.normal;
  bool _showTraffic = true;
  bool _isTracking = true;
  bool _isFlutterMapReady = false;

  bool _hasLocationPermission = false;
  Position? _guardianPosition;
  bool _isLocatingGuardian = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndInitLocation();
    });
  }

  @override
  void dispose() {
    _flutterMapController.dispose();
    _googleMapController?.dispose();
    _googleMapController = null;
    super.dispose();
  }

  Position? _pickLatestPosition(Position? manual, Position? stream) {
    if (manual == null) return stream;
    if (stream == null) return manual;
    return manual.timestamp.isAfter(stream.timestamp) ? manual : stream;
  }

  /// Automatically checks and requests location permission on screen open
  Future<void> _checkAndInitLocation() async {
    try {
      final isServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!isServiceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        if (!mounted) return;
        setState(() => _hasLocationPermission = true);
        final pos = await Geolocator.getLastKnownPosition() ??
            await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 5),
              ),
            );
        if (!mounted) return;
        setState(() => _guardianPosition = pos);
      }
    } catch (_) {}
  }

  /// Explicitly requests location permission and centers camera on guardian's phone
  Future<void> _recenterGuardian() async {
    setState(() => _isLocatingGuardian = true);
    try {
      // 1. Check if device location services (GPS) are on
      final isServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!isServiceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Phone GPS / Location is turned OFF.'),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'Turn ON',
                onPressed: () => Geolocator.openLocationSettings(),
              ),
            ),
          );
        }
        return;
      }

      // 2. Check and prompt runtime permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Location permission is blocked in App Settings.'),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () => Geolocator.openAppSettings(),
              ),
            ),
          );
        }
        return;
      }

      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location permission was denied. Tap button again to allow.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      // Permission granted!
      setState(() => _hasLocationPermission = true);

      // 3. Fetch fresh high-accuracy position
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );

      if (!mounted) return;
      setState(() => _guardianPosition = pos);

      // 4. Animate camera to guardian phone
      if (_mapEngine == ActiveMapEngine.liveMap) {
        if (_isFlutterMapReady) {
          _flutterMapController.move(ll.LatLng(pos.latitude, pos.longitude), 17.0);
        }
      } else if (_googleMapController != null) {
        await _googleMapController!.animateCamera(
          gmaps.CameraUpdate.newCameraPosition(
            gmaps.CameraPosition(
              target: gmaps.LatLng(pos.latitude, pos.longitude),
              zoom: 17.5,
            ),
          ),
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('📍 Centered on your live phone location'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not acquire GPS fix: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLocatingGuardian = false);
      }
    }
  }

  void _recenter(LocationPoint location) {
    if (_mapEngine == ActiveMapEngine.liveMap) {
      if (_isFlutterMapReady) {
        _flutterMapController.move(
          ll.LatLng(location.latitude, location.longitude),
          16.5,
        );
      }
    } else if (_googleMapController != null) {
      _googleMapController!.animateCamera(
        gmaps.CameraUpdate.newCameraPosition(
          gmaps.CameraPosition(
            target: gmaps.LatLng(location.latitude, location.longitude),
            zoom: 17.0,
          ),
        ),
      );
    }
  }

  void _zoom(double delta) {
    if (_mapEngine == ActiveMapEngine.liveMap) {
      if (_isFlutterMapReady) {
        final currentZoom = _flutterMapController.camera.zoom;
        final currentCenter = _flutterMapController.camera.center;
        _flutterMapController.move(currentCenter, (currentZoom + delta).clamp(3.0, 19.0));
      }
    } else if (_googleMapController != null) {
      if (delta > 0) {
        _googleMapController!.animateCamera(gmaps.CameraUpdate.zoomIn());
      } else {
        _googleMapController!.animateCamera(gmaps.CameraUpdate.zoomOut());
      }
    }
  }

  void _cycleGoogleMapType() {
    setState(() {
      if (_mapEngine == ActiveMapEngine.liveMap) {
        if (_googleMapType == gmaps.MapType.normal) {
          _googleMapType = gmaps.MapType.satellite;
        } else if (_googleMapType == gmaps.MapType.satellite) {
          _googleMapType = gmaps.MapType.terrain;
        } else {
          _googleMapType = gmaps.MapType.normal;
        }
      } else {
        if (_googleMapType == gmaps.MapType.normal) {
          _googleMapType = gmaps.MapType.satellite;
        } else if (_googleMapType == gmaps.MapType.satellite) {
          _googleMapType = gmaps.MapType.hybrid;
        } else if (_googleMapType == gmaps.MapType.hybrid) {
          _googleMapType = gmaps.MapType.terrain;
        } else {
          _googleMapType = gmaps.MapType.normal;
        }
      }
    });
    final layerLabel = _mapEngine == ActiveMapEngine.liveMap
        ? switch (_googleMapType) {
            gmaps.MapType.terrain => 'OpenTopoMap Terrain',
            gmaps.MapType.satellite || gmaps.MapType.hybrid => 'CARTO Voyager',
            _ => 'OpenStreetMap',
          }
        : _googleMapType.name.toUpperCase();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Map layer: $layerLabel'),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  void _toggleTraffic() {
    if (_mapEngine == ActiveMapEngine.liveMap) return;
    setState(() => _showTraffic = !_showTraffic);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _showTraffic
              ? 'Live Traffic Overlay: ON'
              : 'Live Traffic Overlay: OFF',
        ),
        duration: const Duration(milliseconds: 1200),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!hasAccess) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.slate900 : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: const IosSafeBackButton(),
          title: Text(
            'Live GPS Tracking',
            style: isDark
                ? AppTypography.cardHeadingDark
                : AppTypography.cardHeadingLight,
          ),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.location_off_rounded,
              title: 'No Smart Cane Linked',
              message:
                  'Pair a Smart Cane or join via a 4-digit Guardian Code to view live GPS location and route history.',
              actionLabel:
                  authState.isAuthenticated ? 'Pair Smart Cane' : 'Sign In',
              onAction: () => context.push(
                authState.isAuthenticated ? '/pair-device' : '/login',
              ),
            ),
          ),
        ),
      );
    }

    final deviceAsync = ref.watch(deviceStreamProvider(activeDeviceId));
    final isDeviceOnline = deviceAsync.asData?.value.isOnline ?? false;

    final locationAsync = ref.watch(
      trackingLocationStreamProvider(activeDeviceId),
    );
    final historyAsync = ref.watch(routeHistoryStreamProvider(activeDeviceId));
    final geofenceAsync = ref.watch(currentGeofenceProvider(activeDeviceId));
    final showHistory = ref.watch(showRouteHistoryProvider);
    final guardianPosStream =
        _isTracking ? ref.watch(guardianLocationStreamProvider).value : null;
    final activeSosEvents = ref.watch(activeSosEventsProvider(activeDeviceId)).value ?? [];

    // Use newest available position by timestamp (stream updates won't be shadowed forever)
    final effectiveGuardianPos =
        _pickLatestPosition(_guardianPosition, guardianPosStream);

    // Auto-follow cane camera safely outside build phase
    ref.listen<AsyncValue<LocationPoint?>>(
      trackingLocationStreamProvider(activeDeviceId),
      (previous, next) {
        final location = next.value;
        if (location == null || !_isTracking) return;

        if (_mapEngine == ActiveMapEngine.liveMap) {
          if (_isFlutterMapReady) {
            _flutterMapController.move(
              ll.LatLng(location.latitude, location.longitude),
              _flutterMapController.camera.zoom,
            );
          }
        } else if (_googleMapController != null) {
          _googleMapController!.animateCamera(
            gmaps.CameraUpdate.newLatLng(
              gmaps.LatLng(location.latitude, location.longitude),
            ),
          );
        }
      },
    );

    return Scaffold(
      backgroundColor: isDark ? AppColors.slate900 : AppColors.appBgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const IosSafeBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Live GPS Tracking',
              style: isDark
                  ? AppTypography.cardHeadingDark
                  : AppTypography.cardHeadingLight,
            ),
            _LiveGpsStatusLine(
              deviceId: activeDeviceId,
              isDeviceOnline: isDeviceOnline,
              isDark: isDark,
            ),
          ],
        ),
        actions: [
          // Engine Switcher (only shown when a Google Maps API key is configured)
          if (EnvConfig.googleMapsApiKey.isNotEmpty)
            IconButton(
              icon: Icon(
                _mapEngine == ActiveMapEngine.liveMap
                    ? Icons.layers_outlined
                    : Icons.g_mobiledata_rounded,
              ),
              tooltip: _mapEngine == ActiveMapEngine.liveMap
                  ? 'Using Live Map (No Billing Required) • Tap for Google SDK'
                  : 'Using Google Maps SDK • Tap for Live Map',
              onPressed: () {
                setState(() {
                  _mapEngine = _mapEngine == ActiveMapEngine.liveMap
                      ? ActiveMapEngine.googleSdk
                      : ActiveMapEngine.liveMap;
                  _isFlutterMapReady = false;
                  if (_mapEngine == ActiveMapEngine.liveMap) {
                    _googleMapController?.dispose();
                    _googleMapController = null;
                  }
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _mapEngine == ActiveMapEngine.liveMap
                          ? 'Switched to Live Map (Instant tiles, 0 billing needed)'
                          : 'Switched to Google Maps SDK (Requires active GCP billing)',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          // Quick Search Button to jump to Place Search & Geofencing
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search Places & Safe Zone',
            onPressed: () => context.push('/safety'),
          ),
          IconButton(
            icon: Icon(
              _isTracking ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
              color: _isTracking
                  ? (isDark ? AppColors.success400 : AppColors.success)
                  : (isDark ? AppColors.warning400 : AppColors.warning),
            ),
            tooltip: _isTracking ? 'Pause Tracking' : 'Resume Live Tracking',
            onPressed: () {
              setState(() => _isTracking = !_isTracking);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    _isTracking
                        ? 'Live GPS tracking stream resumed.'
                        : 'Live tracking paused for battery saving.',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
      body: locationAsync.when(
        data: (location) {
          if (location == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.location_searching_rounded,
                  title: 'Waiting for Smart Cane GPS',
                  message:
                      'Live coordinates will appear automatically once your cane acquires a satellite fix.',
                ),
              ),
            );
          }

          final geofence = geofenceAsync.value;
          final history = historyAsync.value ?? [];

          return Stack(
            children: [
              // 1. Live Interactive Map Canvas (Smart High-Res Map or Google SDK)
              Positioned.fill(
                child: _mapEngine == ActiveMapEngine.liveMap
                    ? _buildFlutterMap(
                        deviceId: activeDeviceId,
                        location: location,
                        guardianPos: effectiveGuardianPos,
                        geofence: geofence,
                        history: history,
                        showHistory: showHistory,
                      )
                    : _buildGoogleMap(
                        deviceId: activeDeviceId,
                        location: location,
                        guardianPos: effectiveGuardianPos,
                        geofence: geofence,
                        history: history,
                        showHistory: showHistory,
                      ),
              ),

              // 2, 2b, 3, 4. Responsive Map Overlays (Banner, Floating Controls, Telemetry)
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: LayoutBuilder(
                    builder: (context, overlayConstraints) {
                      final hasTopBanner =
                          activeSosEvents.isNotEmpty || location.isStale;
                      final topReserve = hasTopBanner ? 132.0 : 62.0;
                      final telemetryMaxHeight =
                          (overlayConstraints.maxHeight * 0.36)
                              .clamp(112.0, 224.0);
                      final controlsBudget = overlayConstraints.maxHeight -
                          topReserve -
                          telemetryMaxHeight -
                          12.0;
                      final useCompactControlRow = controlsBudget < 270.0;

                      final zoomPill = Container(
                        width: 48,
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.surfaceDark
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black12,
                              offset: Offset(0, 3),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.add_rounded, size: 20),
                              tooltip: 'Zoom In',
                              color: isDark
                                  ? Colors.white
                                  : AppColors.textPrimaryLight,
                              onPressed: () => _zoom(1.0),
                            ),
                            Divider(
                              height: 1,
                              thickness: 1,
                              indent: 6,
                              endIndent: 6,
                              color: isDark
                                  ? AppColors.cardBorderDark
                                  : AppColors.cardBorderLight,
                            ),
                            IconButton(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.remove_rounded, size: 20),
                              tooltip: 'Zoom Out',
                              color: isDark
                                  ? Colors.white
                                  : AppColors.textPrimaryLight,
                              onPressed: () => _zoom(-1.0),
                            ),
                          ],
                        ),
                      );

                      final routeButton = _buildFloatingMapButton(
                        icon: showHistory
                            ? Icons.route_rounded
                            : Icons.alt_route_rounded,
                        tooltip: showHistory
                            ? 'Hide Breadcrumb Route'
                            : 'Show Route History',
                        color: showHistory ? AppColors.primaryFor(isDark) : null,
                        iconColor: showHistory
                            ? AppColors.onPrimaryFor(isDark)
                            : null,
                        onPressed: () {
                          ref
                              .read(showRouteHistoryProvider.notifier)
                              .toggle();
                        },
                      );

                      final recenterCaneButton = _buildFloatingMapButton(
                        icon: Icons.navigation_rounded,
                        tooltip: 'Center on Smart Cane',
                        color: AppColors.primaryFor(isDark),
                        iconColor: AppColors.onPrimaryFor(isDark),
                        onPressed: () => _recenter(location),
                      );

                      final recenterGuardianButton = _buildFloatingMapButton(
                        icon: _isLocatingGuardian
                            ? Icons.hourglass_top_rounded
                            : Icons.my_location_rounded,
                        tooltip: 'My Location (Guardian Phone)',
                        color: AppColors.primaryFor(isDark),
                        iconColor: AppColors.onPrimaryFor(isDark),
                        onPressed: _recenterGuardian,
                      );

                      return Stack(
                        children: [
                          // Top Banners + Map Layer/Traffic Controls
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (activeSosEvents.isNotEmpty)
                                  SizedBox(
                                    width: double.infinity,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.danger500,
                                        borderRadius: BorderRadius.circular(16),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppColors.danger500
                                                .withValues(alpha: 0.35),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.emergency_rounded,
                                            color: Colors.white,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 10),
                                          const Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  'LIVE SOS DISTRESS TRACKING',
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                Text(
                                                  'Emergency distress active • Live GPS locked',
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          TextButton(
                                            onPressed: () =>
                                                context.push('/sos'),
                                            style: TextButton.styleFrom(
                                              backgroundColor: Colors.white,
                                              foregroundColor:
                                                  AppColors.danger500,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                              minimumSize: const Size(48, 48),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            child: const Text(
                                              'Respond',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else if (location.isStale)
                                  SizedBox(
                                    width: double.infinity,
                                    child: StaleLocationBanner(
                                      location: location,
                                    ),
                                  ),
                                if (hasTopBanner) const SizedBox(height: 10),
                                _buildFloatingMapButton(
                                  icon: Icons.layers_rounded,
                                  tooltip: _mapEngine == ActiveMapEngine.liveMap
                                      ? (_googleMapType == gmaps.MapType.terrain
                                          ? 'Map Layer (OpenTopoMap)'
                                          : (_googleMapType ==
                                                      gmaps.MapType.satellite ||
                                                  _googleMapType ==
                                                      gmaps.MapType.hybrid
                                              ? 'Map Layer (CARTO Voyager)'
                                              : 'Map Layer (OpenStreetMap)'))
                                      : 'Map Layer (${_googleMapType.name.toUpperCase()})',
                                  onPressed: _cycleGoogleMapType,
                                ),
                                if (_mapEngine == ActiveMapEngine.googleSdk) ...[
                                  const SizedBox(height: 8),
                                  _buildFloatingMapButton(
                                    icon: Icons.traffic_rounded,
                                    tooltip: _showTraffic
                                        ? 'Traffic: ON'
                                        : 'Traffic: OFF',
                                    color: _showTraffic
                                        ? (isDark
                                            ? AppColors.success400
                                            : AppColors.success500)
                                        : null,
                                    iconColor:
                                        _showTraffic ? Colors.white : null,
                                    onPressed: _toggleTraffic,
                                  ),
                                ],
                              ],
                            ),
                          ),

                          // Bottom Floating Controls + Telemetry Card (Zero Overlap)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (useCompactControlRow)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      routeButton,
                                      const SizedBox(width: 8),
                                      recenterCaneButton,
                                      const SizedBox(width: 8),
                                      recenterGuardianButton,
                                      const SizedBox(width: 8),
                                      zoomPill,
                                    ],
                                  )
                                else
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      zoomPill,
                                      const SizedBox(height: 8),
                                      routeButton,
                                      const SizedBox(height: 8),
                                      recenterCaneButton,
                                      const SizedBox(height: 8),
                                      recenterGuardianButton,
                                    ],
                                  ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: telemetryMaxHeight,
                                    ),
                                    child: SingleChildScrollView(
                                      child: MapTelemetryOverlay(
                                        location: location,
                                        guardianPosition: effectiveGuardianPos,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LoadingSkeleton(width: 260, height: 260, borderRadius: 130),
              SizedBox(height: 16),
              Text('Acquiring GNSS coordinates...'),
            ],
          ),
        ),
        error: (err, _) => Center(
          child: AppErrorState(
            title: 'Could not load live map',
            message: 'Check GPS feed or network connection and try again.',
            onRetry: () {
              ref.invalidate(trackingLocationStreamProvider(activeDeviceId));
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFlutterMap({
    required String deviceId,
    required LocationPoint location,
    required Position? guardianPos,
    required GeofenceZone? geofence,
    required List<LocationPoint> history,
    required bool showHistory,
  }) {
    final caneCenter = ll.LatLng(location.latitude, location.longitude);

    final bool isTerrain = _googleMapType == gmaps.MapType.terrain;
    final bool isSatelliteOrHybrid = _googleMapType == gmaps.MapType.satellite ||
        _googleMapType == gmaps.MapType.hybrid;

    final String tileUrl = isTerrain
        ? 'https://a.tile.opentopomap.org/{z}/{x}/{y}.png'
        : isSatelliteOrHybrid
            ? 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png'
            : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
    final String attributionText = isTerrain
        ? 'Map data: OpenStreetMap contributors, SRTM | Map style: OpenTopoMap'
        : isSatelliteOrHybrid
            ? 'OpenStreetMap contributors, CARTO'
            : 'OpenStreetMap contributors';
    final Uri attributionUri = Uri.parse(
      isTerrain
          ? 'https://opentopomap.org'
          : isSatelliteOrHybrid
              ? 'https://carto.com/attributions'
              : 'https://www.openstreetmap.org/copyright',
    );

    return fmap.FlutterMap(
      mapController: _flutterMapController,
      options: fmap.MapOptions(
        initialCenter: caneCenter,
        initialZoom: 16.5,
        minZoom: 3.0,
        maxZoom: 19.0,
        interactionOptions: const fmap.InteractionOptions(
          flags: fmap.InteractiveFlag.all,
        ),
        onMapReady: () {
          if (!_isFlutterMapReady) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() => _isFlutterMapReady = true);
              }
            });
          }
        },
      ),
      children: [
        // 1. Base Map Tile Layer (Compliant OpenStreetMap / CARTO / OpenTopoMap raster tiles)
        fmap.TileLayer(
          urlTemplate: tileUrl,
          userAgentPackageName: 'org.technocrat.drishti',
          maxNativeZoom: isTerrain ? 17 : 19,
          maxZoom: 19,
        ),
        MapAttributionLayer(
          text: attributionText,
          url: attributionUri,
        ),

        // 2. Geofence Safe Zone Circle
        if (geofence != null && geofence.enabled)
          fmap.CircleLayer(
            circles: [
              fmap.CircleMarker(
                point: ll.LatLng(geofence.centreLatitude, geofence.centreLongitude),
                radius: geofence.radiusMeters,
                useRadiusInMeter: true,
                color: AppColors.success700.withValues(alpha: 0.15),
                borderColor: AppColors.success700,
                borderStrokeWidth: 2.0,
              ),
            ],
          ),

        // 3. Cane GPS Accuracy Circle
        fmap.CircleLayer(
          circles: [
            fmap.CircleMarker(
              point: caneCenter,
              radius: location.accuracyMeters.clamp(5.0, 100.0),
              useRadiusInMeter: true,
              color: AppColors.primary500.withValues(alpha: 0.15),
              borderColor: AppColors.primary500,
              borderStrokeWidth: 1.5,
            ),
          ],
        ),

        // 4. Route History Polyline
        if (showHistory && history.length > 1)
          fmap.PolylineLayer(
            polylines: [
              fmap.Polyline(
                points: history.map((p) => ll.LatLng(p.latitude, p.longitude)).toList(),
                color: AppColors.primary500.withValues(alpha: 0.85),
                strokeWidth: 5.0,
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
            ],
          ),

        // 5. Markers (Smart Cane User & Guardian Phone)
        fmap.MarkerLayer(
          markers: [
            // Cane User Marker
            fmap.Marker(
              point: caneCenter,
              width: 50,
              height: 50,
              child: _buildCircleMapMarker(
                size: 38,
                color: location.isStale
                    ? AppColors.warning500
                    : AppColors.primary500,
                borderWidth: 2.5,
                icon: Icons.blind,
                iconSize: 20,
              ),
            ),
            // Guardian Phone Marker
            if (guardianPos != null)
              fmap.Marker(
                point: ll.LatLng(guardianPos.latitude, guardianPos.longitude),
                width: 44,
                height: 44,
                child: _buildCircleMapMarker(
                  size: 32,
                  color: AppColors.primary700,
                  borderWidth: 2,
                  icon: Icons.person_pin_circle_rounded,
                  iconSize: 18,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCircleMapMarker({
    required double size,
    required Color color,
    required double borderWidth,
    required IconData icon,
    required double iconSize,
  }) {
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: borderWidth),
          boxShadow: const [
            BoxShadow(
              color: Colors.black38,
              blurRadius: 6,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Icon(
          icon,
          color: Colors.white,
          size: iconSize,
        ),
      ),
    );
  }

  Widget _buildGoogleMap({
    required String deviceId,
    required LocationPoint location,
    required Position? guardianPos,
    required GeofenceZone? geofence,
    required List<LocationPoint> history,
    required bool showHistory,
  }) {
    final caneLatLng = gmaps.LatLng(location.latitude, location.longitude);

    final markers = <gmaps.Marker>{
      // Blind User (Cane) Marker
      gmaps.Marker(
        markerId: const gmaps.MarkerId('smart_cane'),
        position: caneLatLng,
        icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
          location.isStale
              ? gmaps.BitmapDescriptor.hueOrange
              : gmaps.BitmapDescriptor.hueAzure,
        ),
        infoWindow: gmaps.InfoWindow(
          title: '🦯 Smart Cane (${location.address ?? deviceId})',
          snippet:
              '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
        ),
      ),
      // Guardian (Caregiver Phone) Marker
      if (guardianPos != null)
        gmaps.Marker(
          markerId: const gmaps.MarkerId('guardian_phone'),
          position: gmaps.LatLng(guardianPos.latitude, guardianPos.longitude),
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            gmaps.BitmapDescriptor.hueViolet,
          ),
          infoWindow: const gmaps.InfoWindow(
            title: '👤 Guardian (You)',
            snippet: 'Guardian live phone position',
          ),
        ),
    };

    final circles = <gmaps.Circle>{
      // Cane accuracy circle
      gmaps.Circle(
        circleId: const gmaps.CircleId('cane_accuracy'),
        center: caneLatLng,
        radius: location.accuracyMeters.clamp(5.0, 100.0),
        fillColor: AppColors.primary500.withValues(alpha: 0.15),
        strokeColor: AppColors.primary500,
        strokeWidth: 2,
      ),
      // Safe Zone geofence circle
      if (geofence != null && geofence.enabled)
        gmaps.Circle(
          circleId: const gmaps.CircleId('geofence_safe_zone'),
          center: gmaps.LatLng(geofence.centreLatitude, geofence.centreLongitude),
          radius: geofence.radiusMeters,
          fillColor: AppColors.success700.withValues(alpha: 0.12),
          strokeColor: AppColors.success700,
          strokeWidth: 2,
        ),
    };

    final polylines = <gmaps.Polyline>{
      if (showHistory && history.length > 1)
        gmaps.Polyline(
          polylineId: const gmaps.PolylineId('cane_history'),
          points: history
              .map((p) => gmaps.LatLng(p.latitude, p.longitude))
              .toList(),
          color: AppColors.primary500.withValues(alpha: 0.85),
          width: 5,
          startCap: gmaps.Cap.roundCap,
          endCap: gmaps.Cap.roundCap,
          jointType: gmaps.JointType.round,
        ),
    };

    return gmaps.GoogleMap(
      padding: const EdgeInsets.only(bottom: 215),
      initialCameraPosition: gmaps.CameraPosition(
        target: caneLatLng,
        zoom: 16.5,
      ),
      mapType: _googleMapType,
      markers: markers,
      circles: circles,
      polylines: polylines,
      myLocationEnabled:
          _hasLocationPermission || guardianPos != null, // Blue dot on Google Maps
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      compassEnabled: true,
      trafficEnabled: _showTraffic,
      buildingsEnabled: true,
      indoorViewEnabled: true,
      mapToolbarEnabled: true,
      rotateGesturesEnabled: true,
      scrollGesturesEnabled: true,
      tiltGesturesEnabled: true,
      zoomGesturesEnabled: true,
      onMapCreated: (controller) {
        _googleMapController = controller;
      },
    );
  }

  Widget _buildFloatingMapButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    Color? color,
    Color? iconColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color ??
            (isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight),
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
          width: 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadowDarkLight,
            offset: Offset(0, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: IconButton(
        icon: Icon(
          icon,
          size: 20,
          color: iconColor ??
              (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
        ),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}

class _LiveGpsStatusLine extends ConsumerWidget {
  final String deviceId;
  final bool isDeviceOnline;
  final bool isDark;

  const _LiveGpsStatusLine({
    required this.deviceId,
    required this.isDeviceOnline,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1-second live ticker scoped here so the full map canvas does not rebuild every second.
    ref.watch(liveConnectionTickerProvider);
    final liveOnline =
        ref.watch(deviceStreamProvider(deviceId)).asData?.value.isOnline ??
            isDeviceOnline;

    return Text(
      liveOnline
          ? 'Smart Cane: $deviceId • Live GPS'
          : 'Smart Cane: $deviceId • Disconnected',
      style: (isDark
              ? AppTypography.labelMediumDark
              : AppTypography.labelMediumLight)
          .copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: liveOnline
            ? (isDark ? AppColors.success400 : AppColors.success)
            : (isDark ? AppColors.danger400 : AppColors.error),
      ),
    );
  }
}
