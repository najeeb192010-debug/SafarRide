import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../app_theme.dart';
import '../models/trip_quote.dart';
import '../routes.dart';

class RoutePreviewScreen extends StatefulWidget {
  const RoutePreviewScreen({super.key});

  @override
  State<RoutePreviewScreen> createState() => _RoutePreviewScreenState();
}

class _RoutePreviewScreenState extends State<RoutePreviewScreen> {
  final MapController _mapController = MapController();
  bool _isMapLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _isMapLoading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<dynamic, dynamic>?;
    final String vehicleType = (args?['vehicle'] ?? 'Bike').toString();
    final double fare = (args?['fare'] ?? 0.0) as double;
    final TripQuote? quote = args?['quote'] as TripQuote?;
    final List<dynamic>? waypointsRaw = args?['waypoints'] as List<dynamic>?;

    final distance = quote != null ? quote.distanceKm : 0.0;
    final duration = quote != null ? quote.durationMin : 0.0;
    final pickupLabel = quote != null ? quote.pickupLabel : 'Pickup';
    final destinationLabel =
        quote != null ? quote.destinationLabel : 'Destination';
    final pickupLatLng =
        quote != null ? quote.pickupLatLng : const LatLng(24.8607, 67.0011);
    final dropLatLng = quote != null
        ? quote.destinationLatLng
        : const LatLng(24.9125, 67.0732);
    final surge = quote != null ? quote.surgeMultiplier : 1.0;

    final List<LatLng> waypoints = _parseWaypoints(waypointsRaw);
    final List<LatLng> routePoints = <LatLng>[
      if (pickupLatLng.latitude != 0.0 || pickupLatLng.longitude != 0.0)
        pickupLatLng,
      ...waypoints.where((w) => w.latitude != 0.0 || w.longitude != 0.0),
      if (dropLatLng.latitude != 0.0 || dropLatLng.longitude != 0.0) dropLatLng,
    ];

    if (!mounted) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Route Preview'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                if (_isMapLoading)
                  Container(
                    color: AppTheme.backgroundLight,
                    child: const Center(
                      child: CircularProgressIndicator(
                          color: AppTheme.primaryGreen),
                    ),
                  )
                else
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: routePoints.isNotEmpty
                          ? routePoints.first
                          : const LatLng(24.8607, 67.0011),
                      initialZoom: 14,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.safarride.app',
                      ),
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: routePoints,
                            strokeWidth: 4,
                            color: AppTheme.primaryGreen,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          if (pickupLatLng.latitude != 0.0 ||
                              pickupLatLng.longitude != 0.0)
                            Marker(
                              point: pickupLatLng,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.location_on,
                                color: AppTheme.primaryGreen,
                                size: 38,
                              ),
                            ),
                          ...waypoints
                              .where((w) =>
                                  w.latitude != 0.0 || w.longitude != 0.0)
                              .map((w) => Marker(
                                    point: w,
                                    width: 32,
                                    height: 32,
                                    child: const Icon(
                                      Icons.location_city,
                                      color: Colors.orange,
                                      size: 30,
                                    ),
                                  )),
                          if (dropLatLng.latitude != 0.0 ||
                              dropLatLng.longitude != 0.0)
                            Marker(
                              point: dropLatLng,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.flag,
                                color: Colors.red,
                                size: 38,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                if (!_isMapLoading)
                  Positioned(
                    left: 16,
                    top: 16,
                    child: _buildMapControlButton(
                      icon: Icons.add,
                      onPressed: () {},
                    ),
                  ),
                if (!_isMapLoading)
                  Positioned(
                    left: 16,
                    top: 72,
                    child: _buildMapControlButton(
                      icon: Icons.remove,
                      onPressed: () {},
                    ),
                  ),
              ],
            ),
          ),
          _buildRouteSummary(vehicleType, fare, distance, duration, pickupLabel,
              destinationLabel, surge),
          _buildConfirmRideCta(fare),
        ],
      ),
    );
  }

  List<LatLng> _parseWaypoints(List<dynamic>? waypointsRaw) {
    if (waypointsRaw == null) return <LatLng>[];
    return waypointsRaw
        .whereType<Map<String, dynamic>>()
        .map((w) {
          final lat = (w['latitude'] ?? 0.0).toDouble();
          final lng = (w['longitude'] ?? 0.0).toDouble();
          return LatLng(lat, lng);
        })
        .where((w) => w.latitude != 0.0 || w.longitude != 0.0)
        .toList();
  }

  Widget _buildRouteSummary(
    String vehicleType,
    double fare,
    double distance,
    double duration,
    String pickupLabel,
    String destinationLabel,
    double surge,
  ) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pickupLabel,
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Pickup',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.directions,
                  size: 16,
                  color: AppTheme.primaryGreen,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      destinationLabel,
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Destination',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                vehicleType,
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (surge > 1.0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.errorRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Surge ${surge.toStringAsFixed(1)}x',
                    style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${distance.toStringAsFixed(1)} km · ~${duration.toInt()} min',
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              Text(
                'PKR ${fare.toStringAsFixed(0)}',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  color: AppTheme.primaryGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Cash',
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const Icon(
                Icons.money,
                color: AppTheme.primaryGreen,
                size: 18,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmRideCta(double fare) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.scanning);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Confirm Ride · PKR ${fare.toStringAsFixed(0)}',
              style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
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
}
