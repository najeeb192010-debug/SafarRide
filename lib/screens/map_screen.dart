import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../app_theme.dart';
import '../providers/ride_provider.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _mapController;
  bool _isMapLoading = true;
  final LatLng _currentLocation =
      const LatLng(24.8607, 67.0011); // Karachi default
  LatLng? _pickupLocation;
  LatLng? _dropLocation;
  String _pickupAddress = 'Set pickup location';
  String _dropAddress = 'Set drop location';
  double _distanceKm = 0.0;
  int _estimatedTimeMin = 0;
  double _fare = 0.0;
  String _selectedLocationType = 'pickup';

  // Mock markers for when map doesn't load
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  void _loadInitialData() {
    final rideProvider = context.read<RideProvider>();
    if (rideProvider.pickupLocation != null) {
      _pickupLocation = LatLng(
        rideProvider.pickupLocation!['latitude'] ?? 24.8607,
        rideProvider.pickupLocation!['longitude'] ?? 67.0011,
      );
      _pickupAddress =
          rideProvider.pickupLocation!['address'] ?? 'Pickup Location';
    }
    if (rideProvider.dropLocation != null) {
      _dropLocation = LatLng(
        rideProvider.dropLocation!['latitude'] ?? 24.8607,
        rideProvider.dropLocation!['longitude'] ?? 67.0011,
      );
      _dropAddress = rideProvider.dropLocation!['address'] ?? 'Drop Location';
    }
    _updateMarkers();
    _calculateRoute();

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isMapLoading = false);
    });
  }

  void _updateMarkers() {
    _markers.clear();

    // Current location marker (blue dot)
    _markers.add(
      Marker(
        markerId: const MarkerId('current_location'),
        position: _currentLocation,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(title: 'My Location'),
      ),
    );

    // Pickup marker (green pin)
    if (_pickupLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('pickup'),
          position: _pickupLocation!,
          icon:
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(title: 'Pickup', snippet: _pickupAddress),
        ),
      );
    }

    // Drop marker (red pin)
    if (_dropLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('drop'),
          position: _dropLocation!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(title: 'Drop', snippet: _dropAddress),
        ),
      );
    }
  }

  void _calculateRoute() {
    if (_pickupLocation != null && _dropLocation != null) {
      _polylines.clear();
      _polylines.add(
        Polyline(
          polylineId: const PolylineId('route'),
          points: [_pickupLocation!, _dropLocation!],
          color: AppTheme.primaryGreen,
          width: 4,
          patterns: [PatternItem.dash(20), PatternItem.gap(10)],
        ),
      );

      // Calculate distance (Haversine formula)
      _distanceKm = _calculateDistance(_pickupLocation!, _dropLocation!);
      _estimatedTimeMin = (_distanceKm * 2.5).ceil(); // ~2.5 min per km in city

      // Calculate fare based on selected vehicle type
      final rideProvider = context.read<RideProvider>();
      _fare =
          rideProvider.calculateFare(promoCode: rideProvider.appliedPromoCode);
    }
  }

  double _calculateDistance(LatLng start, LatLng end) {
    const double earthRadius = 6371; // km
    final double lat1 = start.latitude * (3.14159 / 180);
    final double lat2 = end.latitude * (3.14159 / 180);
    final double deltaLat = (end.latitude - start.latitude) * (3.14159 / 180);
    final double deltaLon = (end.longitude - start.longitude) * (3.14159 / 180);

    final double a = math.sin(deltaLat / 2) * math.sin(deltaLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(deltaLon / 2) *
            math.sin(deltaLon / 2);
    final double c = 2 * math.asin(math.sqrt(a));

    return earthRadius * c;
  }

  void _onMapTap(LatLng position) {
    setState(() {
      if (_selectedLocationType == 'pickup') {
        _pickupLocation = position;
        _pickupAddress =
            'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
      } else {
        _dropLocation = position;
        _dropAddress =
            'Lat: ${position.latitude.toStringAsFixed(4)}, Lng: ${position.longitude.toStringAsFixed(4)}';
      }
      _updateMarkers();
      _calculateRoute();
    });
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    setState(() => _isMapLoading = false);
  }

  void _goToCurrentLocation() {
    if (_mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(_currentLocation, 16),
      );
    }
  }

  void _confirmLocation() {
    if (_pickupLocation == null || _dropLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please set both pickup and drop locations',
              style: AppTheme.lightTheme.textTheme.bodyMedium),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    final rideProvider = context.read<RideProvider>();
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Location'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          // Google Map
          _isMapLoading
              ? Container(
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
              : GoogleMap(
                  onMapCreated: _onMapCreated,
                  initialCameraPosition: CameraPosition(
                    target: _pickupLocation ?? _currentLocation,
                    zoom: 14,
                  ),
                  onTap: _onMapTap,
                  markers: _markers,
                  polylines: _polylines,
                  myLocationEnabled: true,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  compassEnabled: true,
                  trafficEnabled: false,
                  buildingsEnabled: true,
                  // TODO: Add Google Maps API Key in .env
                ),

          // Map controls (Zoom + Current Location)
          if (!_isMapLoading) ...[
            Positioned(
              right: 16,
              top: 16,
              child: Column(
                children: [
                  _buildMapControlButton(
                    icon: Icons.add,
                    onPressed: () =>
                        _mapController?.animateCamera(CameraUpdate.zoomIn()),
                  ),
                  const SizedBox(height: 8),
                  _buildMapControlButton(
                    icon: Icons.remove,
                    onPressed: () =>
                        _mapController?.animateCamera(CameraUpdate.zoomOut()),
                  ),
                  const SizedBox(height: 8),
                  _buildMapControlButton(
                    icon: Icons.my_location,
                    onPressed: _goToCurrentLocation,
                  ),
                ],
              ),
            ),
          ],

          // Bottom Sheet
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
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
                  // Drag handle
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Location type selector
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

                  const SizedBox(height: 16),

                  // Pickup address
                  _buildAddressRow(
                    icon: Icons.location_on,
                    iconColor: AppTheme.primaryGreen,
                    label: 'Pickup',
                    address: _pickupAddress,
                    isSelected: _selectedLocationType == 'pickup',
                  ),

                  const SizedBox(height: 12),

                  // Drop address
                  _buildAddressRow(
                    icon: Icons.flag,
                    iconColor: Colors.red,
                    label: 'Drop',
                    address: _dropAddress,
                    isSelected: _selectedLocationType == 'drop',
                  ),

                  if (_distanceKm > 0) ...[
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    // Distance, Time, Fare
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildInfoItem(
                              icon: Icons.straighten,
                              value: '${_distanceKm.toStringAsFixed(1)} KM',
                              label: 'Distance',
                            ),
                          ),
                          Expanded(
                            child: _buildInfoItem(
                              icon: Icons.timer,
                              value: '$_estimatedTimeMin min',
                              label: 'Time',
                            ),
                          ),
                          Expanded(
                            child: _buildInfoItem(
                              icon: Icons.currency_rupee,
                              value: 'Rs. ${_fare.toStringAsFixed(0)}',
                              label: 'Fare',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // Confirm button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed:
                            (_pickupLocation != null && _dropLocation != null)
                                ? _confirmLocation
                                : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 4,
                        ),
                        child: Text(
                          'Confirm Location',
                          style: AppTheme.lightTheme.textTheme.titleMedium
                              ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, color: AppTheme.primaryGreen),
        onPressed: onPressed,
        tooltip: '',
      ),
    );
  }

  Widget _buildAddressRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String address,
    required bool isSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(
            color: isSelected ? iconColor : Colors.grey.shade300,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(12),
          color: isSelected
              ? iconColor.withValues(alpha: 0.05)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    address,
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: isSelected
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.w500 : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: iconColor, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: AppTheme.primaryGreen, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: AppTheme.textPrimary,
          ),
        ),
        Text(
          label,
          style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}
