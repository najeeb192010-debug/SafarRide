import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../models/ride_model.dart';
import '../providers/ride_provider.dart';
import '../routes.dart';

class RideTrackingScreen extends StatefulWidget {
  final String? rideId;
  final Map<String, dynamic>? initialArgs;

  const RideTrackingScreen({
    super.key,
    this.rideId,
    this.initialArgs,
  });

  @override
  State<RideTrackingScreen> createState() => _RideTrackingScreenState();
}

class _RideTrackingScreenState extends State<RideTrackingScreen>
    with TickerProviderStateMixin {
  ({IconData icon, String title, String subtitle}) _getStatusInfo(
      RideStatus status) {
    switch (status) {
      case RideStatus.searching:
        return (
          icon: Icons.search,
          title: 'Driver dhoond rahe hain...',
          subtitle: 'Aas paas ke driver ko request bhej rahe hain'
        );
      case RideStatus.driverArriving:
        return (
          icon: Icons.directions_car,
          title: 'Driver aa raha hai',
          subtitle: 'Aapka driver aapki taraf aa raha hai'
        );
      case RideStatus.driverArrived:
        return (
          icon: Icons.location_on,
          title: 'Driver pahunch gaya',
          subtitle: 'Aapka driver pickup par pahunch gaya hai'
        );
      case RideStatus.inProgress:
        return (
          icon: Icons.navigation,
          title: 'Ride chal rahi hai',
          subtitle: 'Aap apni manzil ki taraf ja rahe hain'
        );
      case RideStatus.completed:
        return (
          icon: Icons.check_circle,
          title: 'Ride khatam',
          subtitle: 'Shukriya, SafarRide istemal karne ke liye'
        );
      case RideStatus.cancelled:
        return (
          icon: Icons.cancel,
          title: 'Ride cancel ho gayi',
          subtitle: 'Ride cancel kar di gayi hai'
        );
      default:
        return (icon: Icons.info, title: 'Ride', subtitle: 'Ride ki maloomat');
    }
  }

  late AnimationController _pulseController;
  late AnimationController _progressController;
  late Animation<double> _pulseAnimation;
  bool _liveLocationEnabled = true; // Safety: Live location share switch
  bool _isVerifyingOtp = false; // OTP verification loading guard

  // Live tracking & dispatch polling state
  Timer? _etaCountdownTimer;
  Timer? _dispatchPollTimer;
  DateTime? _lastLocationUpdate; // Duplicate-event deduplication
  bool _isReconnecting = false;
  int _retryCount = 0;
  static const int _maxRetries = 3;
  static const Duration _retryDelay = Duration(seconds: 2);
  static const Duration _etaTickInterval = Duration(seconds: 1);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);

    _progressController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rideProvider = context.read<RideProvider>();
      if (widget.initialArgs != null && rideProvider.currentRide == null) {
        _initializeFromArgs(rideProvider);
      }
      _startDispatchPoll(rideProvider);
      _startEtaCountdown(rideProvider);
      _progressController.forward();
    });
  }

  @override
  void dispose() {
    _etaCountdownTimer?.cancel();
    _dispatchPollTimer?.cancel();
    _pulseController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  // ---- Location & ETA Guards ----

  /// Duplicate-event deduplication: ignores updates older than the last seen.
  bool _isStaleOrDuplicate(DateTime timestamp) {
    if (_lastLocationUpdate == null) return false;
    return timestamp.isBefore(_lastLocationUpdate!) ||
        timestamp.isAtSameMomentAs(_lastLocationUpdate!);
  }

  void _recordLocationUpdate(DateTime timestamp) {
    _lastLocationUpdate = timestamp;
  }

  /// Starts polling for dispatch/location updates with retry resilience.
  void _startDispatchPoll(RideProvider rideProvider) {
    _dispatchPollTimer?.cancel();
    _dispatchPollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
      if (!mounted || _isReconnecting) return;
      _pollDispatchUpdate(rideProvider);
    });
  }

  Future<void> _pollDispatchUpdate(RideProvider rideProvider) async {
    if (_isReconnecting) return;
    _isReconnecting = true;

    try {
      // Simulate a network-poll for driver location updates.
      // In production this would be a real stream/subscription.
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;

      // Deduplicate: if no meaningful state change, skip UI rebuild.
      // Emit a lightweight location nudge for chain candidates to keep ETA fresh.
      if (rideProvider.driverStatus == DriverStatus.active &&
          rideProvider.currentDispatchCandidate != null &&
          rideProvider.currentDispatchCandidate!.isChainedFromDropoff) {
        final candidate = rideProvider.currentDispatchCandidate!;
        final now = DateTime.now();
        if (!_isStaleOrDuplicate(now)) {
          _recordLocationUpdate(now);
          // Reduce remaining dropoff minutes as time passes (simulated progress).
          final remaining = (candidate.remainingDropoffMinutes - 1)
              .clamp(0.0, double.infinity);
          rideProvider.setDispatchCandidate(candidate.copyWith(
            remainingDropoffMinutes: remaining,
            pickupEtaMinutes:
                (candidate.pickupEtaMinutes - 1).clamp(0.0, double.infinity),
          ));
        }
      }

      _retryCount = 0; // Reset retry count on successful poll.
    } catch (e) {
      _retryCount++;
      if (!mounted) return;
      if (_retryCount <= _maxRetries) {
        // Non-blocking retry feedback instead of crashing.
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Dispatch poll failed (retry $_retryCount/$_maxRetries)',
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        await Future.delayed(_retryDelay);
        if (mounted) _pollDispatchUpdate(rideProvider);
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Dispatch sync temporarily unavailable. Ride state preserved.',
              style: TextStyle(color: Colors.white),
            ),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      _isReconnecting = false;
    }
  }

  /// Starts a countdown timer for the pickup ETA.
  void _startEtaCountdown(RideProvider rideProvider) {
    _etaCountdownTimer?.cancel();
    _etaCountdownTimer = Timer.periodic(_etaTickInterval, (_) {
      if (!mounted) return;
      final candidate = rideProvider.currentDispatchCandidate;
      if (candidate == null || candidate.pickupEtaMinutes <= 0) {
        _etaCountdownTimer?.cancel();
        return;
      }
      final newEta = (candidate.pickupEtaMinutes - 1 / 60).clamp(
        0.0,
        double.infinity,
      ); // Decrement by 1 second (1/60 minute).
      if (newEta != candidate.pickupEtaMinutes) {
        rideProvider.setDispatchCandidate(candidate.copyWith(
          pickupEtaMinutes: newEta,
        ));
      }
    });
  }

  Future<void> _initializeFromArgs(RideProvider rideProvider) async {
    final args = widget.initialArgs!;
    final vehicleType = args['vehicleType'] as String? ?? 'Bike';
    final paymentMethod = args['paymentMethod'] as String? ?? 'Cash';
    final fare = args['fare'] as double? ?? 0.0;

    rideProvider.selectVehicleType(vehicleType);
    rideProvider.setLoading(true);

    try {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      final rule = RideProvider.fareRules[vehicleType] ??
          RideProvider.fareRules['Bike']!;
      rideProvider.currentRide = Ride(
        id: widget.rideId ?? 'RIDE_${DateTime.now().millisecondsSinceEpoch}',
        passengerId: 'current_user',
        status: RideStatus.searching,
        type: rideProvider.getRideType(vehicleType),
        pickupLocation: Location.fromJson(rideProvider.pickupLocation ?? {}),
        dropLocation: Location.fromJson(rideProvider.dropLocation ?? {}),
        fare: FareBreakdown(
          baseFare: rule.base.toDouble(),
          distanceFare: rideProvider.distanceKm * rule.perKm,
          total: fare,
          currency: 'PKR',
        ),
        payment: PaymentInfo(method: _getPaymentMethod(paymentMethod)),
        timestamps: RideTimestamps(requestedAt: DateTime.now()),
        metadata: {
          'promoCode': rideProvider.appliedPromoCode,
          'vehicleType': vehicleType,
          'distanceKm': rideProvider.distanceKm,
          'paymentMethod': paymentMethod,
        },
      );
      rideProvider.setLoading(false);
      rideProvider.simulateDriverAssignment();
    } catch (e) {
      if (!mounted) return;
      rideProvider.setError('Failed to initialize ride: $e');
      rideProvider.setLoading(false);
    }
  }

  PaymentMethod _getPaymentMethod(String method) {
    switch (method.toLowerCase()) {
      case 'cash':
        return PaymentMethod.cash;
      case 'jazzcash':
        return PaymentMethod.jazzcash;
      case 'easypaisa':
        return PaymentMethod.easypaisa;
      case 'card':
        return PaymentMethod.card;
      default:
        return PaymentMethod.cash;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RideProvider>(
      builder: (context, rideProvider, _) {
        final ride = rideProvider.currentRide;

        if (ride == null) {
          return _buildNoRideState();
        }

        return Scaffold(
          backgroundColor: AppTheme.backgroundLight,
          body: Stack(
            children: [
              _buildMapBackground(ride),
              _buildBottomSheet(ride, rideProvider),
              if (ride.status == RideStatus.driverArrived &&
                  !rideProvider.rideOtpVerified)
                _buildOtpOverlay(rideProvider),
              if (ride.status == RideStatus.cancelled) _buildCancelledOverlay(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNoRideState() {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Track Ride'),
        centerTitle: true,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.directions_car, size: 80, color: AppTheme.primaryGreen),
            const SizedBox(height: 16),
            Text('No Active Ride',
                style: AppTheme.lightTheme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text('Request a ride to start tracking',
                style: AppTheme.lightTheme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.rideRequest),
              child: const Text('Request Ride'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapBackground(Ride ride) {
    return Positioned.fill(
      child: Container(
        color: Colors.grey.shade100,
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.map, size: 80, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(
                    'Live Map View',
                    style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                      color: Colors.grey.shade500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Google Maps Integration - Coming Soon',
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: Colors.grey.shade400,
                    ),
                  ),
                ],
              ),
            ),
            if (ride.status == RideStatus.driverArriving ||
                ride.status == RideStatus.driverArrived)
              _buildDriverMarker(),
            if (ride.status == RideStatus.inProgress) _buildRoutePolyline(),
            // Safety: SOS Button - always visible top right
            _buildSosButton(ride),
          ],
        ),
      ),
    );
  }

  Widget _buildDriverMarker() {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _pulseAnimation.value,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTheme.primaryGreen,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.4),
                  blurRadius: 12,
                  spreadRadius: 4,
                ),
              ],
            ),
            child:
                const Icon(Icons.directions_car, color: Colors.white, size: 24),
          ),
        );
      },
    );
  }

  Widget _buildRoutePolyline() {
    return CustomPaint(
      size: Size.infinite,
      painter: _RoutePainter(),
    );
  }

  // Safety: SOS Button - Top Right Corner
  Widget _buildSosButton(Ride ride) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 16,
      right: 16,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFD32F2F),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFD32F2F).withValues(alpha: 0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: IconButton(
          onPressed: () => _showSosBottomSheet(),
          icon: const Icon(Icons.emergency, color: Colors.white, size: 24),
          padding: const EdgeInsets.all(12),
          tooltip: 'SOS - Emergency',
        ),
      ),
    );
  }

  void _showSosBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.emergency,
                            color: Color(0xFFD32F2F), size: 24),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'SOS - Emergency',
                        style:
                            AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFFD32F2F),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose an emergency action',
                    style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildSosOptionCard(
                    icon: Icons.local_police,
                    title: 'Call Police 15',
                    subtitle: 'Direct call to emergency police helpline',
                    color: const Color(0xFFD32F2F),
                    onTap: () => _callPolice(),
                  ),
                  const SizedBox(height: 12),
                  _buildSosOptionCard(
                    icon: Icons.contacts,
                    title: 'SMS Emergency Contacts',
                    subtitle: 'Send location & alert to all 3 contacts',
                    color: AppTheme.primaryGreen,
                    onTap: () => _smsEmergencyContacts(),
                  ),
                  const SizedBox(height: 12),
                  _buildSosOptionCard(
                    icon: Icons.share_location,
                    title: 'Share Live Location',
                    subtitle: 'Send real-time location link to contacts',
                    color: Colors.blue,
                    onTap: () => _shareLiveLocation(),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSosOptionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, color: color, size: 18),
          ],
        ),
      ),
    );
  }

  void _callPolice() {
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.call, color: Colors.white),
            SizedBox(width: 12),
            Text('Calling Police 15...'),
          ],
        ),
        backgroundColor: const Color(0xFFD32F2F),
      ),
    );
  }

  void _smsEmergencyContacts() {
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 12),
            Text('SMS sent to 3 emergency contacts with location!'),
          ],
        ),
        backgroundColor: AppTheme.successGreen,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _shareLiveLocation() {
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 12),
            Text('Live location link shared to contacts!'),
          ],
        ),
        backgroundColor: AppTheme.successGreen,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildBottomSheet(Ride ride, RideProvider rideProvider) {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 20,
              offset: Offset(0, -5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDragHandle(),
            _buildStatusHeader(ride),
            _buildProgressSteps(ride),
            // Safety: Driver Verification Card
            if (ride.status != RideStatus.requested &&
                ride.status != RideStatus.searching)
              _buildDriverVerificationCard(ride),
            _buildDriverInfo(ride),
            _buildRouteInfo(ride),
            // Safety: Live Location Status
            if (_liveLocationEnabled) _buildLiveLocationStatus(),
            _buildActionButtons(ride, rideProvider),
            _buildFareInfo(ride),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
          ],
        ),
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

  Widget _buildStatusHeader(Ride ride) {
    final statusInfo = _getStatusInfo(ride.status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(statusInfo.icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusInfo.title,
                  style: AppTheme.lightTheme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  statusInfo.subtitle,
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          if (ride.status == RideStatus.searching)
            _buildSearchingAnimation()
          else if (ride.status == RideStatus.driverArriving)
            _buildETABadge(ride),
        ],
      ),
    );
  }

  Widget _buildSearchingAnimation() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(
                      alpha: 0.5 + (0.5 * _pulseAnimation.value * 0.5)),
                  shape: BoxShape.circle,
                ),
              );
            }),
          ),
        );
      },
    );
  }

  Widget _buildETABadge(Ride ride) {
    final rideProvider = context.read<RideProvider>();
    final candidate = rideProvider.currentDispatchCandidate;
    final etaMinutes = candidate?.pickupEtaMinutes ?? 0.0;
    final isChained = candidate?.isChainedFromDropoff ?? false;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isChained) ...[
            const Icon(
              Icons.directions,
              color: AppTheme.primaryGreen,
              size: 16,
            ),
            const SizedBox(width: 6),
          ],
          Icon(
            Icons.access_time,
            color: AppTheme.primaryGreen,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            isChained
                ? 'Handoff ~${etaMinutes.toInt()} min'
                : 'ETA ~${etaMinutes.toInt()} min',
            style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
              color: AppTheme.primaryGreen,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressSteps(Ride ride) {
    final steps = [
      RideStep(
          status: RideStatus.requested,
          label: 'Requested',
          icon: Icons.assignment),
      RideStep(
          status: RideStatus.accepted,
          label: 'Driver\nAccepted',
          icon: Icons.check_circle),
      RideStep(
          status: RideStatus.driverArriving,
          label: 'Arriving',
          icon: Icons.directions_car),
      RideStep(
          status: RideStatus.driverArrived,
          label: 'Arrived',
          icon: Icons.location_on),
      RideStep(
          status: RideStatus.inProgress, label: 'On Trip', icon: Icons.flag),
      RideStep(
          status: RideStatus.completed,
          label: 'Completed',
          icon: Icons.check_circle_outline),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: steps.asMap().entries.map((entry) {
          final index = entry.key;
          final step = entry.value;
          final isActive = _isStepActive(ride.status, step.status);
          final isCompleted = _isStepCompleted(ride.status, step.status);

          return Expanded(
            child: Column(
              children: [
                _buildStepCircle(
                    step, isActive, isCompleted, index == steps.length - 1),
                const SizedBox(height: 8),
                Text(
                  step.label,
                  textAlign: TextAlign.center,
                  style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                    color: isActive || isCompleted
                        ? AppTheme.primaryGreen
                        : AppTheme.textSecondary,
                    fontWeight: isActive || isCompleted
                        ? FontWeight.w600
                        : FontWeight.normal,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  bool _isStepActive(RideStatus current, RideStatus step) {
    final order = [
      RideStatus.requested,
      RideStatus.accepted,
      RideStatus.driverArriving,
      RideStatus.driverArrived,
      RideStatus.inProgress,
      RideStatus.completed,
    ];
    final currentIndex = order.indexOf(current);
    final stepIndex = order.indexOf(step);
    return stepIndex <= currentIndex && stepIndex == currentIndex;
  }

  bool _isStepCompleted(RideStatus current, RideStatus step) {
    final order = [
      RideStatus.requested,
      RideStatus.accepted,
      RideStatus.driverArriving,
      RideStatus.driverArrived,
      RideStatus.inProgress,
      RideStatus.completed,
    ];
    final currentIndex = order.indexOf(current);
    final stepIndex = order.indexOf(step);
    return stepIndex < currentIndex;
  }

  Widget _buildStepCircle(
      RideStep step, bool isActive, bool isCompleted, bool isLast) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        if (!isLast)
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Container(
              height: 2,
              color: isCompleted ? AppTheme.primaryGreen : Colors.grey.shade200,
            ),
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: isCompleted
                ? AppTheme.primaryGreen
                : (isActive ? AppTheme.primaryGreen : Colors.white),
            shape: BoxShape.circle,
            border: Border.all(
              color: isCompleted || isActive
                  ? AppTheme.primaryGreen
                  : Colors.grey.shade300,
              width: 3,
            ),
          ),
          child: isCompleted
              ? const Icon(Icons.check, color: Colors.white, size: 14)
              : (isActive
                  ? AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) => Transform.scale(
                        scale: _pulseAnimation.value * 0.6,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    )
                  : Icon(step.icon, color: Colors.grey.shade400, size: 14)),
        ),
      ],
    );
  }

  // Safety: Driver Verification Card
  Widget _buildDriverVerificationCard(Ride ride) {
    final driverName = ride.metadata?['driverName'] ?? 'Driver';
    final driverVehicle = ride.metadata?['driverVehicle'] ?? 'Vehicle';
    final driverPlate = ride.metadata?['driverPlate'] ?? 'XXX-XXX';
    final driverRating = ride.metadata?['driverRating']?.toDouble() ?? 4.8;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.accentOrange.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: AppTheme.accentOrange.withValues(alpha: 0.2), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.accentOrange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.verified_user,
                    color: AppTheme.accentOrange, size: 20),
              ),
              const SizedBox(width: 12),
              Text(
                'Driver Verification',
                style: AppTheme.lightTheme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.accentOrange,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.successGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle,
                        color: AppTheme.successGreen, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      'OTP 4567 Verified',
                      style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.successGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 12),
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
                    const SizedBox(height: 2),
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
                        Row(
                          children: [
                            const Icon(Icons.star,
                                color: Colors.amber, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              driverRating.toStringAsFixed(1),
                              style: AppTheme.lightTheme.textTheme.bodyMedium
                                  ?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  _buildActionIcon(Icons.call, () => _callDriver(driverName)),
                  const SizedBox(height: 8),
                  _buildActionIcon(
                      Icons.chat, () => _chatWithDriver(driverName)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Safety: Live Location Status
  Widget _buildLiveLocationStatus() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_on, color: AppTheme.primaryGreen, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Live Location ON hai - Family dekh rahi hai',
              style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Switch(
            value: _liveLocationEnabled,
            onChanged: (value) {
              setState(() => _liveLocationEnabled = value);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    value
                        ? 'Live Location ON hai - Family dekh rahi hai'
                        : 'Live Location OFF',
                  ),
                  backgroundColor:
                      value ? AppTheme.successGreen : AppTheme.errorRed,
                ),
              );
            },
            activeColor: AppTheme.primaryGreen,
            activeTrackColor: AppTheme.primaryGreen.withValues(alpha: 0.3),
            inactiveThumbColor: Colors.grey.shade400,
            inactiveTrackColor: Colors.grey.shade300,
          ),
        ],
      ),
    );
  }

  Widget _buildDriverInfo(Ride ride) {
    if (ride.status == RideStatus.requested ||
        ride.status == RideStatus.searching) {
      return _buildFindingDriver();
    }

    final driverName = ride.metadata?['driverName'] ?? 'Driver';
    final driverVehicle = ride.metadata?['driverVehicle'] ?? 'Vehicle';
    final driverPlate = ride.metadata?['driverPlate'] ?? 'XXX-XXX';
    final driverRating = ride.metadata?['driverRating']?.toDouble() ?? 4.8;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.person, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        driverName,
                        style:
                            AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          driverRating.toStringAsFixed(1),
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$driverVehicle • $driverPlate',
                  style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              _buildActionIcon(Icons.call, () => _callDriver(driverName)),
              const SizedBox(width: 8),
              _buildActionIcon(Icons.chat, () => _chatWithDriver(driverName)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFindingDriver() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) => Transform.scale(
              scale: _pulseAnimation.value,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.search,
                    color: AppTheme.primaryGreen, size: 32),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Finding a driver nearby...',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'This usually takes 1-3 minutes',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionIcon(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.primaryGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppTheme.primaryGreen, size: 22),
      ),
    );
  }

  void _callDriver(String driverName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Calling $driverName...'),
        backgroundColor: AppTheme.primaryGreen,
      ),
    );
  }

  void _chatWithDriver(String driverName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Opening chat with $driverName...'),
        backgroundColor: AppTheme.primaryGreen,
      ),
    );
  }

  Widget _buildRouteInfo(Ride ride) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: _buildLocationCard(
              icon: Icons.location_on,
              color: AppTheme.primaryGreen,
              label: 'Pickup',
              address: (ride.pickupLocation.address ?? ''),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildLocationCard(
              icon: Icons.flag,
              color: Colors.red,
              label: 'Drop',
              address: (ride.dropLocation.address ?? ''),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard({
    required IconData icon,
    required Color color,
    required String label,
    required String address,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 16),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            address,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(Ride ride, RideProvider rideProvider) {
    if (ride.status == RideStatus.requested ||
        ride.status == RideStatus.searching) {
      return _buildCancelButton(rideProvider);
    }

    if (ride.status == RideStatus.accepted ||
        ride.status == RideStatus.driverArriving ||
        ride.status == RideStatus.driverArrived) {
      return _buildPreTripActions(rideProvider);
    }

    if (ride.status == RideStatus.inProgress) {
      return _buildDuringTripActions(rideProvider);
    }

    if (ride.status == RideStatus.completed) {
      return _buildPostTripActions();
    }

    return const SizedBox.shrink();
  }

  Widget _buildCancelButton(RideProvider rideProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: OutlinedButton.icon(
        onPressed: rideProvider.isLoading
            ? null
            : () => _showCancelDialog(rideProvider),
        icon: const Icon(Icons.cancel, color: AppTheme.errorRed),
        label: Text(
          'Cancel Ride',
          style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
            color: AppTheme.errorRed,
            fontWeight: FontWeight.w600,
          ),
        ),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 52),
          side: const BorderSide(color: AppTheme.errorRed, width: 2),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }

  Widget _buildPreTripActions(RideProvider rideProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _shareTrip(),
              icon: const Icon(Icons.share_location),
              label: const Text('Share Trip'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.safety),
              icon: const Icon(Icons.emergency, color: AppTheme.errorRed),
              label: Text(
                'SOS',
                style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                  color: AppTheme.errorRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                side: const BorderSide(color: AppTheme.errorRed, width: 2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: rideProvider.isLoading
                  ? null
                  : () => _showCancelDialog(rideProvider),
              icon: const Icon(Icons.cancel),
              label: const Text('Cancel'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.errorRed,
                minimumSize: const Size(double.infinity, 52),
                side: const BorderSide(color: AppTheme.errorRed, width: 1),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDuringTripActions(RideProvider rideProvider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _shareTrip(),
              icon: const Icon(Icons.share_location),
              label: const Text('Share Trip'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.safety),
              icon: const Icon(Icons.emergency, color: AppTheme.errorRed),
              label: Text(
                'SOS',
                style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                  color: AppTheme.errorRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                side: const BorderSide(color: AppTheme.errorRed, width: 2),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostTripActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _rateDriver(),
              icon: const Icon(Icons.star),
              label: const Text('Rate Driver'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.rideHistory),
              icon: const Icon(Icons.history),
              label: const Text('View Receipt'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _shareTrip() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Sharing trip location...'),
        backgroundColor: AppTheme.primaryGreen,
      ),
    );
  }

  void _rateDriver() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Opening rating screen...'),
        backgroundColor: AppTheme.primaryGreen,
      ),
    );
  }

  void _showCancelDialog(RideProvider rideProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Cancel Ride?'),
        content: const Text(
            'Are you sure you want to cancel this ride? A cancellation fee may apply.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep Ride'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              rideProvider.cancelRide();
              Navigator.pushNamedAndRemoveUntil(
                  context, AppRoutes.home, (route) => false);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorRed),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildFareInfo(Ride ride) {
    if (ride.status == RideStatus.requested ||
        ride.status == RideStatus.searching) {
      return const SizedBox.shrink();
    }

    final fare = ride.fare;
    final promoCode = ride.metadata?['promoCode'];
    final promoDiscount = promoCode != null
        ? _calculatePromoDiscount(fare.total, promoCode)
        : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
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
            'Fare Breakdown',
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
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
          if (promoDiscount > 0)
            _buildFareRow('Promo Discount ($promoCode)',
                '-Rs. ${promoDiscount.toStringAsFixed(0)}',
                color: AppTheme.successGreen),
          const Divider(height: 16),
          _buildFareRow('Total', 'Rs. ${fare.total.toStringAsFixed(0)}',
              isTotal: true),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _getPaymentColor(ride.payment.method)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _getPaymentIcon(ride.payment.method),
                  color: _getPaymentColor(ride.payment.method),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment Method',
                      style: AppTheme.lightTheme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    Text(
                      _getPaymentLabel(ride.payment.method),
                      style:
                          AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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

  double _calculatePromoDiscount(double total, String promoCode) {
    final promoRules = RideProvider.promoRules;
    if (!promoRules.containsKey(promoCode)) return 0.0;

    final promo = promoRules[promoCode]!;
    if (promo.percent > 0) {
      double discount = total * (promo.percent / 100);
      if (promo.maxDiscount > 0 && discount > promo.maxDiscount) {
        discount = promo.maxDiscount.toDouble();
      }
      return discount;
    } else if (promo.flat > 0) {
      return promo.flat.toDouble();
    }
    return 0.0;
  }

  Widget _buildFareRow(String label, String value,
      {Color? color, bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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

  Widget _buildOtpOverlay(RideProvider rideProvider) {
    final otpControllers = List.generate(4, (_) => TextEditingController());
    final focusNodes = List.generate(4, (_) => FocusNode());
    String readOtp() => otpControllers.map((c) => c.text).join();

    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.lock_outline,
                    color: Colors.white, size: 40),
              ),
              const SizedBox(height: 24),
              Text(
                'Enter Ride OTP',
                style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Share the 4-digit OTP with your driver to start the trip',
                textAlign: TextAlign.center,
                style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  return Container(
                    width: 56,
                    height: 56,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Center(
                      child: TextField(
                        focusNode: focusNodes[index],
                        controller: otpControllers[index],
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        maxLength: 1,
                        showCursor: false,
                        decoration: const InputDecoration(
                          counterText: '',
                          border: InputBorder.none,
                        ),
                        style: AppTheme.lightTheme.textTheme.headlineMedium
                            ?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        onChanged: (value) {
                          if (value.length == 1 && index < 3) {
                            FocusScope.of(context)
                                .requestFocus(focusNodes[index + 1]);
                          } else if (value.isEmpty && index > 0) {
                            FocusScope.of(context)
                                .requestFocus(focusNodes[index - 1]);
                          }
                        },
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isVerifyingOtp
                      ? null
                      : () async {
                          final otp = readOtp();
                          if (otp.length != 4) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter 4-digit OTP'),
                                backgroundColor: AppTheme.errorRed,
                              ),
                            );
                            return;
                          }
                          setState(() => _isVerifyingOtp = true);
                          try {
                            await rideProvider.verifyRideOtp(otp);
                            if (!mounted) return;
                            if (rideProvider.error == null) {
                              ScaffoldMessenger.of(context)
                                  .hideCurrentSnackBar();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('OTP verified. Trip started.'),
                                  backgroundColor: AppTheme.successGreen,
                                ),
                              );
                            }
                          } catch (e) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('OTP verification failed: $e'),
                                backgroundColor: AppTheme.errorRed,
                              ),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _isVerifyingOtp = false);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: _isVerifyingOtp
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Verify & Start Trip',
                          style: AppTheme.lightTheme.textTheme.labelLarge
                              ?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('OTP sent to driver (Demo: 4567)'),
                      backgroundColor: AppTheme.primaryGreen,
                    ),
                  );
                },
                child: Text(
                  'Resend OTP',
                  style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                    color: AppTheme.primaryGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCancelledOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: AppTheme.errorRed.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cancel,
                    color: AppTheme.errorRed, size: 50),
              ),
              const SizedBox(height: 24),
              Text(
                'Ride Cancelled',
                style: AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.errorRed,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Your ride has been cancelled. No charges applied.',
                textAlign: TextAlign.center,
                style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamedAndRemoveUntil(
                      context, AppRoutes.home, (route) => false),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(
                    'Back to Home',
                    style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RideStep {
  final RideStatus status;
  final String label;
  final IconData icon;

  RideStep({
    required this.status,
    required this.label,
    required this.icon,
  });
}

class _RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.primaryGreen
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final dashPaint = Paint()
      ..color = AppTheme.primaryGreen.withValues(alpha: 0.3)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    path.moveTo(centerX, centerY - 150);
    path.cubicTo(
      centerX - 80,
      centerY - 50,
      centerX + 80,
      centerY + 50,
      centerX,
      centerY + 150,
    );

    canvas.drawPath(path, dashPaint);

    final dashPath = Path();
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        final tangent = metric.getTangentForOffset(distance);
        if (tangent != null) {
          dashPath.moveTo(tangent.position.dx, tangent.position.dy);
          distance += 20;
          final nextTangent = metric.getTangentForOffset(distance);
          if (nextTangent != null) {
            dashPath.lineTo(nextTangent.position.dx, nextTangent.position.dy);
          }
        }
        distance += 20;
      }
    }
    canvas.drawPath(dashPath, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
