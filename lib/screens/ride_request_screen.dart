import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../providers/ride_provider.dart';
import '../models/ride_model.dart';
import '../routes.dart';

class RideRequestScreen extends StatefulWidget {
  const RideRequestScreen({super.key});

  @override
  State<RideRequestScreen> createState() => _RideRequestScreenState();
}

class _RideRequestScreenState extends State<RideRequestScreen> {
  String _selectedPayment = 'Cash';
  final List<String> _paymentMethods = [
    'Cash',
    'JazzCash',
    'EasyPaisa',
    'Card'
  ];

  // Parcel declaration state
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _lengthController = TextEditingController();
  final TextEditingController _widthController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();

  @override
  void dispose() {
    _weightController.dispose();
    _lengthController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Request Ride'),
        centerTitle: true,
      ),
      body: Consumer<RideProvider>(
        builder: (context, rideProvider, _) {
          final pickup = rideProvider.pickupLocation;
          final drop = rideProvider.dropLocation;
          final distance = rideProvider.distanceKm;
          final pickupDist = rideProvider.pickupDistanceKm;
          final waitingMins = rideProvider.waitingMinutes;
          final timeMin = distance > 0 ? (distance * 2.5).ceil() : 0;
          final fareBreakdown = rideProvider.calculateFareBreakdown(
            promoCode: rideProvider.appliedPromoCode,
          );
          final paidKm = fareBreakdown.paidKm;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildRouteInfo(pickup, drop, distance, timeMin),
                const SizedBox(height: 24),
                _buildRideTypes(rideProvider),
                const SizedBox(height: 24),
                _buildFareBreakdown(
                    fareBreakdown, distance, pickupDist, waitingMins, paidKm),
                const SizedBox(height: 24),
                _buildPromoBox(rideProvider),
                const SizedBox(height: 24),
                _buildParcelDeclaration(rideProvider),
                const SizedBox(height: 24),
                _buildPaymentMethods(),
                const SizedBox(height: 24),
                _buildConfirmButton(rideProvider, fareBreakdown),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRouteInfo(Map<String, dynamic>? pickup,
      Map<String, dynamic>? drop, double distance, int timeMin) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                // Pickup
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.location_on,
                                color: Colors.white, size: 16),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Pickup',
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        pickup?['address'] ?? 'Set pickup location',
                        style:
                            AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                // Arrow
                Column(
                  children: [
                    Icon(Icons.arrow_downward,
                        color: AppTheme.primaryGreen, size: 24),
                    Container(
                      width: 2,
                      height: 40,
                      color: Colors.grey.shade300,
                    ),
                    Icon(Icons.arrow_downward, color: Colors.red, size: 24),
                  ],
                ),
                // Drop
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.flag,
                                color: Colors.white, size: 16),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Drop',
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        drop?['address'] ?? 'Set drop location',
                        style:
                            AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (distance > 0) ...[
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildInfoItem(
                      icon: Icons.straighten,
                      value: '${distance.toStringAsFixed(1)} KM',
                      label: 'Distance',
                    ),
                  ),
                  Expanded(
                    child: _buildInfoItem(
                      icon: Icons.timer,
                      value: '$timeMin min',
                      label: 'Time',
                    ),
                  ),
                ],
              ),
            ],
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
    return Row(
      children: [
        Icon(icon, color: AppTheme.primaryGreen, size: 20),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
        ),
      ],
    );
  }

  Widget _buildRideTypes(RideProvider rideProvider) {
    final rideTypes = [
      RideTypeInfo('Bike', Icons.two_wheeler, 50, 15, 220, '2-4 min', 1,
          AppTheme.primaryGreen),
      RideTypeInfo('Mini', Icons.directions_car, 100, 30, 390, '3-5 min', 4,
          Colors.blue),
      RideTypeInfo('Economy', Icons.directions_car, 120, 35, 490, '3-5 min', 4,
          Colors.indigo),
      RideTypeInfo('Comfort', Icons.directions_car, 150, 45, 650, '4-6 min', 4,
          Colors.purple),
      RideTypeInfo(
          'Auto', Icons.local_taxi, 70, 20, 280, '3-5 min', 3, Colors.orange),
      RideTypeInfo(
          'XL', Icons.directions_bus, 200, 55, 790, '5-8 min', 6, Colors.teal),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose Your Ride',
          style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 160,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: rideTypes.length,
            itemBuilder: (context, index) {
              final type = rideTypes[index];
              final isSelected = rideProvider.selectedVehicleType == type.type;
              final fare = rideProvider.distanceKm > 0
                  ? rideProvider.calculateFare(
                      promoCode: rideProvider.appliedPromoCode)
                  : type.minimum.toDouble();

              return _buildRideTypeCard(type, isSelected, fare, () {
                rideProvider.selectVehicleType(type.type);
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRideTypeCard(
      RideTypeInfo type, bool isSelected, double fare, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 150,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? type.color : Colors.grey.shade200,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: type.color.withValues(alpha: 0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: type.color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(type.icon, color: type.color, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              type.type,
              style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? type.color : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Rs. ${fare.toStringAsFixed(0)}',
              style: AppTheme.lightTheme.textTheme.displaySmall?.copyWith(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Icon(Icons.timer, size: 14, color: AppTheme.textSecondary),
                const SizedBox(width: 4),
                Text(
                  type.time,
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(Icons.people, size: 14, color: AppTheme.textSecondary),
                const SizedBox(width: 4),
                Text(
                  '${type.seats} seats',
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Base: Rs. ${type.baseFare} | Per KM: Rs. ${type.perKm}',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFareBreakdown(FareBreakdown fare, double tripDist,
      double pickupDist, int waitingMins, double paidKm) {
    final isNight = DateTime.now().hour >= 23 || DateTime.now().hour < 6;
    final hasPickupCharge = pickupDist > 1.0 && pickupDist <= 2.0;
    final hasWaitingCharge = waitingMins > 3;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long,
                    color: AppTheme.primaryGreen, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Fare Breakdown',
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (paidKm > 0 && pickupDist > 1.0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Paid: ${paidKm.toStringAsFixed(1)} KM',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _buildFareRow(
                'Base Fare',
                'Rs. ${fare.baseFare.toStringAsFixed(0)}',
                AppTheme.textPrimary),
            if (hasPickupCharge)
              _buildFareRow('Pickup Charge (1-2 KM)',
                  'Rs. ${fare.pickupCharge.toStringAsFixed(0)}', Colors.orange),
            if (hasWaitingCharge)
              _buildFareRow(
                  'Waiting Charge ($waitingMins min)',
                  'Rs. ${fare.waitingCharge.toStringAsFixed(0)}',
                  Colors.orange),
            if (isNight)
              _buildFareRow(
                  'Night Surcharge (23:00-06:00)',
                  '+20% = Rs. ${fare.nightSurcharge.toStringAsFixed(0)}',
                  AppTheme.errorRed),
            if (fare.promoDiscount > 0)
              _buildFareRow(
                  'Promo Discount',
                  '- Rs. ${fare.promoDiscount.toStringAsFixed(0)}',
                  AppTheme.successGreen),
            const Divider(height: 16),
            _buildFareRow(
                'Subtotal (Before Discount)',
                'Rs. ${(fare.baseFare + fare.pickupCharge + fare.waitingCharge + fare.nightSurcharge - fare.promoDiscount).toStringAsFixed(0)}',
                AppTheme.textPrimary),
            _buildFareRow(
                'Passenger Discount (-10%)',
                '- Rs. ${fare.passengerDiscount.toStringAsFixed(0)}',
                AppTheme.successGreen),
            const Divider(height: 16),
            _buildFareRow(
              'Passenger Pays',
              'Rs. ${fare.passengerPay.toStringAsFixed(0)}',
              AppTheme.primaryGreen,
              isTotal: true,
              fontSize: 24,
            ),
            const SizedBox(height: 12),
            _buildFareRow(
              'Driver Earns (+6%)',
              'Rs. ${fare.driverEarning.toStringAsFixed(0)}',
              AppTheme.primaryGreen,
              isTotal: false,
              fontSize: 14,
            ),
            _buildFareRow(
              'Company Takes',
              'Rs. ${fare.companyEarning.toStringAsFixed(0)} (0%)',
              AppTheme.textSecondary,
              isTotal: false,
              fontSize: 14,
            ),
            if (pickupDist > 1.0 && tripDist > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryGreen.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: AppTheme.primaryGreen.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: AppTheme.primaryGreen, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Trip: ${tripDist.toStringAsFixed(1)} KM + Pickup: ${(pickupDist - 1.0).toStringAsFixed(1)} KM = Paid: ${paidKm.toStringAsFixed(1)} KM',
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFareRow(String label, String value, Color valueColor,
      {bool isTotal = false, double fontSize = 16}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
              color: isTotal ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontSize: fontSize,
            ),
          ),
          Text(
            value,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
              color: valueColor,
              fontSize: fontSize,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromoBox(RideProvider rideProvider) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_offer, color: AppTheme.primaryGreen, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Promo Code',
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (rideProvider.appliedPromoCode != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Applied: ${rideProvider.appliedPromoCode}',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    decoration: InputDecoration(
                      labelText: 'Enter Promo Code',
                      hintText: 'SAFAR50, FIRST100...',
                      prefixIcon:
                          Icon(Icons.discount, color: AppTheme.primaryGreen),
                    ),
                    onFieldSubmitted: (value) {
                      if (value.trim().isNotEmpty) {
                        rideProvider.applyPromoCode(value.trim().toUpperCase());
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Available: SAFAR50, FIRST100, KARACHI20, WELCOME30',
                          style: AppTheme.lightTheme.textTheme.bodyMedium,
                        ),
                        backgroundColor: AppTheme.primaryGreen,
                        duration: const Duration(seconds: 3),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Apply',
                    style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (rideProvider.error != null) ...[
              const SizedBox(height: 8),
              Text(
                rideProvider.error!,
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.errorRed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentMethods() {
    return StatefulBuilder(
      builder: (context, setState) {
        return Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.payment, color: AppTheme.primaryGreen, size: 24),
                    const SizedBox(width: 8),
                    Text(
                      'Payment Method',
                      style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _paymentMethods.map((method) {
                    final isSelected = _selectedPayment == method;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedPayment = method),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppTheme.primaryGreen.withValues(alpha: 0.1)
                              : Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppTheme.primaryGreen
                                : Colors.grey.shade300,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildPaymentIcon(method, isSelected),
                            const SizedBox(width: 8),
                            Text(
                              method,
                              style: AppTheme.lightTheme.textTheme.titleMedium
                                  ?.copyWith(
                                color: isSelected
                                    ? AppTheme.primaryGreen
                                    : AppTheme.textPrimary,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              isSelected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: isSelected
                                  ? AppTheme.primaryGreen
                                  : Colors.grey.shade400,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentIcon(String method, bool isSelected) {
    switch (method) {
      case 'Cash':
        return Icon(Icons.money,
            color: isSelected ? AppTheme.primaryGreen : Colors.grey, size: 22);
      case 'JazzCash':
        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryGreen : const Color(0xFF0066CC),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Center(
              child: Text('JC',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold))),
        );
      case 'EasyPaisa':
        return Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryGreen : const Color(0xFF00A651),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Center(
              child: Text('EP',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold))),
        );
      case 'Card':
        return Icon(Icons.credit_card,
            color: isSelected ? AppTheme.primaryGreen : Colors.grey, size: 22);
      default:
        return Icon(Icons.payment,
            color: isSelected ? AppTheme.primaryGreen : Colors.grey, size: 22);
    }
  }

  Widget _buildConfirmButton(RideProvider rideProvider, FareBreakdown fare) {
    final canRequest = rideProvider.pickupLocation != null &&
        rideProvider.dropLocation != null &&
        rideProvider.distanceKm > 0 &&
        _parcelValid(rideProvider);

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: canRequest && !rideProvider.isLoading
            ? () {
                Navigator.pushNamed(context, AppRoutes.rideTracking,
                    arguments: {
                      'vehicleType': rideProvider.selectedVehicleType,
                      'paymentMethod': _selectedPayment,
                      'fare': fare.passengerPay,
                    });
              }
            : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
        ),
        child: rideProvider.isLoading
            ? const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 3,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    canRequest ? 'Confirm Ride' : 'Set Pickup & Drop Location',
                    style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (canRequest) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Passenger Pays: Rs. ${fare.passengerPay.toStringAsFixed(0)} | Pay via $_selectedPayment',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildParcelDeclaration(RideProvider rideProvider) {
    final tierOptions = RideProvider.parcelTierRules.entries.toList();
    final selectedTier = rideProvider.parcelTier ?? tierOptions.first.key;
    final rule = RideProvider.parcelTierRules[selectedTier];
    final weight = rideProvider.parcelWeightKg;
    final length = rideProvider.parcelLengthCm;
    final width = rideProvider.parcelWidthCm;
    final height = rideProvider.parcelHeightCm;
    final weightValid = weight != null &&
        weight > 0 &&
        weight <= _parcelWeightKgMax &&
        weight <= (rule?.maxWeightKg ?? double.infinity);
    final dimsValid = length != null &&
        width != null &&
        height != null &&
        length > 0 &&
        width > 0 &&
        height > 0 &&
        length <= (rule?.maxDimensionCm ?? double.infinity) &&
        width <= (rule?.maxDimensionCm ?? double.infinity) &&
        height <= (rule?.maxDimensionCm ?? double.infinity);
    final vehicleCompatible =
        rideProvider.isVehicleCompatible(rideProvider.selectedVehicleType);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_shipping,
                    color: AppTheme.primaryGreen, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Parcel Details',
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Weight field
            TextFormField(
              controller: _weightController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Weight (kg)',
                hintText: 'e.g. 5.0',
                prefixIcon:
                    Icon(Icons.fitness_center, color: AppTheme.primaryGreen),
                errorText: weight != null && !weightValid
                    ? 'Weight must be 0.1-${rule?.maxWeightKg ?? _parcelWeightKgMax} kg'
                    : null,
              ),
              onChanged: (val) {
                final parsed = double.tryParse(val);
                if (parsed != null) {
                  rideProvider.setParcelDetails(
                    weightKg: parsed,
                    lengthCm: rideProvider.parcelLengthCm ?? 0,
                    widthCm: rideProvider.parcelWidthCm ?? 0,
                    heightCm: rideProvider.parcelHeightCm ?? 0,
                    tier: rideProvider.parcelTier ?? tierOptions.first.key,
                  );
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _lengthController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Length (cm)',
                      prefixIcon:
                          Icon(Icons.straighten, color: AppTheme.primaryGreen),
                      errorText: length != null &&
                              (length <= 0 ||
                                  length >
                                      (rule?.maxDimensionCm ??
                                          _parcelMaxDimensionCm))
                          ? 'Length must be 0.1-${rule?.maxDimensionCm ?? _parcelMaxDimensionCm} cm'
                          : null,
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val);
                      if (parsed != null) {
                        rideProvider.setParcelDetails(
                          weightKg: rideProvider.parcelWeightKg ?? 0,
                          lengthCm: parsed,
                          widthCm: rideProvider.parcelWidthCm ?? 0,
                          heightCm: rideProvider.parcelHeightCm ?? 0,
                          tier:
                              rideProvider.parcelTier ?? tierOptions.first.key,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _widthController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Width (cm)',
                      prefixIcon:
                          Icon(Icons.straighten, color: AppTheme.primaryGreen),
                      errorText: width != null &&
                              (width <= 0 ||
                                  width >
                                      (rule?.maxDimensionCm ??
                                          _parcelMaxDimensionCm))
                          ? 'Width must be 0.1-${rule?.maxDimensionCm ?? _parcelMaxDimensionCm} cm'
                          : null,
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val);
                      if (parsed != null) {
                        rideProvider.setParcelDetails(
                          weightKg: rideProvider.parcelWeightKg ?? 0,
                          lengthCm: rideProvider.parcelLengthCm ?? 0,
                          widthCm: parsed,
                          heightCm: rideProvider.parcelHeightCm ?? 0,
                          tier:
                              rideProvider.parcelTier ?? tierOptions.first.key,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _heightController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Height (cm)',
                      prefixIcon:
                          Icon(Icons.straighten, color: AppTheme.primaryGreen),
                      errorText: height != null &&
                              (height <= 0 ||
                                  height >
                                      (rule?.maxDimensionCm ??
                                          _parcelMaxDimensionCm))
                          ? 'Height must be 0.1-${rule?.maxDimensionCm ?? _parcelMaxDimensionCm} cm'
                          : null,
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val);
                      if (parsed != null) {
                        rideProvider.setParcelDetails(
                          weightKg: rideProvider.parcelWeightKg ?? 0,
                          lengthCm: rideProvider.parcelLengthCm ?? 0,
                          widthCm: rideProvider.parcelWidthCm ?? 0,
                          heightCm: parsed,
                          tier:
                              rideProvider.parcelTier ?? tierOptions.first.key,
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Parcel tier dropdown
            DropdownButtonFormField<String>(
              value: selectedTier,
              decoration: InputDecoration(
                labelText: 'Parcel Tier',
                prefixIcon: Icon(Icons.category, color: AppTheme.primaryGreen),
              ),
              items: tierOptions.map((entry) {
                return DropdownMenuItem<String>(
                  value: entry.key,
                  child: Text(
                    '${entry.key[0].toUpperCase()}${entry.key.substring(1)} (max ${entry.value.maxWeightKg} kg, ${entry.value.maxDimensionCm} cm)',
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  rideProvider.setParcelDetails(
                    weightKg: rideProvider.parcelWeightKg ?? 0,
                    lengthCm: rideProvider.parcelLengthCm ?? 0,
                    widthCm: rideProvider.parcelWidthCm ?? 0,
                    heightCm: rideProvider.parcelHeightCm ?? 0,
                    tier: val,
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            // Vehicle eligibility feedback
            Row(
              children: [
                Icon(
                  vehicleCompatible ? Icons.check_circle : Icons.error,
                  color: vehicleCompatible
                      ? AppTheme.successGreen
                      : AppTheme.errorRed,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    vehicleCompatible
                        ? '${rideProvider.selectedVehicleType} can carry this parcel'
                        : '${rideProvider.selectedVehicleType} cannot carry this parcel (max weight: ${(rule?.maxWeightKg ?? _parcelWeightKgMax).toStringAsFixed(0)} kg)',
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: vehicleCompatible
                          ? AppTheme.successGreen
                          : AppTheme.errorRed,
                    ),
                  ),
                ),
              ],
            ),
            if (!vehicleCompatible || !weightValid || !dimsValid) ...[
              const SizedBox(height: 8),
              Text(
                'Please fix parcel details to confirm ride.',
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.errorRed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _parcelValid(RideProvider rideProvider) =>
      rideProvider.parcelWeightKg != null &&
      rideProvider.parcelLengthCm != null &&
      rideProvider.parcelWidthCm != null &&
      rideProvider.parcelHeightCm != null &&
      rideProvider.parcelTier != null &&
      rideProvider.isVehicleCompatible(rideProvider.selectedVehicleType);

  static const double _parcelWeightKgMax = 50.0;
  static const double _parcelMaxDimensionCm = 100.0;
}

class RideTypeInfo {
  final String type;
  final IconData icon;
  final int baseFare;
  final int perKm;
  final int minimum;
  final String time;
  final int seats;
  final Color color;

  RideTypeInfo(
    this.type,
    this.icon,
    this.baseFare,
    this.perKm,
    this.minimum,
    this.time,
    this.seats,
    this.color,
  );
}
