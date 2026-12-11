import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/ride_model.dart';
import '../providers/ride_provider.dart';
import '../routes.dart';

class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({super.key});

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen> {
  RideHistoryFilter _selectedFilter = RideHistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Ride History'),
        centerTitle: true,
        elevation: 0,
      ),
      body: Consumer<RideProvider>(
        builder: (context, rideProvider, _) {
          final filteredRides = _getFilteredRides(rideProvider.rideHistory);

          return Column(
            children: [
              _buildFilterChips(),
              Expanded(
                child: filteredRides.isEmpty
                    ? _buildEmptyState()
                    : _buildRideList(filteredRides),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Ride> _getFilteredRides(List<Ride> rides) {
    switch (_selectedFilter) {
      case RideHistoryFilter.completed:
        return rides.where((r) => r.isCompleted).toList();
      case RideHistoryFilter.cancelled:
        return rides.where((r) => r.isCancelled).toList();
      case RideHistoryFilter.all:
        return rides;
    }
  }

  Widget _buildFilterChips() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Row(
        children: [
          _buildFilterChip(
            label: 'All',
            filter: RideHistoryFilter.all,
            icon: Icons.list_alt,
          ),
          const SizedBox(width: 12),
          _buildFilterChip(
            label: 'Completed',
            filter: RideHistoryFilter.completed,
            icon: Icons.check_circle,
            color: AppTheme.successGreen,
          ),
          const SizedBox(width: 12),
          _buildFilterChip(
            label: 'Cancelled',
            filter: RideHistoryFilter.cancelled,
            icon: Icons.cancel,
            color: AppTheme.errorRed,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required RideHistoryFilter filter,
    required IconData icon,
    Color? color,
  }) {
    final isSelected = _selectedFilter == filter;
    final chipColor = color ?? AppTheme.primaryGreen;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedFilter = filter),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          decoration: BoxDecoration(
            color: isSelected ? chipColor : chipColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? chipColor : chipColor.withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : chipColor,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTheme.lightTheme.textTheme.labelMedium?.copyWith(
                  color: isSelected ? Colors.white : chipColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.history,
                size: 50,
                color: AppTheme.primaryGreen,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Koi ride nahi hai',
              style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Pehli ride book karo',
              style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.rideRequest),
              icon: const Icon(Icons.add),
              label: const Text('Ride Book Karo'),
              style: ElevatedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRideList(List<Ride> rides) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: rides.length,
      itemBuilder: (context, index) {
        final ride = rides[index];
        return _buildRideCard(ride);
      },
    );
  }

  Widget _buildRideCard(Ride ride) {
    final isCompleted = ride.isCompleted;
    final statusColor = isCompleted ? AppTheme.successGreen : AppTheme.errorRed;
    final statusText = isCompleted ? 'Completed' : 'Cancelled';
    final statusIcon = isCompleted ? Icons.check_circle : Icons.cancel;
    final showRatingSection = _showRatingSection(ride);
    final isRushHour = _isRushHourRide(ride);

    return GestureDetector(
      onTap: () => _showRideDetail(ride),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Column(
          children: [
            _buildCardHeader(ride, statusColor, statusText, statusIcon),
            _buildCardRoute(ride),
            _buildCardFooter(ride, statusColor),
            if (isRushHour) _buildRushHourBadge(),
            if (showRatingSection) _buildRatingSection(ride),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingSection(Ride ride) {
    final driverName = ride.metadata?['driverName'] ?? 'Driver';
    final driverRating = ride.metadata?['driverRating']?.toDouble() ?? 0.0;
    final hasUserRated = ride.rating != null;
    final userRating = ride.rating?.driverRating ?? 0.0;

    // Find driver info for status badge and average rating
    final provider = context.read<RideProvider>();
    final driverInfo = provider.drivers.firstWhere(
      (d) => d.name == driverName,
      orElse: () => DriverInfo(
          name: driverName,
          vehicle: '',
          plate: '',
          rating: driverRating,
          totalRides: 0,
          type: ''),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.05),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
        border: Border(
          top: BorderSide(color: Colors.amber.withValues(alpha: 0.2)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star, color: Colors.amber.shade700, size: 20),
              const SizedBox(width: 8),
              Text(
                'Rate Your Driver',
                style: AppTheme.lightTheme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.amber.shade800,
                ),
              ),
              const Spacer(),
              _buildDriverStatusBadge(driverInfo),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            driverName,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          if (driverInfo.averageRating > 0) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                _buildRatingStars(driverInfo.averageRating, size: 14),
                const SizedBox(width: 4),
                Text(
                  driverInfo.averageRating.toStringAsFixed(1),
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${driverInfo.ratings.length} ratings',
                    style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (hasUserRated) ...[
            Row(
              children: [
                Text(
                  'Your Rating: ',
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                _buildRatingStars(userRating, size: 20),
                const SizedBox(width: 8),
                Text(
                  userRating.toStringAsFixed(1),
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              'Tap a star to rate:',
              style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: List.generate(5, (index) {
                final starValue = index + 1.0;
                final isFilled = starValue <= userRating;
                return GestureDetector(
                  onTap: () => _submitRating(ride, driverName, starValue),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      isFilled ? Icons.star : Icons.star_border,
                      color: isFilled ? Colors.amber : Colors.grey.shade400,
                      size: 32,
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  void _submitRating(Ride ride, String driverName, double rating) {
    final provider = context.read<RideProvider>();
    provider.submitDriverRating(driverName, rating);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Rating submitted: ${rating.toStringAsFixed(0)} stars'),
        backgroundColor: AppTheme.successGreen,
      ),
    );

    setState(() {});
  }

  Widget _buildCardHeader(
      Ride ride, Color statusColor, String statusText, IconData statusIcon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.05),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _getVehicleIcon(ride.type),
              color: statusColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _getVehicleTypeLabel(ride.type),
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            statusText,
                            style: AppTheme.lightTheme.textTheme.labelSmall
                                ?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _formatDate(ride.timestamps.requestedAt),
                  style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Rs. ${ride.fare.total.toStringAsFixed(0)}',
                style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryGreen,
                ),
              ),
              if (ride.rating != null)
                _buildRatingStars(ride.rating!.driverRating),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardRoute(Ride ride) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen,
                  shape: BoxShape.circle,
                ),
              ),
              Container(
                width: 2,
                height: 30,
                color: Colors.grey.shade300,
              ),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (ride.pickupLocation.address ?? ''),
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                Text(
                  (ride.dropLocation.address ?? ''),
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardFooter(Ride ride, Color statusColor) {
    final driverName = ride.metadata?['driverName'] ?? 'Driver';
    final driverRating = ride.metadata?['driverRating']?.toDouble() ?? 0.0;

    // Find driver info for status badge
    final provider = context.read<RideProvider>();
    final driverInfo = provider.drivers.firstWhere(
      (d) => d.name == driverName,
      orElse: () => DriverInfo(
          name: driverName,
          vehicle: '',
          plate: '',
          rating: driverRating,
          totalRides: 0,
          type: ''),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Row(
        children: [
          if (ride.driverId != null) ...[
            CircleAvatar(
              radius: 18,
              backgroundColor: AppTheme.primaryGreen.withValues(alpha: 0.1),
              child: Text(
                _getDriverInitials(driverName),
                style: AppTheme.lightTheme.textTheme.labelMedium?.copyWith(
                  color: AppTheme.primaryGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          driverName,
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      _buildDriverStatusBadge(driverInfo),
                    ],
                  ),
                  Text(
                    '${ride.metadata?['driverVehicle'] ?? ''} • ${ride.metadata?['driverPlate'] ?? ''}',
                    style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (ride.rating != null) ...[
              _buildRatingStars(ride.rating!.driverRating, size: 14),
              const SizedBox(width: 4),
              Text(
                ride.rating!.driverRating.toStringAsFixed(1),
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ] else ...[
            Expanded(
              child: Text(
                'Driver assigned after acceptance',
                style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRatingStars(double rating, {double size = 16}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        return Icon(
          index < rating.floor()
              ? Icons.star
              : (index < rating ? Icons.star_half : Icons.star_border),
          color: Colors.amber,
          size: size,
        );
      }),
    );
  }

  void _showRideDetail(Ride ride) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _RideDetailSheet(ride: ride),
    );
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}, ${_formatTime(date)}';
  }

  String _formatTime(DateTime date) {
    final hour =
        date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  String _getVehicleTypeLabel(RideType type) {
    switch (type) {
      case RideType.bike:
        return 'Bike';
      case RideType.car:
        return 'Car';
      case RideType.rickshaw:
        return 'Auto';
      case RideType.carpool:
        return 'XL';
      case RideType.premium:
        return 'Comfort';
    }
  }

  IconData _getVehicleIcon(RideType type) {
    switch (type) {
      case RideType.bike:
        return Icons.two_wheeler;
      case RideType.car:
        return Icons.directions_car;
      case RideType.rickshaw:
        return Icons.local_taxi;
      case RideType.carpool:
        return Icons.directions_bus;
      case RideType.premium:
        return Icons.directions_car_filled;
    }
  }

  String _getDriverInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, 1).toUpperCase();
  }

  bool _isRushHourRide(Ride ride) {
    final hour = ride.timestamps.requestedAt.hour;
    return (hour >= 8 && hour < 10) || (hour >= 17 && hour < 19);
  }

  bool _showRatingSection(Ride ride) {
    return ride.isCompleted;
  }

  Widget _buildDriverStatusBadge(DriverInfo? driver) {
    if (driver == null) return const SizedBox.shrink();

    if (driver.status == 'Suspended' && driver.isSuspended) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.errorRed.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.errorRed.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block, size: 12, color: AppTheme.errorRed),
            const SizedBox(width: 4),
            Text(
              'Suspended 1 Day',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: AppTheme.errorRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    } else if (driver.status == 'Warning') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded,
                size: 12, color: Colors.amber.shade800),
            const SizedBox(width: 4),
            Text(
              'Warning',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: Colors.amber.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildRushHourBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flash_on, size: 12, color: AppTheme.primaryGreen),
          const SizedBox(width: 4),
          Text(
            'Rush Hour Bonus +Rs. 50 Driver ko mila',
            style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
              color: AppTheme.primaryGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RideDetailSheet extends StatelessWidget {
  Widget _buildRushHourBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flash_on, size: 12, color: AppTheme.primaryGreen),
          const SizedBox(width: 4),
          Text(
            'Rush Hour Bonus +Rs. 50 Driver ko mila',
            style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
              color: AppTheme.primaryGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDriverStatusBadge(DriverInfo? driver) {
    if (driver == null) return const SizedBox.shrink();

    if (driver.status == 'Suspended' && driver.isSuspended) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.errorRed.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.errorRed.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.block, size: 12, color: AppTheme.errorRed),
            const SizedBox(width: 4),
            Text(
              'Suspended 1 Day',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: AppTheme.errorRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    } else if (driver.status == 'Warning') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded,
                size: 12, color: Colors.amber.shade800),
            const SizedBox(width: 4),
            Text(
              'Warning',
              style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                color: Colors.amber.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  bool _isRushHourRide(Ride ride) {
    final hour = ride.timestamps.requestedAt.hour;
    return (hour >= 8 && hour < 10) || (hour >= 17 && hour < 19);
  }

  final Ride ride;

  const _RideDetailSheet({required this.ride});

  @override
  Widget build(BuildContext context) {
    final isCompleted = ride.isCompleted;
    final statusColor = isCompleted ? AppTheme.successGreen : AppTheme.errorRed;
    final statusText = isCompleted ? 'Completed' : 'Cancelled';

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          _buildDragHandle(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDetailHeader(statusColor, statusText),
                  const SizedBox(height: 24),
                  _buildDetailRoute(),
                  const SizedBox(height: 24),
                  _buildFareBreakdown(),
                  const SizedBox(height: 24),
                  if (ride.metadata?['promoCode'] != null) _buildPromoInfo(),
                  const SizedBox(height: 24),
                  _buildPaymentInfo(),
                  const SizedBox(height: 24),
                  if (ride.driverId != null) _buildDriverInfo(context),
                  const SizedBox(height: 24),
                  if (ride.rating != null) _buildRatingInfo(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDragHandle() {
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _buildDetailHeader(Color statusColor, String statusText) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(
            _getVehicleIcon(ride.type),
            color: statusColor,
            size: 28,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _getVehicleTypeLabel(ride.type),
                style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      statusText,
                      style:
                          AppTheme.lightTheme.textTheme.labelMedium?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatDateTime(ride.timestamps.requestedAt),
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Rs. ${ride.fare.total.toStringAsFixed(0)}',
              style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.primaryGreen,
              ),
            ),
            if (ride.rating != null)
              _buildRatingStars(ride.rating!.driverRating),
          ],
        ),
      ],
    );
  }

  Widget _buildDetailRoute() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trip Route',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Column(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 40,
                    color: Colors.grey.shade300,
                  ),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildRoutePoint(
                        'Pickup',
                        (ride.pickupLocation.address ?? ''),
                        AppTheme.primaryGreen),
                    const SizedBox(height: 24),
                    _buildRoutePoint(
                        'Drop', (ride.dropLocation.address ?? ''), Colors.red),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoutePoint(String label, String address, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            label == 'Pickup' ? Icons.location_on : Icons.flag,
            color: color,
            size: 16,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                address,
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  fontWeight:
                      label == 'Pickup' ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFareBreakdown() {
    final fare = ride.fare;
    final isRushHour = _isRushHourRide(ride);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Fare Breakdown',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isRushHour) ...[
                const SizedBox(width: 8),
                _buildRushHourBadge(),
              ],
            ],
          ),
          const SizedBox(height: 16),
          _buildFareRow('Base Fare', 'Rs. ${fare.baseFare.toStringAsFixed(0)}'),
          _buildFareRow(
              'Distance Fare', 'Rs. ${fare.distanceFare.toStringAsFixed(0)}'),
          if (fare.surgeAmount > 0)
            _buildFareRow(
                'Surge Charge', 'Rs. ${fare.surgeAmount.toStringAsFixed(0)}',
                color: Colors.orange),
          if (fare.tollCharge > 0)
            _buildFareRow(
                'Toll Charges', 'Rs. ${fare.tollCharge.toStringAsFixed(0)}'),
          if (fare.waitingCharge > 0)
            _buildFareRow('Waiting Charges',
                'Rs. ${fare.waitingCharge.toStringAsFixed(0)}'),
          if (fare.promoDiscount > 0)
            _buildFareRow('Promo Discount',
                '-Rs. ${fare.promoDiscount.toStringAsFixed(0)}',
                color: AppTheme.successGreen),
          if (isRushHour)
            _buildFareRow('Rush Hour Bonus (Driver)', '+Rs. 50',
                color: AppTheme.primaryGreen),
          const Divider(height: 20),
          _buildFareRow('Total Paid', 'Rs. ${fare.total.toStringAsFixed(0)}',
              isTotal: true),
        ],
      ),
    );
  }

  Widget _buildPromoInfo() {
    final promoCode = ride.metadata?['promoCode'] ?? '';
    final promoDiscount = ride.fare.promoDiscount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.local_offer,
                color: AppTheme.primaryGreen, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Promo Applied',
                  style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  promoCode,
                  style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '-Rs. ${promoDiscount.toStringAsFixed(0)}',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.successGreen,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Payment',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _getPaymentColor(ride.payment.method)
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _getPaymentIcon(ride.payment.method),
                  color: _getPaymentColor(ride.payment.method),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getPaymentLabel(ride.payment.method),
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _getPaymentStatusText(ride.payment.status),
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: _getPaymentStatusColor(ride.payment.status),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (ride.payment.transactionId != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Txn ID',
                      style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ride.payment.transactionId!,
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDriverInfo(BuildContext context) {
    final driverName = ride.metadata?['driverName'] ?? 'Driver';
    final driverVehicle = ride.metadata?['driverVehicle'] ?? '';
    final driverPlate = ride.metadata?['driverPlate'] ?? '';
    final driverRating = ride.metadata?['driverRating']?.toDouble() ?? 0.0;
    final isRushHour = _isRushHourRide(ride);

    // Find driver info for status badge
    final provider = context.read<RideProvider>();
    final driverInfo = provider.drivers.firstWhere(
      (d) => d.name == driverName,
      orElse: () => DriverInfo(
          name: driverName,
          vehicle: '',
          plate: '',
          rating: driverRating,
          totalRides: 0,
          type: ''),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Driver Details',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              _buildDriverStatusBadge(driverInfo),
            ],
          ),
          if (isRushHour) ...[
            const SizedBox(height: 8),
            _buildRushHourBadge(),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppTheme.primaryGreen.withValues(alpha: 0.15),
                child: Text(
                  _getDriverInitials(driverName),
                  style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                    color: AppTheme.primaryGreen,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driverName,
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '$driverVehicle • $driverPlate',
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (driverRating > 0) ...[
                          _buildRatingStars(driverRating, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            driverRating.toStringAsFixed(1),
                            style: AppTheme.lightTheme.textTheme.bodySmall
                                ?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRatingInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your Rating',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildRatingStars(ride.rating!.passengerRating, size: 24),
              const SizedBox(width: 12),
              Text(
                '${ride.rating!.passengerRating.toStringAsFixed(1)} / 5.0',
                style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          if (ride.rating!.passengerFeedback != null &&
              ride.rating!.passengerFeedback!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Feedback: ${ride.rating!.passengerFeedback}',
              style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          if (ride.rating!.passengerTags != null &&
              ride.rating!.passengerTags!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ride.rating!.passengerTags!.map((tag) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    tag,
                    style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                      color: Colors.amber.shade800,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFareRow(String label, String value,
      {Color? color, bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: isTotal ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: color ??
                  (isTotal ? AppTheme.primaryGreen : AppTheme.textPrimary),
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
              fontSize: isTotal ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingStars(double rating, {double size = 16}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        return Icon(
          index < rating.floor()
              ? Icons.star
              : (index < rating ? Icons.star_half : Icons.star_border),
          color: Colors.amber,
          size: size,
        );
      }),
    );
  }

  String _formatDateTime(DateTime date) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final hour =
        date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${date.day} ${months[date.month - 1]} ${date.year} at $hour:$minute $period';
  }

  String _getVehicleTypeLabel(RideType type) {
    switch (type) {
      case RideType.bike:
        return 'Bike';
      case RideType.car:
        return 'Car';
      case RideType.rickshaw:
        return 'Auto';
      case RideType.carpool:
        return 'XL';
      case RideType.premium:
        return 'Comfort';
    }
  }

  IconData _getVehicleIcon(RideType type) {
    switch (type) {
      case RideType.bike:
        return Icons.two_wheeler;
      case RideType.car:
        return Icons.directions_car;
      case RideType.rickshaw:
        return Icons.local_taxi;
      case RideType.carpool:
        return Icons.directions_bus;
      case RideType.premium:
        return Icons.directions_car_filled;
    }
  }

  String _getDriverInitials(String name) {
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, 1).toUpperCase();
  }

  Color _getPaymentColor(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return Colors.green;
      case PaymentMethod.jazzcash:
        return const Color(0xFF0066CC);
      case PaymentMethod.easypaisa:
        return const Color(0xFF00A651);
      case PaymentMethod.card:
        return Colors.blue;
      case PaymentMethod.wallet:
        return Colors.purple;
      default:
        return AppTheme.primaryGreen;
    }
  }

  IconData _getPaymentIcon(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return Icons.money;
      case PaymentMethod.jazzcash:
        return Icons.account_balance;
      case PaymentMethod.easypaisa:
        return Icons.payment;
      case PaymentMethod.card:
        return Icons.credit_card;
      case PaymentMethod.wallet:
        return Icons.account_balance_wallet;
      default:
        return Icons.payment;
    }
  }

  String _getPaymentLabel(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.cash:
        return 'Cash';
      case PaymentMethod.jazzcash:
        return 'JazzCash';
      case PaymentMethod.easypaisa:
        return 'EasyPaisa';
      case PaymentMethod.card:
        return 'Card';
      case PaymentMethod.wallet:
        return 'Wallet';
      default:
        return 'Cash';
    }
  }

  String _getPaymentStatusText(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.pending:
        return 'Pending';
      case PaymentStatus.processing:
        return 'Processing';
      case PaymentStatus.completed:
        return 'Completed';
      case PaymentStatus.failed:
        return 'Failed';
      case PaymentStatus.refunded:
        return 'Refunded';
      case PaymentStatus.partiallyRefunded:
        return 'Partially Refunded';
    }
  }

  Color _getPaymentStatusColor(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.completed:
        return AppTheme.successGreen;
      case PaymentStatus.pending:
      case PaymentStatus.processing:
        return Colors.orange;
      case PaymentStatus.failed:
        return AppTheme.errorRed;
      case PaymentStatus.refunded:
      case PaymentStatus.partiallyRefunded:
        return Colors.blue;
    }
  }
}

enum RideHistoryFilter {
  all,
  completed,
  cancelled,
}
