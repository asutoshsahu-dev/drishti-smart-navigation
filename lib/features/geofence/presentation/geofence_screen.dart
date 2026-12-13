import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' as fmap;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' as ll;

import '../../../app/theme/app_colors.dart';
import '../../../core/config/env_config.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/map_attribution_layer.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/models/geofence_zone.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../auth/auth_controller.dart';
import '../../dashboard/dashboard_providers.dart';
import '../../guardians/guardians_providers.dart';
import '../geofence_providers.dart';

/// Place search result for map geocoding & pin placement
class PlaceSearchResult {
  final String displayName;
  final String shortName;
  final double latitude;
  final double longitude;

  const PlaceSearchResult({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
  });
}

class GeofenceScreen extends ConsumerStatefulWidget {
  const GeofenceScreen({super.key});

  @override
  ConsumerState<GeofenceScreen> createState() => _GeofenceScreenState();
}

class _GeofenceScreenState extends ConsumerState<GeofenceScreen> {
  static String get _googleMapsApiKey => EnvConfig.googleMapsApiKey;
  static const LatLng _defaultFallbackCenter = LatLng(20.8358, 85.1388);
  static Map<String, String> get _nominatimHeaders => kIsWeb
      ? const <String, String>{}
      : const <String, String>{
          'User-Agent': 'DrishtiApp/1.0 (contact@drishti.app)',
        };

  final fmap.MapController _flutterMapController = fmap.MapController();
  GoogleMapController? _googleMapController;
  final _labelController = TextEditingController();
  final _searchController = TextEditingController();

  List<PlaceSearchResult> _searchResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  String? _googleApiErrorMessage;
  Timer? _debounceTimer;
  int _searchRequestId = 0;
  int _reverseGeocodeRequestId = 0;

  bool _useGoogleMapsSdk = EnvConfig.googleMapsApiKey.isNotEmpty;
  bool _isFlutterMapReady = false;
  String? _populatedDeviceId;

  double _currentRadius = 500.0;
  LatLng? _centerLocation;
  LatLng? _currentCameraPosition;
  bool _enabled = true;
  bool _isSaving = false;
  final GlobalKey _flutterMapKey = GlobalKey();
  bool _initialized = false;
  bool _initializedFromZone = false;
  bool _hasUserEdited = false;
  bool _suppressDirtyTracking = false;
  bool _isPanelCollapsed = false;
  String _zoneId = 'zone_default';

  Map<String, String> get _googleHeaders {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const <String, String>{};
    }
    final androidCert = EnvConfig.googleAndroidCertSha1;
    return <String, String>{
      'X-Android-Package': 'org.technocrat.drishti',
      if (androidCert.isNotEmpty) 'X-Android-Cert': androidCert,
    };
  }

  double? _initialRadius;
  LatLng? _initialLocation;
  bool? _initialEnabled;
  String? _initialLabel;

  @override
  void initState() {
    super.initState();
    _labelController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (!_suppressDirtyTracking && _initialized) {
      _hasUserEdited = true;
    }
    if (mounted && _initialized) setState(() {});
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _labelController.removeListener(_onFieldChanged);
    _labelController.dispose();
    _searchController.dispose();
    _flutterMapController.dispose();
    _googleMapController?.dispose();
    _googleMapController = null;
    super.dispose();
  }

  bool get _hasUnsavedChanges {
    if (!_initialized || _centerLocation == null || _initialLocation == null) {
      return false;
    }
    final radiusChanged =
        (_currentRadius - (_initialRadius ?? _currentRadius)).abs() > 0.5;
    final enabledChanged = _enabled != (_initialEnabled ?? _enabled);
    final labelChanged =
        _labelController.text.trim() != (_initialLabel ?? '').trim();
    final locationChanged =
        (_centerLocation!.latitude - _initialLocation!.latitude).abs() >
                0.00001 ||
            (_centerLocation!.longitude - _initialLocation!.longitude).abs() >
                0.00001;
    return radiusChanged || enabledChanged || labelChanged || locationChanged;
  }

  void _snapshotInitialState() {
    _initialRadius = _currentRadius;
    _initialLocation = _centerLocation;
    _initialEnabled = _enabled;
    _initialLabel = _labelController.text.trim();
  }

  void _populate(GeofenceZone zone) {
    if (_initializedFromZone || _hasUserEdited) return;
    _suppressDirtyTracking = true;
    try {
      _labelController.text = zone.label;
      _currentRadius = zone.radiusMeters;
      _centerLocation = LatLng(zone.centreLatitude, zone.centreLongitude);
      _currentCameraPosition = _centerLocation;
      _enabled = zone.enabled;
      _zoneId = zone.zoneId;
      _snapshotInitialState();
      _initialized = true;
      _initializedFromZone = true;
    } finally {
      _suppressDirtyTracking = false;
    }
  }

  void _animateMapTo(LatLng target, double zoom) {
    _currentCameraPosition = target;
    if (_useGoogleMapsSdk) {
      _googleMapController?.animateCamera(
        CameraUpdate.newLatLngZoom(target, zoom),
      );
    } else if (_isFlutterMapReady) {
      _flutterMapController.move(
        ll.LatLng(target.latitude, target.longitude),
        zoom,
      );
    }
  }

  void _updateRadiusAndFitCamera(double radius) {
    setState(() {
      _hasUserEdited = true;
      _currentRadius = radius;
    });
    if (_centerLocation != null) {
      final zoom =
          (15.0 - (math.log(radius / 500.0) / math.ln2)).clamp(9.0, 18.0);
      _animateMapTo(_centerLocation!, zoom);
    }
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      final km = meters / 1000.0;
      final kmStr = km.toStringAsFixed(km % 1 == 0 ? 0 : 1);
      return '$kmStr km (${meters.toInt()}m)';
    }
    return '${meters.toInt()} meters';
  }

  String _formatChipLabel(int meters) {
    if (meters >= 1000) {
      final km = meters / 1000.0;
      return '${km.toStringAsFixed(km % 1 == 0 ? 0 : 1)}km';
    }
    return '${meters}m';
  }

  void _onSearchQueryChanged(String query) {
    _debounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = [];
        _hasSearched = false;
        _isSearching = false;
        _googleApiErrorMessage = null;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      _performSearch(trimmed);
    });
  }

  /// Real-time live geocoding pipeline:
  /// 1. Google Places API (New) with location biasing & Android package verification
  /// 2. Google Places Text Search (Legacy) fallback
  /// 3. Google Geocoding API (Addresses & Localities)
  /// 4. OpenStreetMap Nominatim Live Geocoding
  /// 5. Photon POI Index with token fallbacks
  Future<void> _performSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = [];
        _hasSearched = false;
        _isSearching = false;
        _googleApiErrorMessage = null;
      });
      return;
    }

    final int requestId = ++_searchRequestId;

    // Normalize query (e.g. "creative techno college,angul" -> "creative techno college angul")
    final normalizedQuery =
        trimmed.replaceAll(',', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _googleApiErrorMessage = null;
    });

    final googleHeaders = _googleHeaders;

    final List<PlaceSearchResult> combinedResults = [];
    final biasLat = _centerLocation?.latitude ??
        _currentCameraPosition?.latitude ??
        20.8358;
    final biasLon = _centerLocation?.longitude ??
        _currentCameraPosition?.longitude ??
        85.1388;

    bool isDuplicate(double lat, double lon) {
      return combinedResults.any((p) =>
          (p.latitude - lat).abs() < 0.0008 &&
          (p.longitude - lon).abs() < 0.0008);
    }

    if (_googleMapsApiKey.isNotEmpty) {
      // 1. Google Places API (New) - Modern Google Cloud Endpoint
      try {
        final googleNewUri =
            Uri.parse('https://places.googleapis.com/v1/places:searchText');
        final newResponse = await http
            .post(
              googleNewUri,
              headers: {
                'Content-Type': 'application/json',
                'X-Goog-Api-Key': _googleMapsApiKey,
                'X-Goog-FieldMask':
                    'places.displayName,places.formattedAddress,places.location',
                ...googleHeaders,
              },
              body: jsonEncode({
                'textQuery': normalizedQuery,
                'locationBias': {
                  'circle': {
                    'center': {
                      'latitude': biasLat,
                      'longitude': biasLon,
                    },
                    'radius': 50000.0,
                  },
                },
              }),
            )
            .timeout(const Duration(seconds: 4));

        if (newResponse.statusCode == 200) {
          final decoded = jsonDecode(newResponse.body);
          final data = decoded is Map ? decoded : const <String, dynamic>{};
          final places = data['places'];
          if (places is List) {
            for (final p in places) {
              if (p is! Map) continue;
              final displayNameObj = p['displayName'];
              final name = displayNameObj is Map && displayNameObj['text'] is String
                  ? displayNameObj['text'] as String
                  : '';
              final formattedAddress = p['formattedAddress'] is String
                  ? p['formattedAddress'] as String
                  : name;
              final loc = p['location'];
              if (loc is Map) {
                final lat = (loc['latitude'] as num?)?.toDouble();
                final lng = (loc['longitude'] as num?)?.toDouble();
                if (lat != null && lng != null && name.isNotEmpty && !isDuplicate(lat, lng)) {
                  combinedResults.add(
                    PlaceSearchResult(
                      displayName: formattedAddress,
                      shortName: name,
                      latitude: lat,
                      longitude: lng,
                    ),
                  );
                }
              }
            }
          }
        } else {
          final decoded = jsonDecode(newResponse.body);
          final errObj = decoded is Map ? decoded['error'] : null;
          final msg = errObj is Map && errObj['message'] is String
              ? errObj['message'] as String
              : null;
          if (msg != null) {
            _googleApiErrorMessage = msg;
            debugPrint('Google Places (New) Notice: $msg');
          }
        }
      } catch (e) {
        debugPrint('Google Places (New) Exception: $e');
      }

      // 2. Google Places Legacy Text Search fallback
      if (combinedResults.isEmpty) {
        try {
          final googlePlacesUri = Uri.parse(
            'https://maps.googleapis.com/maps/api/place/textsearch/json?query=${Uri.encodeComponent(normalizedQuery)}&location=$biasLat,$biasLon&radius=50000&key=$_googleMapsApiKey',
          );
          final gResponse = await http.get(
            googlePlacesUri,
            headers: googleHeaders,
          ).timeout(const Duration(seconds: 4));

          if (gResponse.statusCode == 200) {
            final decoded = jsonDecode(gResponse.body);
            final data = decoded is Map ? decoded : const <String, dynamic>{};
            final status = data['status'] is String ? data['status'] as String : '';
            if (status == 'OK') {
              final results = data['results'];
              if (results is List) {
                for (final item in results) {
                  if (item is! Map) continue;
                  final name = item['name'] is String ? item['name'] as String : '';
                  final formattedAddress = item['formatted_address'] is String
                      ? item['formatted_address'] as String
                      : name;
                  final geometry = item['geometry'];
                  final loc = geometry is Map ? geometry['location'] : null;
                  if (loc is Map) {
                    final lat = (loc['lat'] as num?)?.toDouble();
                    final lng = (loc['lng'] as num?)?.toDouble();
                    if (lat != null && lng != null && name.isNotEmpty && !isDuplicate(lat, lng)) {
                      combinedResults.add(
                        PlaceSearchResult(
                          displayName: formattedAddress,
                          shortName: name,
                          latitude: lat,
                          longitude: lng,
                        ),
                      );
                    }
                  }
                }
              }
            } else if (status == 'REQUEST_DENIED' ||
                status == 'OVER_QUERY_LIMIT') {
              final msg = data['error_message'] is String
                  ? data['error_message'] as String
                  : status;
              _googleApiErrorMessage ??= msg;
              debugPrint('Google Places Legacy Notice: $msg');
            }
          }
        } catch (e) {
          debugPrint('Google Places Legacy Exception: $e');
        }
      }

      // 3. Google Geocoding API (Exact street addresses, colonies, localities, cities)
      if (combinedResults.length < 5) {
        try {
          final googleGeocodeUri = Uri.parse(
            'https://maps.googleapis.com/maps/api/geocode/json?address=${Uri.encodeComponent(normalizedQuery)}&key=$_googleMapsApiKey',
          );
          final geoResponse = await http.get(
            googleGeocodeUri,
            headers: googleHeaders,
          ).timeout(const Duration(seconds: 4));

          if (geoResponse.statusCode == 200) {
            final decoded = jsonDecode(geoResponse.body);
            final data = decoded is Map ? decoded : const <String, dynamic>{};
            final status = data['status'] is String ? data['status'] as String : '';
            if (status == 'OK') {
              final results = data['results'];
              if (results is List) {
                for (final item in results) {
                  if (item is! Map) continue;
                  final formattedAddress = item['formatted_address'] is String
                      ? item['formatted_address'] as String
                      : '';
                  final geometry = item['geometry'];
                  final loc = geometry is Map ? geometry['location'] : null;
                  if (loc is Map && formattedAddress.isNotEmpty) {
                    final lat = (loc['lat'] as num?)?.toDouble();
                    final lng = (loc['lng'] as num?)?.toDouble();
                    if (lat == null || lng == null) continue;
                    final short = formattedAddress.split(',').first.trim();
                    if (!isDuplicate(lat, lng)) {
                      combinedResults.add(
                        PlaceSearchResult(
                          displayName: formattedAddress,
                          shortName:
                              short.isNotEmpty ? short : normalizedQuery,
                          latitude: lat,
                          longitude: lng,
                        ),
                      );
                    }
                  }
                }
              }
            } else if (status == 'REQUEST_DENIED') {
              final msg = data['error_message'] is String
                  ? data['error_message'] as String
                  : status;
              _googleApiErrorMessage ??= msg;
            }
          }
        } catch (_) {}
      }
    }

    // 4. OpenStreetMap Nominatim Live Geocoding
    try {
      final osmUri = Uri.parse(
        'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(normalizedQuery)}&format=json&addressdetails=1&limit=8&viewbox=${biasLon - 1.0},${biasLat + 1.0},${biasLon + 1.0},${biasLat - 1.0}&bounded=0',
      );
      final osmResponse = await http.get(
        osmUri,
        headers: _nominatimHeaders,
      ).timeout(const Duration(seconds: 4));

      if (osmResponse.statusCode == 200) {
        final decoded = jsonDecode(osmResponse.body);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is! Map) continue;
            final name = item['name'] is String ? item['name'] as String : '';
            final displayName = item['display_name'] is String
                ? item['display_name'] as String
                : '';
            final short = name.isNotEmpty ? name : displayName.split(',').first;
            final double lat =
                double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
            final double lng =
                double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;

            if (lat != 0.0 && lng != 0.0 && !isDuplicate(lat, lng)) {
              combinedResults.add(
                PlaceSearchResult(
                  displayName: displayName,
                  shortName:
                      short.trim().isNotEmpty ? short.trim() : normalizedQuery,
                  latitude: lat,
                  longitude: lng,
                ),
              );
            }
          }
        }
      }
    } catch (_) {}

    // 5. Photon Geocoding API (Fast OSM POI Index with Location Bias)
    try {
      final photonUri = Uri.parse(
        'https://photon.komoot.io/api/?q=${Uri.encodeComponent(normalizedQuery)}&limit=8&lat=$biasLat&lon=$biasLon',
      );
      final pResponse =
          await http.get(photonUri).timeout(const Duration(seconds: 4));
      if (pResponse.statusCode == 200) {
        final decoded = jsonDecode(pResponse.body);
        final data = decoded is Map ? decoded : const <String, dynamic>{};
        final features = data['features'];
        if (features is List) {
          for (final f in features) {
            if (f is! Map) continue;
            final rawProps = f['properties'];
            final props = rawProps is Map ? rawProps : const <String, dynamic>{};
            final geom = f['geometry'];
            final coords = geom is Map ? geom['coordinates'] : null;
            if (coords is List && coords.length >= 2) {
              final lng = (coords[0] as num?)?.toDouble();
              final lat = (coords[1] as num?)?.toDouble();
              if (lat == null || lng == null) continue;

              final name = props['name'] is String ? props['name'] as String : '';
              final street =
                  props['street'] is String ? props['street'] as String : '';
              final city = (props['city'] is String ? props['city'] as String : null) ??
                  (props['town'] is String ? props['town'] as String : null) ??
                  (props['district'] is String ? props['district'] as String : null) ??
                  '';
              final state =
                  props['state'] is String ? props['state'] as String : '';
              final country =
                  props['country'] is String ? props['country'] as String : '';

              final parts = [name, street, city, state, country]
                  .where((s) => s.isNotEmpty)
                  .toList();
              final displayName = parts.join(', ');
              final shortName = name.isNotEmpty
                  ? name
                  : (city.isNotEmpty ? city : normalizedQuery);

              if (name.isNotEmpty && !isDuplicate(lat, lng)) {
                combinedResults.add(
                  PlaceSearchResult(
                    displayName: displayName,
                    shortName: shortName,
                    latitude: lat,
                    longitude: lng,
                  ),
                );
              }
            }
          }
        }
      }
    } catch (_) {}

    // 6. Token/Locality Fallback (If specific unmapped building yields 0 results, find the surrounding area)
    if (combinedResults.isEmpty) {
      final tokens = normalizedQuery.split(' ');
      if (tokens.length > 1) {
        final lastToken = tokens.last; // e.g. "angul"
        if (lastToken.length >= 3) {
          try {
            final osmCityUri = Uri.parse(
              'https://nominatim.openstreetmap.org/search?q=${Uri.encodeComponent(lastToken)}&format=json&addressdetails=1&limit=3',
            );
            final osmCityResponse = await http.get(
              osmCityUri,
              headers: _nominatimHeaders,
            ).timeout(const Duration(seconds: 3));
            if (osmCityResponse.statusCode == 200) {
              final decoded = jsonDecode(osmCityResponse.body);
              if (decoded is List) {
                for (final item in decoded) {
                  if (item is! Map) continue;
                  final name = item['name'] is String ? item['name'] as String : '';
                  final displayName = item['display_name'] is String
                      ? item['display_name'] as String
                      : '';
                  final double lat =
                      double.tryParse(item['lat']?.toString() ?? '') ?? 0.0;
                  final double lng =
                      double.tryParse(item['lon']?.toString() ?? '') ?? 0.0;
                  if (lat != 0.0 && lng != 0.0 && !isDuplicate(lat, lng)) {
                    combinedResults.add(
                      PlaceSearchResult(
                        displayName: '$displayName (Area of $trimmed)',
                        shortName: '$name Area',
                        latitude: lat,
                        longitude: lng,
                      ),
                    );
                  }
                }
              }
            }
          } catch (_) {}
        }
      }
    }

    if (mounted && requestId == _searchRequestId) {
      setState(() {
        _searchResults = combinedResults;
        _isSearching = false;
      });
    }
  }

  /// Reverse geocodes coordinates to a readable street / locality name using live APIs
  Future<void> _reverseGeocode(LatLng point) async {
    final requestId = ++_reverseGeocodeRequestId;
    final initialLabel = _labelController.text;
    String? foundAddress;
    String? shortPlaceName;

    // 1. Google Geocoding Reverse
    if (_googleMapsApiKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://maps.googleapis.com/maps/api/geocode/json?latlng=${point.latitude},${point.longitude}&key=$_googleMapsApiKey',
        );
        final res = await http
            .get(uri, headers: _googleHeaders)
            .timeout(const Duration(seconds: 3));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final results = data is Map ? data['results'] : null;
          if (data is Map && data['status'] == 'OK' && results is List && results.isNotEmpty) {
            final first = results.first;
            if (first is Map) {
              foundAddress = first['formatted_address'] is String
                  ? first['formatted_address'] as String
                  : null;
              final components = first['address_components'] is List
                  ? first['address_components'] as List<dynamic>
                  : const <dynamic>[];
              for (final c in components) {
                if (c is! Map) continue;
                final rawTypes = c['types'];
                final types = rawTypes is List
                    ? rawTypes.whereType<String>().toList()
                    : const <String>[];
                if (types.contains('point_of_interest') ||
                    types.contains('premise') ||
                    types.contains('sublocality_level_1') ||
                    types.contains('neighborhood') ||
                    types.contains('route')) {
                  shortPlaceName = c['long_name'] is String
                      ? c['long_name'] as String
                      : null;
                  break;
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    // 2. OpenStreetMap Nominatim Reverse Fallback
    if (foundAddress == null) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?lat=${point.latitude}&lon=${point.longitude}&format=json&addressdetails=1',
        );
        final res = await http.get(
          uri,
          headers: _nominatimHeaders,
        ).timeout(const Duration(seconds: 3));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map) {
            foundAddress = data['display_name'] is String
                ? data['display_name'] as String
                : null;
            final rawAddr = data['address'];
            final addr = rawAddr is Map ? rawAddr : const <String, dynamic>{};
            for (final key in const [
              'amenity',
              'building',
              'road',
              'suburb',
              'neighbourhood',
              'city',
              'town',
            ]) {
              final val = addr[key];
              if (val is String && val.trim().isNotEmpty) {
                shortPlaceName = val;
                break;
              }
            }
          }
        }
      } catch (_) {}
    }

    if (mounted &&
        foundAddress != null &&
        requestId == _reverseGeocodeRequestId) {
      setState(() {
        final name = shortPlaceName ?? foundAddress!.split(',').first.trim();
        if (_labelController.text == initialLabel) {
          _labelController.text = name.isNotEmpty ? name : 'Pinned Safe Zone';
        }
        _searchController.text = foundAddress!;
      });
    }
  }

  void _selectAndPinPlace(PlaceSearchResult place) {
    final newLoc = LatLng(place.latitude, place.longitude);
    setState(() {
      _hasUserEdited = true;
      _centerLocation = newLoc;
      _currentCameraPosition = newLoc;
      _labelController.text = place.shortName;
      _searchResults = [];
      _searchController.text = place.displayName;
      _hasSearched = false;
      _isSearching = false;
    });

    FocusScope.of(context).unfocus();

    _animateMapTo(newLoc, 16.5);

    _showPinNotification(
      '📍 Pinned to ${place.shortName}. Tap map to move pin or drag to adjust.',
    );
  }

  void _pinToScreenCenter() {
    final target = _currentCameraPosition ?? _centerLocation;
    if (target == null) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _hasUserEdited = true;
      _centerLocation = target;
      _searchResults = [];
      _hasSearched = false;
      _labelController.text = 'Pinned Center Location';
    });

    _reverseGeocode(target);
    _showPinNotification(
      '📍 Pinned geofence to current map center (${target.latitude.toStringAsFixed(4)}, ${target.longitude.toStringAsFixed(4)})',
    );
  }

  void _showPinNotification(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _snapToPhoneLocation() async {
    try {
      final isServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!isServiceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please enable GPS / Location on your phone.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            _showPermissionDeniedBanner(
              'Location permission is required to pin your current position.',
              openSettings: false,
            );
          }
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          _showPermissionDeniedBanner(
            'Location permission is blocked in App Settings.',
            openSettings: true,
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (!mounted) return;

      final myLoc = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _hasUserEdited = true;
        _centerLocation = myLoc;
        _currentCameraPosition = myLoc;
        _labelController.text = 'My Current Location';
        _searchController.text = 'My Current Location';
        _searchResults = [];
        _hasSearched = false;
      });

      _animateMapTo(myLoc, 16.5);

      _showPinNotification(
        'Pinned to Phone GPS (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}).',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not get phone GPS: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showPermissionDeniedBanner(
    String message, {
    required bool openSettings,
  }) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
        action: openSettings
            ? SnackBarAction(
                label: 'Open Settings',
                textColor: Colors.white,
                onPressed: () => Geolocator.openAppSettings(),
              )
            : null,
      ),
    );
  }

  Future<bool> _saveSettings(String deviceId) async {
    if (_centerLocation == null) return false;

    setState(() => _isSaving = true);
    try {
      final updatedZone = GeofenceZone(
        zoneId: _zoneId,
        deviceId: deviceId,
        centreLatitude: _centerLocation!.latitude,
        centreLongitude: _centerLocation!.longitude,
        radiusMeters: _currentRadius,
        enabled: _enabled,
        label: _labelController.text.trim().isEmpty
            ? 'Home Geofence'
            : _labelController.text.trim(),
        updatedAt: DateTime.now(),
      );

      await ref
          .read(geofenceControllerProvider)
          .updateZone(updatedZone)
          .timeout(const Duration(seconds: 12));

      if (mounted) {
        setState(() {
          _snapshotInitialState();
          _initializedFromZone = true;
          _hasUserEdited = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Geofencing boundary saved and activated successfully!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return true;
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Saving timed out. Please verify your connection before trying again.',
            ),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return false;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save geofence boundary. Please try again.'),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmLeaveIfDirty(String deviceId) async {
    if (!_hasUnsavedChanges) {
      popOrGoDashboard(context);
      return;
    }
    final decision = await showUnsavedChangesDialog(
      context: context,
      itemName: 'Safe Zone Boundary',
    );
    if (!mounted || decision == null || decision == UnsavedChangesDecision.cancel) {
      return;
    }
    if (decision == UnsavedChangesDecision.save) {
      final saved = await _saveSettings(deviceId);
      if (saved && mounted) {
        popOrGoDashboard(context);
      }
    } else if (decision == UnsavedChangesDecision.discard) {
      popOrGoDashboard(context);
    }
  }

  Widget _buildGeofenceStatusBadge(GeofenceCurrentStatus status) {
    switch (status) {
      case GeofenceCurrentStatus.inside:
        return const StatusBadge(
          label: 'INSIDE',
          icon: Icons.shield,
          type: StatusBadgeType.success,
        );
      case GeofenceCurrentStatus.outside:
        return const StatusBadge(
          label: 'OUTSIDE',
          icon: Icons.warning_amber,
          type: StatusBadgeType.danger,
        );
      case GeofenceCurrentStatus.disabled:
        return const StatusBadge(
          label: 'DISABLED',
          icon: Icons.shield_outlined,
          type: StatusBadgeType.neutral,
        );
      case GeofenceCurrentStatus.unknown:
        return const StatusBadge(
          label: 'AWAITING FIX',
          icon: Icons.help_outline,
          type: StatusBadgeType.neutral,
        );
    }
  }

  Widget _buildFloatingActionBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    required Color color,
    Color? backgroundColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color:
          backgroundColor ?? (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Icon(icon, color: color, size: 24),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    if (_populatedDeviceId != activeDeviceId) {
      _populatedDeviceId = activeDeviceId;
      _initialized = false;
      _initializedFromZone = false;
      _hasUserEdited = false;
      _centerLocation = null;
      _currentCameraPosition = null;
    }

    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final uid = authState.user?.uid;
    final deviceOwnerUid = ref.watch(
      deviceStreamProvider(activeDeviceId).select(
        (d) => d.value?.ownerUid?.trim() ?? '',
      ),
    );
    final isPrimaryOwner =
        uid != null && uid.isNotEmpty && deviceOwnerUid == uid;
    final guardians = ref.watch(guardiansListProvider);
    final currentGuardian = uid != null
        ? guardians.where((g) => g.id == uid).firstOrNull
        : null;
    final canManageZone =
        isPrimaryOwner || (currentGuardian?.canManageSettings ?? false);

    if (!hasAccess) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: const IosSafeBackButton(),
          title: const Text('Geofencing Setup'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.shield_outlined,
              title: 'No Smart Cane Linked',
              message:
                  'Pair your Smart Cane or join via a 4-digit Guardian Code to set Safe Zones and alerts.',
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

    final zoneAsync = ref.watch(geofenceStreamProvider(activeDeviceId));
    final locationAsync = ref.watch(latestLocationProvider(activeDeviceId));
    final engineState = ref.watch(geofenceEngineProvider(activeDeviceId));

    final caneLocation = locationAsync.value;

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmLeaveIfDirty(activeDeviceId);
      },
      child: Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        resizeToAvoidBottomInset: false,
        body: zoneAsync.when(
          data: (zone) {
            if (zone != null) {
              _populate(zone);
            } else {
              if (caneLocation != null &&
                  (caneLocation.latitude != 0.0 ||
                      caneLocation.longitude != 0.0)) {
                _centerLocation ??=
                    LatLng(caneLocation.latitude, caneLocation.longitude);
              } else {
                _centerLocation ??= _defaultFallbackCenter;
              }
              _currentCameraPosition ??= _centerLocation;
              if (!_initialized) {
                _snapshotInitialState();
                _initialized = true;
              }
            }

          final center = _centerLocation ??
              (caneLocation != null &&
                      (caneLocation.latitude != 0.0 ||
                          caneLocation.longitude != 0.0)
                  ? LatLng(caneLocation.latitude, caneLocation.longitude)
                  : _defaultFallbackCenter);
          final hasPendingGpsNotice = zone == null &&
              (caneLocation == null ||
                  (caneLocation.latitude == 0.0 &&
                      caneLocation.longitude == 0.0));

          void handleMapTap(LatLng point) {
            FocusScope.of(context).unfocus();
            if (!canManageZone) {
              _showPinNotification(
                'Read-only access: only Full Access guardians can move Safe Zones.',
              );
              return;
            }
            setState(() {
              _hasUserEdited = true;
              _centerLocation = point;
              _currentCameraPosition = point;
              _searchResults = [];
              _hasSearched = false;
              _labelController.text = 'Pinned Safe Zone';
            });
            _reverseGeocode(point);
            _showPinNotification(
              'Pin moved to (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}). Drag pin to adjust.',
            );
          }

          return SizedBox.expand(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // ── 1. EXACT WHOLE SCREEN MAP (Google Maps SDK or OpenStreetMap fallback) ──
                Positioned.fill(
                  child: _useGoogleMapsSdk
                      ? GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: center,
                      zoom: 15.5,
                    ),
                    zoomControlsEnabled: false,
                    myLocationButtonEnabled: false,
                    mapToolbarEnabled: false,
                    compassEnabled: true,
                    rotateGesturesEnabled: true,
                    scrollGesturesEnabled: true,
                    tiltGesturesEnabled: true,
                    zoomGesturesEnabled: true,
                    gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                      Factory<OneSequenceGestureRecognizer>(
                        () => EagerGestureRecognizer(),
                      ),
                    },
                    padding: EdgeInsets.only(
                      top: 80,
                      bottom: _isPanelCollapsed ? 70 : 230,
                    ),
                    onMapCreated: (controller) =>
                        _googleMapController = controller,
                    onCameraMoveStarted: () {
                      // Free map panning and zooming: instantly dismiss search dropdown,
                      // search empty card, and keyboard on finger drag/pinch
                      if (_searchResults.isNotEmpty ||
                          _hasSearched ||
                          FocusScope.of(context).hasFocus) {
                        setState(() {
                          _searchResults = [];
                          _hasSearched = false;
                        });
                        FocusScope.of(context).unfocus();
                      }
                    },
                    onCameraMove: (position) {
                      _currentCameraPosition = position.target;
                    },
                    onTap: handleMapTap,
                    circles: {
                      Circle(
                        circleId: const CircleId('geofence_circle'),
                        center: center,
                        radius: _currentRadius,
                        fillColor: _enabled
                            ? (engineState.status ==
                                      GeofenceCurrentStatus.outside
                                  ? AppColors.danger.withValues(alpha: 0.18)
                                  : AppColors.success.withValues(alpha: 0.18))
                            : AppColors.neutralStatus.withValues(alpha: 0.15),
                        strokeColor: _enabled
                            ? (engineState.status ==
                                      GeofenceCurrentStatus.outside
                                  ? AppColors.danger
                                  : AppColors.success)
                            : AppColors.neutralStatus,
                        strokeWidth: 2,
                      ),
                    },
                    markers: {
                      Marker(
                        markerId: const MarkerId('safe_zone_center'),
                        position: center,
                        draggable: canManageZone,
                        onDragEnd: (newPoint) {
                          if (!canManageZone) return;
                          setState(() {
                            _hasUserEdited = true;
                            _centerLocation = newPoint;
                            _currentCameraPosition = newPoint;
                            _searchResults = [];
                            _hasSearched = false;
                          });
                          _reverseGeocode(newPoint);
                          _showPinNotification(
                            'Pin adjusted to (${newPoint.latitude.toStringAsFixed(4)}, ${newPoint.longitude.toStringAsFixed(4)})',
                          );
                        },
                        icon: BitmapDescriptor.defaultMarkerWithHue(
                          BitmapDescriptor.hueAzure,
                        ),
                        infoWindow: InfoWindow(
                          title: _labelController.text.trim().isEmpty
                              ? 'Home Geofence'
                              : _labelController.text.trim(),
                          snippet:
                              'Safe Radius: ${_formatDistance(_currentRadius)}',
                        ),
                      ),
                      if (caneLocation != null)
                        Marker(
                          markerId: const MarkerId('cane_location'),
                          position: LatLng(
                            caneLocation.latitude,
                            caneLocation.longitude,
                          ),
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                            BitmapDescriptor.hueOrange,
                          ),
                          infoWindow: const InfoWindow(
                            title: 'Smart Cane Location',
                            snippet: 'Current live cane position',
                          ),
                        ),
                    },
                  )
                      : fmap.FlutterMap(
                          key: _flutterMapKey,
                          mapController: _flutterMapController,
                          options: fmap.MapOptions(
                            initialCenter:
                                ll.LatLng(center.latitude, center.longitude),
                            initialZoom: 15.5,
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
                            onPositionChanged: (camera, hasGesture) {
                              _currentCameraPosition = LatLng(
                                camera.center.latitude,
                                camera.center.longitude,
                              );
                              if (hasGesture &&
                                  (_searchResults.isNotEmpty ||
                                      _hasSearched ||
                                      FocusScope.of(context).hasFocus)) {
                                setState(() {
                                  _searchResults = [];
                                  _hasSearched = false;
                                });
                                FocusScope.of(context).unfocus();
                              }
                            },
                            onTap: (_, pt) =>
                                handleMapTap(LatLng(pt.latitude, pt.longitude)),
                          ),
                          children: [
                            fmap.TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'org.technocrat.drishti',
                              maxNativeZoom: 19,
                              maxZoom: 19,
                            ),
                            MapAttributionLayer(
                              text: 'OpenStreetMap contributors',
                              url: Uri.parse(
                                'https://www.openstreetmap.org/copyright',
                              ),
                            ),
                            fmap.CircleLayer(
                              circles: [
                                fmap.CircleMarker(
                                  point: ll.LatLng(
                                      center.latitude, center.longitude),
                                  radius: _currentRadius,
                                  useRadiusInMeter: true,
                                  color: _enabled
                                      ? (engineState.status ==
                                                GeofenceCurrentStatus.outside
                                            ? AppColors.danger
                                                .withValues(alpha: 0.18)
                                            : AppColors.success
                                                .withValues(alpha: 0.18))
                                      : AppColors.neutralStatus
                                          .withValues(alpha: 0.15),
                                  borderColor: _enabled
                                      ? (engineState.status ==
                                                GeofenceCurrentStatus.outside
                                            ? AppColors.danger
                                            : AppColors.success)
                                      : AppColors.neutralStatus,
                                  borderStrokeWidth: 2,
                                ),
                              ],
                            ),
                            fmap.MarkerLayer(
                              markers: [
                                fmap.Marker(
                                  point: ll.LatLng(
                                      center.latitude, center.longitude),
                                  width: 48,
                                  height: 48,
                                  child: canManageZone
                                      ? GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onLongPressMoveUpdate: (details) {
                                            if (!_isFlutterMapReady) return;
                                            final renderBox = _flutterMapKey
                                                .currentContext
                                                ?.findRenderObject() as RenderBox?;
                                            if (renderBox == null) return;
                                            final localOffset =
                                                renderBox.globalToLocal(
                                                    details.globalPosition);
                                            final moved = _flutterMapController
                                                .camera
                                                .screenOffsetToLatLng(
                                                    localOffset);
                                            setState(() {
                                              _hasUserEdited = true;
                                              _centerLocation = LatLng(
                                                moved.latitude,
                                                moved.longitude,
                                              );
                                              _currentCameraPosition =
                                                  _centerLocation;
                                              _searchResults = [];
                                              _hasSearched = false;
                                            });
                                          },
                                          onLongPressEnd: (_) {
                                            final pt = _centerLocation;
                                            if (pt == null) return;
                                            _reverseGeocode(pt);
                                            _showPinNotification(
                                              'Pin adjusted to (${pt.latitude.toStringAsFixed(4)}, ${pt.longitude.toStringAsFixed(4)})',
                                            );
                                          },
                                          child: Icon(
                                            Icons.location_on_rounded,
                                            color: AppColors.primaryFor(isDark),
                                            size: 38,
                                          ),
                                        )
                                      : Icon(
                                          Icons.location_on_rounded,
                                          color: AppColors.primaryFor(isDark),
                                          size: 38,
                                        ),
                                ),
                                if (caneLocation != null)
                                  fmap.Marker(
                                    point: ll.LatLng(
                                      caneLocation.latitude,
                                      caneLocation.longitude,
                                    ),
                                    width: 36,
                                    height: 36,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? AppColors.warning400
                                            : AppColors.warning700,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.nordic_walking,
                                        color: isDark
                                            ? AppColors.appBgDark
                                            : Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),

                // ── 2. TOP FLOATING SEARCH BAR & BACK BUTTON ─────────────
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14.0,
                        vertical: 8.0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Unified Floating Search Pill
                          Container(
                            height: 52,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surfaceDark
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                color: isDark
                                    ? AppColors.cardBorderDark
                                    : AppColors.cardBorderLight,
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.16),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.arrow_back),
                                  tooltip: 'Back to Dashboard',
                                  onPressed: () =>
                                      _confirmLeaveIfDirty(activeDeviceId),
                                ),
                                Icon(
                                  Icons.search,
                                  color: AppColors.primaryFor(isDark),
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.slate900,
                                    ),
                                    textInputAction: TextInputAction.search,
                                    onChanged: _onSearchQueryChanged,
                                    onSubmitted: (val) {
                                      _performSearch(val);
                                    },
                                    decoration: InputDecoration(
                                      hintText:
                                          'Search place, college, hotel, address...',
                                      hintStyle: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.normal,
                                        color: isDark
                                            ? AppColors.textTertiaryDark
                                            : AppColors.slate400,
                                      ),
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      filled: false,
                                      fillColor: Colors.transparent,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  ),
                                ),
                                if (_isSearching)
                                  const Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 12.0),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                else if (_searchController.text.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 20),
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() {
                                        _searchResults = [];
                                        _hasSearched = false;
                                        _isSearching = false;
                                      });
                                      FocusScope.of(context).unfocus();
                                    },
                                  )
                                else
                                  IconButton(
                                    icon: Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 20,
                                      color: AppColors.primaryFor(isDark),
                                    ),
                                    tooltip: 'Search place',
                                    onPressed: () => _performSearch(
                                      _searchController.text,
                                    ),
                                  ),
                              ],
                            ),
                          ),

                          // Dropdown Place Search Results (Authentic real geocoding only)
                          if (_searchResults.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(top: 8),
                              constraints: BoxConstraints(
                                maxHeight: (MediaQuery.sizeOf(context).height -
                                        MediaQuery.viewInsetsOf(context).bottom -
                                        230)
                                    .clamp(120.0, 280.0),
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.surfaceDark
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? AppColors.cardBorderDark
                                      : AppColors.cardBorderLight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 8, 8, 4),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'PLACES FOUND (${_searchResults.length})',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? AppColors.textSecondaryDark
                                                  : AppColors.slate500,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Dismiss search results',
                                          constraints: const BoxConstraints(
                                            minWidth: 48,
                                            minHeight: 48,
                                          ),
                                          onPressed: () {
                                            setState(() => _searchResults = []);
                                            FocusScope.of(context).unfocus();
                                          },
                                          icon: Icon(
                                            Icons.close,
                                            size: 18,
                                            color: isDark
                                                ? AppColors.textSecondaryDark
                                                : AppColors.slate500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Divider(
                                    height: 1,
                                    color: isDark
                                        ? AppColors.cardBorderDark
                                        : AppColors.cardBorderLight,
                                  ),
                                  Flexible(
                                    child: ListView.separated(
                                      shrinkWrap: true,
                                      padding: EdgeInsets.zero,
                                      itemCount: _searchResults.length,
                                      separatorBuilder: (_, _) => Divider(
                                        height: 1,
                                        color: isDark
                                            ? AppColors.cardBorderDark
                                            : AppColors.cardBorderLight,
                                      ),
                                      itemBuilder: (context, index) {
                                        final place = _searchResults[index];
                                        return ListTile(
                                          minVerticalPadding: 10,
                                          leading: Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryFor(isDark)
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Icon(
                                              Icons.location_on,
                                              color: AppColors.primaryFor(isDark),
                                              size: 20,
                                            ),
                                          ),
                                          title: Text(
                                            place.shortName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                            ),
                                          ),
                                          subtitle: Text(
                                            place.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? AppColors.textTertiaryDark
                                                  : AppColors.slate500,
                                            ),
                                          ),
                                          trailing: Icon(
                                            Icons.pin_drop,
                                            size: 20,
                                            color: AppColors.primaryFor(isDark),
                                          ),
                                          onTap: () =>
                                              _selectAndPinPlace(place),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (_hasSearched &&
                              !_isSearching &&
                              _searchController.text.trim().isNotEmpty)
                            // Clean Empty State when place is not found in geocoding
                            Container(
                              margin: const EdgeInsets.only(top: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.surfaceDark
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? AppColors.cardBorderDark
                                      : AppColors.cardBorderLight,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: (isDark
                                              ? AppColors.warning400
                                              : AppColors.warning)
                                          .withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      _googleApiErrorMessage != null
                                          ? Icons.vpn_key_rounded
                                          : Icons.touch_app_outlined,
                                      color: isDark
                                          ? AppColors.warning400
                                          : AppColors.warning,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _googleApiErrorMessage != null
                                              ? 'Place search temporarily unavailable'
                                              : 'No exact match for "${_searchController.text.trim()}"',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                            color: isDark
                                                ? Colors.white
                                                : AppColors.slate900,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'Tap anywhere on the map or pan/zoom to drop the safe-zone pin directly.',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDark
                                                ? AppColors.textSecondaryDark
                                                : AppColors.slate500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Dismiss search notice',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      setState(() => _hasSearched = false);
                                      FocusScope.of(context).unfocus();
                                    },
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── 3 & 4. FLOATING QUICK ACTIONS + BOTTOM PANEL (zero overlap) ──
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Builder(
                          builder: (context) {
                            final viewportHeight =
                                MediaQuery.sizeOf(context).height;
                            final compactActions = viewportHeight < 760;
                            final landscapeTight = viewportHeight < 480;
                            final actionButtons = <Widget>[
                              if (_googleMapsApiKey.isNotEmpty)
                                _buildFloatingActionBtn(
                                  icon: _useGoogleMapsSdk
                                      ? Icons.map_outlined
                                      : Icons.layers_outlined,
                                  tooltip: _useGoogleMapsSdk
                                      ? 'Switch to OpenStreetMap'
                                      : 'Switch to Google Maps SDK',
                                  onTap: () {
                                    setState(() {
                                      _useGoogleMapsSdk = !_useGoogleMapsSdk;
                                      if (!_useGoogleMapsSdk) {
                                        _googleMapController?.dispose();
                                        _googleMapController = null;
                                      }
                                    });
                                  },
                                  color: AppColors.primaryFor(isDark),
                                ),
                              // Direct "Pin to Screen Center" Button for easy placement anywhere
                              if (canManageZone) ...[
                                _buildFloatingActionBtn(
                                  icon: Icons.add_location_alt_rounded,
                                  tooltip: 'Pin Geofence to Screen Center',
                                  onTap: _pinToScreenCenter,
                                  color: AppColors.onPrimaryFor(isDark),
                                  backgroundColor: AppColors.primaryFor(isDark),
                                ),
                                _buildFloatingActionBtn(
                                  icon: Icons.my_location,
                                  tooltip: 'Snap to My Phone GPS',
                                  onTap: _snapToPhoneLocation,
                                  color: AppColors.primaryFor(isDark),
                                ),
                              ],
                              _buildFloatingActionBtn(
                                icon: Icons.home_rounded,
                                tooltip: 'Recenter on Pinned Zone',
                                onTap: () => _animateMapTo(center, 15.5),
                                color: AppColors.primaryFor(isDark),
                              ),
                              if (caneLocation != null)
                                _buildFloatingActionBtn(
                                  icon: Icons.nordic_walking,
                                  tooltip: 'Recenter on Smart Cane',
                                  onTap: () => _animateMapTo(
                                    LatLng(
                                      caneLocation.latitude,
                                      caneLocation.longitude,
                                    ),
                                    16.0,
                                  ),
                                  color: isDark
                                      ? AppColors.warning400
                                      : AppColors.warning700,
                                ),
                              // Full-Screen Map / Collapse Panel Toggle Button
                              _buildFloatingActionBtn(
                                icon: _isPanelCollapsed
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                tooltip: _isPanelCollapsed
                                    ? 'Expand Geofencing Parameters'
                                    : 'Collapse Panel for Full-Screen Map',
                                onTap: () => setState(
                                  () => _isPanelCollapsed = !_isPanelCollapsed,
                                ),
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.slate600,
                              ),
                            ];

                            return Padding(
                              padding: EdgeInsets.fromLTRB(
                                compactActions ? 14 : 0,
                                0,
                                14,
                                compactActions ? 8 : 10,
                              ),
                              child: landscapeTight
                                  ? SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      reverse: true,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          for (int i = 0;
                                              i < actionButtons.length;
                                              i++) ...[
                                            if (i > 0) const SizedBox(width: 8),
                                            actionButtons[i],
                                          ],
                                        ],
                                      ),
                                    )
                                  : compactActions
                                      ? Wrap(
                                          alignment: WrapAlignment.end,
                                          runAlignment: WrapAlignment.end,
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: actionButtons,
                                        )
                                      : Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (int i = 0;
                                                i < actionButtons.length;
                                                i++) ...[
                                              if (i > 0)
                                                const SizedBox(height: 10),
                                              actionButtons[i],
                                            ],
                                          ],
                                        ),
                            );
                          },
                        ),
                      ),
                      AnimatedContainer(
                        duration: (MediaQuery.maybeDisableAnimationsOf(
                                    context) ==
                                true)
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        constraints: BoxConstraints(
                          maxHeight: math.min(
                            (MediaQuery.sizeOf(context).height * 0.56)
                                .clamp(130.0, 480.0),
                            (MediaQuery.sizeOf(context).height -
                                    MediaQuery.paddingOf(context).vertical -
                                    140.0)
                                .clamp(120.0, 480.0),
                          ),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          18,
                          _isPanelCollapsed ? 10 : 12,
                          18,
                          _isPanelCollapsed ? 10 : 16,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.surfaceDark
                              : AppColors.surfaceLight,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 18,
                              offset: const Offset(0, -4),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          top: false,
                          child: SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                          // Header: Geofencing Setup Title & Live Status Badge + Collapse Toggle
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Semantics(
                                  button: true,
                                  expanded: !_isPanelCollapsed,
                                  label: _isPanelCollapsed
                                      ? 'Expand Geofencing Setup'
                                      : 'Collapse Geofencing Setup',
                                  excludeSemantics: true,
                                  child: InkWell(
                                    onTap: () => setState(
                                      () => _isPanelCollapsed = !_isPanelCollapsed,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 48,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.shield_outlined,
                                            color: AppColors.primaryFor(isDark),
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              'Geofencing Setup',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: isDark
                                                    ? Colors.white
                                                    : AppColors.slate900,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            _isPanelCollapsed
                                                ? Icons.keyboard_arrow_up
                                                : Icons.keyboard_arrow_down,
                                            size: 20,
                                            color: isDark
                                                ? AppColors.textSecondaryDark
                                                : AppColors.slate500,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                _buildGeofenceStatusBadge(engineState.status),
                              ],
                            ),
                          ),

                          if (!_isPanelCollapsed) ...[
                            if (!canManageZone) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: (isDark
                                          ? AppColors.warning400
                                          : AppColors.warning700)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Read-Only Access: Emergency-Only guardians cannot modify Safe Zones.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.warning400
                                        : AppColors.warning700,
                                  ),
                                ),
                              ),
                            ] else if (hasPendingGpsNotice) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Cane GPS not yet reported — search a place or tap the map to place the Safe Zone pin.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.slate600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),

                            // Active Zone Title Display / Quick Edit & Active Switch
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? AppColors.slate900
                                          : AppColors.slate100,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isDark
                                            ? AppColors.cardBorderDark
                                            : AppColors.slate300,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.bookmark_border,
                                          size: 18,
                                          color: AppColors.primaryFor(isDark),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: TextField(
                                            controller: _labelController,
                                            enabled: canManageZone,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? Colors.white
                                                  : AppColors.slate900,
                                            ),
                                            onChanged: (_) => setState(() {}),
                                            decoration: const InputDecoration(
                                              hintText:
                                                  'Zone label (e.g. Hotel Kamlesh, Home)',
                                              border: InputBorder.none,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              filled: false,
                                              fillColor: Colors.transparent,
                                              isDense: true,
                                              contentPadding: EdgeInsets.zero,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Semantics(
                                  label: 'Enable Safe Zone alerts',
                                  toggled: _enabled,
                                  child: Switch(
                                    value: _enabled,
                                    onChanged: canManageZone
                                        ? (val) {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _hasUserEdited = true;
                                              _enabled = val;
                                            });
                                          }
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Safe Radius Label & Value Display
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    'Safe Radius Boundary:',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? AppColors.textSecondaryDark
                                          : AppColors.slate500,
                                    ),
                                  ),
                                  Text(
                                    _formatDistance(_currentRadius),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryFor(isDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),

                            // 1-Tap Radius Preset Chips (Scrollable horizontal pills from 100m to 20km)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                children: [
                                  100,
                                  250,
                                  500,
                                  1000,
                                  2000,
                                  3000,
                                  5000,
                                  10000,
                                  15000,
                                  20000,
                                ].map((preset) {
                                  final isSelected =
                                      (_currentRadius.toInt() - preset).abs() <
                                          (preset >= 1000 ? 150 : 25);
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: canManageZone
                                          ? () => _updateRadiusAndFitCamera(
                                                preset.toDouble(),
                                              )
                                          : null,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minWidth: 48,
                                          minHeight: 48,
                                        ),
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? AppColors.primaryFor(isDark)
                                                  : (isDark
                                                      ? AppColors.surfaceInsetDark
                                                      : AppColors.slate100),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: isSelected
                                                    ? AppColors.primaryFor(
                                                        isDark)
                                                    : (isDark
                                                        ? AppColors
                                                            .cardBorderDark
                                                        : AppColors
                                                            .cardBorderLight),
                                                width: isSelected ? 1.5 : 1.0,
                                              ),
                                            ),
                                            child: Text(
                                              _formatChipLabel(preset),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: isSelected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: isSelected
                                                    ? AppColors.onPrimaryFor(
                                                        isDark)
                                                    : (isDark
                                                        ? AppColors
                                                            .textPrimaryDark
                                                        : AppColors
                                                            .textPrimaryLight),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 6),

                            // Smooth Distance Slider (100m to 20,000m)
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3.5,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6.5,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 14,
                                ),
                                activeTrackColor: AppColors.primaryFor(isDark),
                                inactiveTrackColor: isDark
                                    ? AppColors.slate700
                                    : AppColors.slate300,
                                thumbColor: AppColors.primaryFor(isDark),
                              ),
                              child: Slider(
                                value: _currentRadius.clamp(100.0, 20000.0),
                                min: 100.0,
                                max: 20000.0,
                                divisions: 199,
                                onChanged: canManageZone
                                    ? (val) {
                                        setState(() {
                                          _hasUserEdited = true;
                                          _currentRadius = val;
                                        });
                                      }
                                    : null,
                                onChangeEnd: canManageZone
                                    ? (val) {
                                        _updateRadiusAndFitCamera(val);
                                      }
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Big Save Configuration Button
                            AppButton(
                              label: !canManageZone
                                  ? 'View-Only Mode'
                                  : (_isSaving
                                      ? 'Saving Geofence...'
                                      : 'Save Geofencing Boundary'),
                              icon: !canManageZone
                                  ? Icons.lock_outline
                                  : Icons.check_circle_outline,
                              isLoading: _isSaving,
                              variant: AppButtonVariant.primary,
                              onPressed: (_isSaving || !canManageZone)
                                  ? null
                                  : () => _saveSettings(activeDeviceId),
                            ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Could not load safe zone',
          message:
              'We had trouble fetching your geofence settings. Check your internet and try again.',
          onRetry: () => ref.invalidate(geofenceStreamProvider(activeDeviceId)),
        ),
      ),
      ),
    );
  }
}
