import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/trip_quote.dart';
import '../providers/ride_provider.dart';
import '../providers/ride_quote_provider.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  bool _isMapLoading = true;
  double _currentZoom = 14.0;

  LatLng _currentLocation = const LatLng(24.8607, 67.0011); // Karachi fallback
  bool _isLocating = false;
  LatLng? _pickupLocation;
  LatLng? _dropLocation;
  String _pickupAddress = 'Set pickup location';
  String _dropAddress = 'Set drop location';
  double _distanceKm = 0.0;
  int _estimatedTimeMin = 0;
  double _fare = 0.0;
  String _selectedLocationType = 'pickup';

  final List<Marker> _markers = [];
  final List<Polyline> _polylines = [];

  // Location & ETA guards
  Timer? _etaCountdownTimer;
  DateTime? _lastLocationUpdate; // Duplicate-event deduplication
  static const Duration _etaTickInterval = Duration(seconds: 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadInitialData();
    });
  }

  Future<void> _loadInitialData() async {
    final rideProvider = context.read<RideProvider>();
    if (rideProvider.pickupLocation != null) {
      _pickupLocation = LatLng(
        (rideProvider.pickupLocation!['latitude'] as num?)?.toDouble() ??
            24.8607,
        (rideProvider.pickupLocation!['longitude'] as num?)?.toDouble() ??
            67.0011,
      );
      _pickupAddress = rideProvider.pickupLocation!['address']?.toString() ??
          'Pickup Location';
    }
    if (rideProvider.dropLocation != null) {
      _dropLocation = LatLng(
        (rideProvider.dropLocation!['latitude'] as num?)?.toDouble() ?? 24.8607,
        (rideProvider.dropLocation!['longitude'] as num?)?.toDouble() ??
            67.0011,
      );
      _dropAddress =
          rideProvider.dropLocation!['address']?.toString() ?? 'Drop Location';
    }
    _updateMarkers();
    _calculateRoute();
    if (mounted) {
      setState(() => _isMapLoading = false);
    }
    await _fetchAndCenterCurrentLocation(moveMap: true, showMessages: true);
  }

  void _updateMarkers() {
    _markers.clear();

    _markers.add(
      Marker(
        point: _currentLocation,
        width: 34,
        height: 34,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
          ),
        ),
      ),
    );

    if (_pickupLocation != null) {
      _markers.add(
        Marker(
          point: _pickupLocation!,
          width: 40,
          height: 40,
          child: const Icon(
            Icons.location_on,
            color: AppTheme.primaryGreen,
            size: 38,
          ),
        ),
      );
    }

    if (_dropLocation != null) {
      _markers.add(
        Marker(
          point: _dropLocation!,
          width: 40,
          height: 40,
          child: const Icon(
            Icons.flag,
            color: Colors.red,
            size: 34,
          ),
        ),
      );
    }
  }

  void _calculateRoute() {
    _polylines.clear();
    if (_pickupLocation != null && _dropLocation != null) {
      if (!_isValidCoordinate(
              _pickupLocation!.latitude, _pickupLocation!.longitude) ||
          !_isValidCoordinate(
              _dropLocation!.latitude, _dropLocation!.longitude)) {
        _distanceKm = 0.0;
        _estimatedTimeMin = 0;
        _fare = 0.0;
        return;
      }
      _polylines.add(
        Polyline(
          points: [_pickupLocation!, _dropLocation!],
          strokeWidth: 4,
          color: AppTheme.primaryGreen,
        ),
      );

      _distanceKm = _calculateDistance(_pickupLocation!, _dropLocation!);
      _estimatedTimeMin = (_distanceKm * 2.5).ceil();
      final rideProvider = context.read<RideProvider>();
      _fare =
          rideProvider.calculateFare(promoCode: rideProvider.appliedPromoCode);
      _startEtaCountdown();
    } else {
      _distanceKm = 0.0;
      _estimatedTimeMin = 0;
      _fare = 0.0;
    }
  }

  double _calculateDistance(LatLng start, LatLng end) {
    const double earthRadius = 6371;
    final double lat1 = start.latitude * (math.pi / 180);
    final double lat2 = end.latitude * (math.pi / 180);
    final double deltaLat = (end.latitude - start.latitude) * (math.pi / 180);
    final double deltaLon = (end.longitude - start.longitude) * (math.pi / 180);

    final double a = math.sin(deltaLat / 2) * math.sin(deltaLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(deltaLon / 2) *
            math.sin(deltaLon / 2);
    final double c = 2 * math.asin(math.sqrt(a));

    return earthRadius * c;
  }

  void _onMapTap(LatLng position) {
    if (_selectedLocationType == 'pickup') {
      _setPickupLocationSafe(position,
          'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}');
    } else {
      _setDropLocationSafe(position,
          'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}');
    }
    _startEtaCountdown();
  }

  void _zoomBy(double delta) {
    final nextZoom = (_currentZoom + delta).clamp(3.0, 19.0);
    _currentZoom = nextZoom;
    final center = _pickupLocation ?? _currentLocation;
    _mapController.move(center, nextZoom);
  }

  Future<void> _fetchAndCenterCurrentLocation(
      {bool moveMap = true, bool showMessages = true}) async {
    if (_isLocating) return;
    if (mounted) {
      setState(() => _isLocating = true);
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted && showMessages) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Please turn on GPS / Location Services')),
          );
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted && showMessages) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Location permission is required to center map on your position')),
          );
        }
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        ).timeout(const Duration(seconds: 10), onTimeout: () {
          throw TimeoutException('Location request timed out');
        });
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }

      if (position != null && mounted) {
        final liveLatLng = LatLng(position.latitude, position.longitude);
        if (!_isValidCoordinate(liveLatLng.latitude, liveLatLng.longitude)) {
          if (mounted && showMessages) {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Invalid GPS location received'),
                backgroundColor: AppTheme.errorRed,
              ),
            );
          }
          return;
        }
        setState(() {
          _currentLocation = liveLatLng;
          if (_pickupLocation == null) {
            _pickupLocation = liveLatLng;
            _pickupAddress =
                'Lat: ${liveLatLng.latitude.toStringAsFixed(4)}, Lng: ${liveLatLng.longitude.toStringAsFixed(4)}';
          }
          _currentZoom = 16.0;
        });
        _updateMarkers();
        _calculateRoute();
        if (moveMap) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _mapController.move(_currentLocation, _currentZoom);
            }
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _goToCurrentLocation() {
    _fetchAndCenterCurrentLocation(moveMap: true, showMessages: true);
  }

  void _confirmLocation() {
    if (_pickupLocation == null || _dropLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please set both pickup and drop locations'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final rideProvider = context.read<RideProvider>();
    final quoteProvider = context.read<RideQuoteProvider>();
    rideProvider.setPickupLocation({
      'latitude': _pickupLocation!.latitude,
      'longitude': _pickupLocation!.longitude,
      'address': _pickupAddress,
    });
    rideProvider.setDropLocation({
      'latitude': _dropLocation!.latitude,
      'longitude': _dropLocation!.longitude,
      'address': _dropAddress,
    });
    rideProvider.setDistanceKm(_distanceKm);

    // Update shared TripQuote and clear stale totals until recalculated
    quoteProvider.setQuote(
      TripQuote(
        quoteId: 'Q_${DateTime.now().millisecondsSinceEpoch}',
        pickupLabel: _pickupAddress,
        destinationLabel: _dropAddress,
        pickupLatLng: _pickupLocation!,
        destinationLatLng: _dropLocation!,
        distanceKm: _distanceKm,
        durationMin: _estimatedTimeMin.toDouble(),
        vehicleTier: rideProvider.selectedVehicleType,
        surgeMultiplier: 1.0,
        baseFare: 0.0,
        perKmRate: 0.0,
        perMinRate: 0.0,
        bookingFee: 0.0,
        discountAmount: 0.0,
        minimumFare: 0.0,
        subtotalFare: 0.0,
        totalFare: 0.0,
        currency: 'PKR',
      ),
    );

    Navigator.pop(context, {
      'pickup': {
        'latitude': _pickupLocation!.latitude,
        'longitude': _pickupLocation!.longitude,
        'address': _pickupAddress,
      },
      'drop': {
        'latitude': _dropLocation!.latitude,
        'longitude': _dropLocation!.longitude,
        'address': _dropAddress,
      },
    });
  }

  @override
  void dispose() {
    _etaCountdownTimer?.cancel();
    super.dispose();
  }

  // ---- Location & ETA Guards ----

  /// Validates that coordinates are finite and within valid geographic bounds.
  bool _isValidCoordinate(double lat, double lng) {
    return lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180 &&
        !(lat == 0.0 && lng == 0.0); // Reject null island default
  }

  /// Duplicate-event deduplication: ignores updates older than the last seen.
  bool _isStaleOrDuplicate(DateTime timestamp) {
    if (_lastLocationUpdate == null) return false;
    return timestamp.isBefore(_lastLocationUpdate!) ||
        timestamp.isAtSameMomentAs(_lastLocationUpdate!);
  }

  void _recordLocationUpdate(DateTime timestamp) {
    _lastLocationUpdate = timestamp;
  }

  /// Starts ETA countdown for the route.
  void _startEtaCountdown() {
    _etaCountdownTimer?.cancel();
    if (_estimatedTimeMin <= 0) return;
    _etaCountdownTimer = Timer.periodic(_etaTickInterval, (_) {
      if (!mounted) return;
      setState(() {
        if (_estimatedTimeMin > 0) {
          _estimatedTimeMin--;
        } else {
          _etaCountdownTimer?.cancel();
        }
      });
    });
  }

  /// Safely updates pickup location with coordinate validation and deduplication.
  void _setPickupLocationSafe(LatLng position, String address) {
    if (!_isValidCoordinate(position.latitude, position.longitude)) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid pickup coordinates'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    final now = DateTime.now();
    if (_isStaleOrDuplicate(now)) return;
    _recordLocationUpdate(now);
    setState(() {
      _pickupLocation = position;
      _pickupAddress = address;
    });
    _updateMarkers();
    _calculateRoute();
  }

  /// Safely updates drop location with coordinate validation and deduplication.
  void _setDropLocationSafe(LatLng position, String address) {
    if (!_isValidCoordinate(position.latitude, position.longitude)) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid drop coordinates'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
      return;
    }
    final now = DateTime.now();
    if (_isStaleOrDuplicate(now)) return;
    _recordLocationUpdate(now);
    setState(() {
      _dropLocation = position;
      _dropAddress = address;
    });
    _updateMarkers();
    _calculateRoute();
  }

  @override
  Widget build(BuildContext context) {
    final initialCenter = _pickupLocation ?? _currentLocation;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Location'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Back to Search',
              style: TextStyle(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_isMapLoading)
            Container(
              color: AppTheme.backgroundLight,
              child: const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: AppTheme.primaryGreen),
                    SizedBox(height: 16),
                    Text(
                      'Map Loading...',
                      style: TextStyle(
                          fontSize: 16, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            )
          else
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: _currentZoom,
                onTap: (_, point) => _onMapTap(point),
                onPositionChanged: (camera, _) {
                  _currentZoom = camera.zoom;
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.safarride.app',
                ),
                PolylineLayer(polylines: _polylines),
                MarkerLayer(markers: _markers),
              ],
            ),
          if (!_isMapLoading)
            Positioned(
              right: 16,
              top: 16,
              child: Column(
                children: [
                  _buildMapControlButton(
                    icon: Icons.add,
                    onPressed: () => _zoomBy(1.0),
                  ),
                  const SizedBox(height: 8),
                  _buildMapControlButton(
                    icon: Icons.remove,
                    onPressed: () => _zoomBy(-1.0),
                  ),
                  const SizedBox(height: 8),
                  _buildMapControlButton(
                    icon: Icons.my_location,
                    onPressed: _goToCurrentLocation,
                  ),
                ],
              ),
            ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(
                                () => _selectedLocationType = 'pickup'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: _selectedLocationType == 'pickup'
                                    ? AppTheme.primaryGreen
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.location_on,
                                    size: 18,
                                    color: _selectedLocationType == 'pickup'
                                        ? Colors.white
                                        : AppTheme.primaryGreen,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Pickup',
                                    style: AppTheme
                                        .lightTheme.textTheme.labelLarge
                                        ?.copyWith(
                                      color: _selectedLocationType == 'pickup'
                                          ? Colors.white
                                          : AppTheme.primaryGreen,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _selectedLocationType = 'drop'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: _selectedLocationType == 'drop'
                                    ? Colors.red
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.flag,
                                    size: 18,
                                    color: _selectedLocationType == 'drop'
                                        ? Colors.white
                                        : Colors.red,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Drop',
                                    style: AppTheme
                                        .lightTheme.textTheme.labelLarge
                                        ?.copyWith(
                                      color: _selectedLocationType == 'drop'
                                          ? Colors.white
                                          : Colors.red,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildAddressRow(
                    icon: Icons.location_on,
                    iconColor: AppTheme.primaryGreen,
                    label: 'Pickup',
                    address: _pickupAddress,
                  ),
                  const SizedBox(height: 8),
                  _buildAddressRow(
                    icon: Icons.flag,
                    iconColor: Colors.red,
                    label: 'Drop',
                    address: _dropAddress,
                  ),
                  if (_distanceKm > 0) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Distance: ${_distanceKm.toStringAsFixed(1)} km (~$_estimatedTimeMin min)',
                            style: AppTheme.lightTheme.textTheme.bodyMedium
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Text(
                            'PKR ${_fare.toStringAsFixed(0)}',
                            style: AppTheme.lightTheme.textTheme.titleMedium
                                ?.copyWith(
                              color: AppTheme.primaryGreen,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _confirmLocation,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Confirm Location'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapControlButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, color: Colors.black87),
        onPressed: onPressed,
      ),
    );
  }

  Widget _buildAddressRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String address,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Expanded(
            child: Text(
              address,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
