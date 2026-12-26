import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/trip_quote.dart';
import '../providers/ride_quote_provider.dart';
import '../providers/ride_provider.dart';
import '../routes.dart';

class DestinationScreen extends StatefulWidget {
  const DestinationScreen({super.key});

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen> {
  final TextEditingController _pickupController = TextEditingController();
  final TextEditingController _destinationController = TextEditingController();
  bool _pinLocation = false;
  bool _isConfirming = false;
  bool _isLoadingRecent = false;
  String? _activeField; // 'pickup' | 'destination'

  Map<String, dynamic>? _pickupPlace;
  Map<String, dynamic>? _dropPlace;

  // Waypoints state for multi-stop trips
  final List<Map<String, dynamic>> _waypoints = [];
  final TextEditingController _waypointController = TextEditingController();
  final bool _isAddingWaypoint = false;

  @override
  void initState() {
    super.initState();
    _loadRecentPlaces();
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _destinationController.dispose();
    _waypointController.dispose();
    super.dispose();
  }

  Future<void> _loadRecentPlaces() async {
    if (!mounted) return;
    setState(() => _isLoadingRecent = true);
    await context.read<RideProvider>().ensureRecentPlacesLoaded();
    if (!mounted) return;
    setState(() => _isLoadingRecent = false);
  }

  List<Map<String, dynamic>> get _recentPlaces {
    final provider = context.read<RideProvider>();
    return provider.recentPlaces;
  }

  void _clearField(String field) {
    setState(() {
      if (field == 'pickup') {
        _pickupController.clear();
        _pickupPlace = null;
        // Clear waypoints if pickup is cleared
        if (_waypoints.isNotEmpty) {
          _waypoints.clear();
          context.read<RideProvider>().clearWaypoints();
        }
      } else {
        _destinationController.clear();
        _dropPlace = null;
      }
      _activeField = field;
    });
    context.read<RideProvider>().clearLocationState();
  }

  void _swapFields() {
    if (!mounted) return;
    setState(() {
      final pickupText = _pickupController.text;
      final pickupPlace = _pickupPlace;
      _pickupController.text = _destinationController.text;
      _pickupPlace = _dropPlace;
      _destinationController.text = pickupText;
      _dropPlace = pickupPlace;
      _activeField = 'pickup';
    });
    context.read<RideProvider>().clearLocationState();
  }

  String? _validateSubmission() {
    final pickup = _pickupController.text.trim();
    final destination = _destinationController.text.trim();
    if (pickup.isEmpty || destination.isEmpty) {
      return 'Please enter both pickup and destination';
    }
    if (pickup.toLowerCase() == destination.toLowerCase()) {
      return 'Pickup and destination cannot be the same';
    }
    return null;
  }

  // ---- Waypoints management ----
  void _addWaypoint() {
    final label = _waypointController.text.trim();
    if (label.isEmpty) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a stop location'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    final rideProvider = context.read<RideProvider>();
    if (_waypoints.length >= rideProvider.waypoints.length + 5) {
      // Limit enforced in provider too
    }
    final existing = _waypoints
        .any((wp) => wp['label']?.toLowerCase() == label.toLowerCase());
    if (existing) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This stop is already added'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }
    setState(() {
      _waypoints.add({
        'label': label,
        'address': label,
        'latitude': 24.8607 + (_waypoints.length * 0.01),
        'longitude': 67.0011 + (_waypoints.length * 0.01),
      });
      _waypointController.clear();
    });
    _updateProviderWaypoints(rideProvider: context.read<RideProvider>());
  }

  void _removeWaypoint(int index) {
    setState(() {
      _waypoints.removeAt(index);
    });
    _updateProviderWaypoints(rideProvider: context.read<RideProvider>());
  }

  void _updateProviderWaypoints({required RideProvider rideProvider}) {
    rideProvider.setWaypoints(_waypoints);
  }

  Future<void> _confirmDestination() async {
    if (_isConfirming) return;
    final error = _validateSubmission();
    if (error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _isConfirming = true);
    final rideProvider = context.read<RideProvider>();
    final quoteProvider = context.read<RideQuoteProvider>();

    final pickup = _pickupController.text.trim();
    final destination = _destinationController.text.trim();

    _pickupPlace = {
      'label': pickup,
      'address': pickup,
      'latitude': 24.8607,
      'longitude': 67.0011,
    };
    _dropPlace = {
      'label': destination,
      'address': destination,
      'latitude': 24.9125,
      'longitude': 67.0732,
    };

    rideProvider.setPickupLocation(_pickupPlace!);
    rideProvider.setDropLocation(_dropPlace!);

    // Pass waypoints if any
    if (_waypoints.isNotEmpty) {
      rideProvider.setWaypoints(_waypoints);
    }

    try {
      await rideProvider.addRecentPlace(_dropPlace!);
    } catch (_) {
      // Non-fatal: recent place persistence failure should not block confirmation.
    }

    quoteProvider.setQuote(
      TripQuote(
        quoteId: 'Q_${DateTime.now().millisecondsSinceEpoch}',
        pickupLabel: pickup,
        destinationLabel: destination,
        pickupLatLng: const LatLng(24.8607, 67.0011),
        destinationLatLng: const LatLng(24.9125, 67.0732),
        distanceKm: 0.0,
        durationMin: 0.0,
        vehicleTier: 'Bike',
        surgeMultiplier: 1.0,
        baseFare: 0.0,
        perKmRate: 0.0,
        perMinRate: 0.0,
        bookingFee: 0.0,
        discountAmount: 0.0,
        minimumFare: 0.0,
        currency: 'PKR',
      ),
    );

    if (!mounted) return;
    setState(() => _isConfirming = false);
    Navigator.pop(context);
  }

  void _selectRecentPlace(Map<String, dynamic> place) {
    final provider = context.read<RideProvider>();
    provider.setError(null);
    setState(() {
      if (_activeField == 'destination' ||
          _destinationController.text.isEmpty) {
        _destinationController.text = place['label'] ?? '';
        _dropPlace = place;
        provider.setDropLocation(place);
        _activeField = 'pickup';
      } else {
        _pickupController.text = place['label'] ?? '';
        _pickupPlace = place;
        provider.setPickupLocation(place);
        _activeField = 'destination';
      }
    });
  }

  Widget _buildSearchField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool focused,
    required String field,
    required Map<String, dynamic>? place,
  }) {
    final hasText = controller.text.isNotEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        autofocus: focused,
        onTap: () {
          setState(() => _activeField = field);
        },
        onChanged: (_) {
          setState(() => _activeField = field);
        },
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: AppTheme.primaryGreen),
          hintText: label,
          hintStyle: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textSecondary,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          suffixIcon: hasText
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 20),
                  onPressed: () => _clearField(field),
                  color: AppTheme.textSecondary,
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildSwapButton() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _swapFields,
          icon: const Icon(Icons.swap_vert, size: 20),
          label: const Text(
            'Swap Pickup & Drop',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.primaryGreen,
            side: const BorderSide(color: AppTheme.primaryGreen),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentPlacesSection() {
    final places = _recentPlaces;
    if (places.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Places',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              TextButton(
                onPressed: () async {
                  await context.read<RideProvider>().clearRecentPlaces();
                  setState(() {});
                },
                child: const Text('Clear All'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: places.length,
            itemBuilder: (context, index) {
              final place = places[index];
              return Container(
                width: 200,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                child: Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _selectRecentPlace(place),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.history,
                                size: 16,
                                color: AppTheme.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  place['label'] ?? '',
                                  style: AppTheme
                                      .lightTheme.textTheme.bodyMedium
                                      ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            place['address'] ?? '',
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPinToggle() {
    return SwitchListTile(
      title: const Text('Pin Location'),
      subtitle: const Text('Manually place pin on map'),
      value: _pinLocation,
      onChanged: (value) => setState(() => _pinLocation = value),
      activeColor: AppTheme.primaryGreen,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    );
  }

  Widget _buildAddStop() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Intermediate Stops',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_waypoints.isNotEmpty)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _waypoints.clear();
                      context.read<RideProvider>().clearWaypoints();
                    });
                  },
                  child: const Text('Clear All'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _waypointController,
                decoration: const InputDecoration(
                  labelText: 'Add stop location',
                  hintText: 'Enter stop address',
                  prefixIcon: Icon(Icons.add_location),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 56,
              child: ElevatedButton(
                onPressed: _isAddingWaypoint ? null : _addWaypoint,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: _buildAddStopButtonChild(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_waypoints.isNotEmpty) ...[
          SizedBox(
            height: 100,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _waypoints.length,
              itemBuilder: (context, index) {
                final wp = _waypoints[index];
                return Container(
                  width: 200,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  child: Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _removeWaypoint(index),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.stop,
                                  size: 16,
                                  color: AppTheme.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    wp['label'] ?? '',
                                    style: AppTheme
                                        .lightTheme.textTheme.bodyMedium
                                        ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  child: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: AppTheme.errorRed,
                                  ),
                                  onTap: () => _removeWaypoint(index),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              wp['address'] ?? '',
                              style: AppTheme.lightTheme.textTheme.bodySmall
                                  ?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAddStopButtonChild() {
    if (_isAddingWaypoint) {
      return const SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          color: Colors.white,
          strokeWidth: 2,
        ),
      );
    }
    return const Icon(Icons.add, size: 20);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Where to?'),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  _buildSearchField(
                    label: 'Enter pickup location',
                    controller: _pickupController,
                    icon: Icons.location_on,
                    focused: true,
                    field: 'pickup',
                    place: _pickupPlace,
                  ),
                  const SizedBox(height: 12),
                  _buildSwapButton(),
                  const SizedBox(height: 12),
                  _buildSearchField(
                    label: 'Enter destination',
                    controller: _destinationController,
                    icon: Icons.flag,
                    focused: false,
                    field: 'destination',
                    place: _dropPlace,
                  ),
                  const SizedBox(height: 24),
                  if (_isLoadingRecent)
                    const Center(
                      child: CircularProgressIndicator(
                        color: AppTheme.primaryGreen,
                      ),
                    )
                  else ...[
                    _buildRecentPlacesSection(),
                  ],
                  const SizedBox(height: 16),
                  _buildPinToggle(),
                  _buildAddStop(),
                  const Divider(height: 1),
                  ListTile(
                    leading:
                        const Icon(Icons.map, color: AppTheme.primaryGreen),
                    title: const Text('Pin on Map'),
                    subtitle: const Text('Adjust location on map'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushNamed(context, AppRoutes.map),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton(
                onPressed: (_isConfirming || _isLoadingRecent)
                    ? null
                    : _confirmDestination,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isConfirming
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Confirm Destination',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
