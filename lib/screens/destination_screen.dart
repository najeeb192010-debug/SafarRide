import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/trip_quote.dart';
import '../providers/ride_quote_provider.dart';
import '../routes.dart';

class DestinationScreen extends StatefulWidget {
  const DestinationScreen({super.key});

  @override
  State<DestinationScreen> createState() => _DestinationScreenState();
}

class _DestinationScreenState extends State<DestinationScreen> {
  int _selectedTab = 0;
  final TextEditingController _destinationController = TextEditingController();
  final TextEditingController _pickupController = TextEditingController();
  bool _pinLocation = false;

  @override
  void dispose() {
    _destinationController.dispose();
    _pickupController.dispose();
    super.dispose();
  }

  void _confirmDestination() {
    final quoteProvider = context.read<RideQuoteProvider>();
    final pickup = _pickupController.text.trim();
    final destination = _destinationController.text.trim();

    if (pickup.isEmpty || destination.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please enter both pickup and destination'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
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

    Navigator.pop(context);
  }

  Widget _buildSearchField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    required bool focused,
  }) {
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
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: AppTheme.primaryGreen),
          hintText: label,
          hintStyle: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
            color: AppTheme.textSecondary,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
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
      child: SegmentedButton<int>(
        selected: {_selectedTab},
        onSelectionChanged: (Set<int> tabs) {
          setState(() => _selectedTab = tabs.first);
        },
        segments: const [
          ButtonSegment<int>(
            value: 0,
            label: Text('Destination'),
            icon: Icon(Icons.flag, size: 18),
          ),
          ButtonSegment<int>(
            value: 1,
            label: Text('Pickup'),
            icon: Icon(Icons.location_on, size: 18),
          ),
        ],
      ),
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
    return ListTile(
      leading: const Icon(Icons.add_location, color: AppTheme.primaryGreen),
      title: const Text('Add Stop'),
      subtitle: const Text('Add an intermediate stop'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add Stop coming soon')),
        );
      },
    );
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
          _buildTabBar(),
          if (_selectedTab == 0) ...[
            _buildSearchField(
              label: 'Enter destination',
              controller: _destinationController,
              icon: Icons.flag,
              focused: true,
            ),
          ] else ...[
            _buildSearchField(
              label: 'Enter pickup location',
              controller: _pickupController,
              icon: Icons.location_on,
              focused: true,
            ),
            _buildSearchField(
              label: 'Enter destination',
              controller: _destinationController,
              icon: Icons.flag,
              focused: false,
            ),
          ],
          _buildPinToggle(),
          _buildAddStop(),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.map, color: AppTheme.primaryGreen),
            title: const Text('Pin on Map'),
            subtitle: const Text('Adjust location on map'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, AppRoutes.map),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton(
                onPressed: _confirmDestination,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Confirm Destination',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
