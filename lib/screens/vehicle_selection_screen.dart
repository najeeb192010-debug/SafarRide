import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/trip_quote.dart';
import '../providers/ride_provider.dart';
import '../providers/ride_quote_provider.dart';
import '../routes.dart';

class VehicleSelectionScreen extends StatefulWidget {
  const VehicleSelectionScreen({super.key});

  @override
  State<VehicleSelectionScreen> createState() => _VehicleSelectionScreenState();
}

class _VehicleSelectionScreenState extends State<VehicleSelectionScreen> {
  String _selectedVehicle = 'Bike';
  bool _isLoading = false;

  final List<Map<String, dynamic>> _vehicles = const [
    {
      'type': 'Bike',
      'icon': Icons.two_wheeler,
      'description': '1 seat · Fast & nimble',
      'baseFare': 50,
      'perKm': 15,
      'color': AppTheme.primaryGreen,
      'seats': 1,
      'maxWeightKg': 10.0,
      'maxDimensionCm': 50.0,
    },
    {
      'type': 'Rickshaw',
      'icon': Icons.local_taxi,
      'description': '3 seats · Budget friendly',
      'baseFare': 70,
      'perKm': 20,
      'color': Colors.orange,
      'seats': 3,
      'maxWeightKg': 15.0,
      'maxDimensionCm': 60.0,
    },
    {
      'type': 'Economy',
      'icon': Icons.directions_car,
      'description': '4 seats · Everyday rides',
      'baseFare': 120,
      'perKm': 35,
      'color': Colors.indigo,
      'seats': 4,
      'maxWeightKg': 20.0,
      'maxDimensionCm': 70.0,
    },
    {
      'type': 'Comfort AC',
      'icon': Icons.directions_car,
      'description': '4 seats · Air conditioned',
      'baseFare': 150,
      'perKm': 45,
      'color': Colors.purple,
      'seats': 4,
      'maxWeightKg': 25.0,
      'maxDimensionCm': 75.0,
    },
    {
      'type': 'Premium',
      'icon': Icons.directions_car,
      'description': '4 seats · Luxury rides',
      'baseFare': 200,
      'perKm': 55,
      'color': Colors.deepPurple,
      'seats': 4,
      'maxWeightKg': 30.0,
      'maxDimensionCm': 80.0,
    },
    {
      'type': 'Van',
      'icon': Icons.directions_bus,
      'description': '6 seats · Group travel',
      'baseFare': 250,
      'perKm': 60,
      'color': Colors.teal,
      'seats': 6,
      'maxWeightKg': 50.0,
      'maxDimensionCm': 100.0,
    },
  ];

  double _computeFare(Map<String, dynamic> vehicle, TripQuote quote) {
    final base = (vehicle['baseFare'] as int).toDouble();
    final perKm = (vehicle['perKm'] as int).toDouble();
    final distance = quote.distanceKm.clamp(0.0, double.infinity);
    final subtotal = base + (distance * perKm);
    final surged = subtotal * quote.surgeMultiplier;
    return ((surged * 100).round()) / 100;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<RideQuoteProvider, RideProvider>(
      builder: (context, quoteProvider, rideProvider, _) {
        final quote = quoteProvider.quote;
        final surge = quote?.surgeMultiplier ?? 1.0;
        final isSurging = surge > 1.0;

        return Scaffold(
          backgroundColor: AppTheme.backgroundLight,
          appBar: AppBar(
            title: const Text('Select Vehicle'),
            centerTitle: true,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: Column(
            children: [
              if (quote != null && isSurging) _buildSurgeBanner(surge),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _vehicles.length,
                  itemBuilder: (context, index) {
                    final vehicle = _vehicles[index];
                    final isSelected = _selectedVehicle == vehicle['type'];
                    final fare = quote != null
                        ? _computeFare(vehicle, quote)
                        : (vehicle['baseFare'] as int).toDouble();

                    return _buildVehicleCard(
                      vehicle: vehicle,
                      isSelected: isSelected,
                      fare: fare,
                      compatible: rideProvider
                          .isVehicleCompatible(vehicle['type'] as String),
                      onTap: () async {
                        if (_isLoading) return;
                        if (!rideProvider
                            .isVehicleCompatible(vehicle['type'] as String)) {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${vehicle['type']} cannot carry this parcel (max weight: ${vehicle['maxWeightKg']} kg, max dimension: ${vehicle['maxDimensionCm']} cm)',
                                style: AppTheme.lightTheme.textTheme.bodyMedium,
                              ),
                              backgroundColor: AppTheme.errorRed,
                              duration: const Duration(seconds: 3),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _isLoading = true;
                          _selectedVehicle = vehicle['type'] as String;
                        });
                        rideProvider
                            .selectVehicleType(vehicle['type'] as String);
                        await rideProvider.recalculateQuote();
                        if (!mounted) return;
                        setState(() => _isLoading = false);
                      },
                    );
                  },
                ),
              ),
              _buildPreviewBar(context, quoteProvider, rideProvider),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSurgeBanner(double surge) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: AppTheme.errorRed.withValues(alpha: 0.1),
      child: Row(
        children: [
          Icon(Icons.trending_up, color: AppTheme.errorRed, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Peak Demand Surge Active',
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.errorRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${surge.toStringAsFixed(1)}x multiplier applies',
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.errorRed.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleCard({
    required Map<String, dynamic> vehicle,
    required bool isSelected,
    required double fare,
    required bool compatible,
    required VoidCallback onTap,
  }) {
    final color = vehicle['color'] as Color;
    final maxWeight = vehicle['maxWeightKg'] as double;
    final maxDimension = vehicle['maxDimensionCm'] as double;
    return GestureDetector(
      onTap: compatible ? onTap : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : Colors.grey.shade200,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: isSelected ? color : color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  vehicle['icon'] as IconData,
                  color: isSelected ? Colors.white : color,
                  size: 26,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          vehicle['type'] as String,
                          style: AppTheme.lightTheme.textTheme.titleMedium
                              ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isSelected ? color : AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? color.withValues(alpha: 0.1)
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isSelected
                                ? 'SELECTED'
                                : '${vehicle['seats']} seats',
                            style: AppTheme.lightTheme.textTheme.labelSmall
                                ?.copyWith(
                              color:
                                  isSelected ? color : AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      vehicle['description'] as String,
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.attach_money,
                          size: 16,
                          color: AppTheme.primaryGreen,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Rs. ${fare.toStringAsFixed(0)}',
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Max: ${maxWeight.toStringAsFixed(0)} kg · ${maxDimension.toStringAsFixed(0)} cm',
                      style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.textSecondary,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected
                    ? Icons.check_circle
                    : (compatible ? Icons.chevron_right : Icons.block),
                color: isSelected
                    ? color
                    : (compatible ? AppTheme.textSecondary : AppTheme.errorRed),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewBar(
    BuildContext context,
    RideQuoteProvider quoteProvider,
    RideProvider rideProvider,
  ) {
    final quote = quoteProvider.quote;
    final canPreview = quote != null && quote.distanceKm > 0;
    final fare = canPreview
        ? _computeFare(
            _vehicles.firstWhere((v) => v['type'] == _selectedVehicle), quote)
        : 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: canPreview
                ? () => Navigator.pushNamed(
                      context,
                      AppRoutes.routePreview,
                      arguments: {
                        'vehicle': _selectedVehicle,
                        'fare': fare,
                        'quote': quote,
                        'waypoints': rideProvider.waypoints,
                      },
                    )
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  canPreview ? AppTheme.primaryGreen : Colors.grey.shade300,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              canPreview ? 'Preview Route' : 'Set pickup & drop first',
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
}
