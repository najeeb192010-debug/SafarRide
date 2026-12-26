import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ride_model.dart';
import '../models/dispatch_candidate.dart';
import '../providers/wallet_provider.dart';

class RideProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _error;
  Ride? _currentRide;
  final List<Ride> _rideHistory = [];
  String _selectedVehicleType = 'Bike';
  Map<String, dynamic>? _pickupLocation;
  Map<String, dynamic>? _dropLocation;
  List<Map<String, dynamic>> _waypoints = [];
  String? _appliedPromoCode;
  FareQuote? _fareQuote;
  DispatchCandidate? _dispatchCandidate;
  double _distanceKm = 0.0;
  double _pickupDistanceKm = 0.0;
  int _waitingMinutes = 0;
  bool _driverArrived = false;
  bool _rideOtpVerified = false;
  int _driverIndex = 0;
  bool _isRecalculating = false;

  // Driver dispatch / lifecycle state
  DriverStatus _driverStatus = DriverStatus.offline;
  DispatchCandidate? _currentDispatchCandidate;
  bool _isAccepting = false;
  bool _isCompletingHandoff = false;
  bool _isCompletingTrip = false;
  bool _isProcessing = false;

  // Wallet provider reference for refund processing
  WalletProvider? _walletProvider;

  void setWalletProvider(WalletProvider provider) {
    _walletProvider = provider;
  }

  bool get isCancelling => _isCancelling;
  bool _isCancelling = false;

  // Idempotency keys for cancellation/refund operations
  final Set<String> _processedCancellationIds = {};

  /// Validates that an amount is finite and positive.
  static bool _isValidAmount(double amount) {
    return amount.isFinite && amount > 0;
  }

  // ---- Parcel / courier state ----
  double? _parcelWeightKg;
  double? _parcelLengthCm;
  double? _parcelWidthCm;
  double? _parcelHeightCm;
  String? _parcelTier; // 'standard', 'bulky', 'heavy'

  static const double _maxWeightKg = 50.0;
  static const double _maxDimensionCm = 100.0;
  static const int _maxWaypoints = 5;

  static const Map<String, ParcelTierRule> _parcelTierRules = {
    'standard': ParcelTierRule(maxWeightKg: 10.0, maxDimensionCm: 50.0),
    'bulky': ParcelTierRule(maxWeightKg: 30.0, maxDimensionCm: 80.0),
    'heavy': ParcelTierRule(maxWeightKg: 50.0, maxDimensionCm: 100.0),
  };

  static const String _recentPlacesKey = 'recent_places';
  static const int _maxRecentPlaces = 10;
  bool _recentPlacesLoaded = false;
  final List<Map<String, dynamic>> _recentPlaces = [];

  static final Map<String, FareRule> _fareRules = {
    'Bike': FareRule(base: 50, perKm: 15, minimum: 220),
    'Mini': FareRule(base: 100, perKm: 30, minimum: 390),
    'Economy': FareRule(base: 120, perKm: 35, minimum: 490),
    'Comfort': FareRule(base: 150, perKm: 45, minimum: 650),
    'Auto': FareRule(base: 70, perKm: 20, minimum: 280),
    'XL': FareRule(base: 200, perKm: 55, minimum: 790),
  };

  static final List<DriverInfo> _drivers = [
    DriverInfo(
        name: 'Ahmed Khan',
        vehicle: 'Alto',
        plate: 'LEA-456',
        rating: 4.8,
        totalRides: 1200,
        type: 'Mini'),
    DriverInfo(
        name: 'Bilal',
        vehicle: 'Swift',
        plate: 'KHI-7890',
        rating: 4.7,
        totalRides: 950,
        type: 'Economy'),
    DriverInfo(
        name: 'Usman',
        vehicle: 'Corolla',
        plate: 'KHI-1122',
        rating: 4.9,
        totalRides: 1500,
        type: 'Comfort'),
    DriverInfo(
        name: 'Fatima',
        vehicle: 'Corolla',
        plate: 'KHI-3344',
        rating: 4.9,
        totalRides: 800,
        type: 'Comfort',
        isWomenOnly: true),
  ];

  static final Map<String, PromoRule> _promoRules = {
    'SAFAR50': PromoRule(
        percent: 50,
        maxDiscount: 200,
        minFare: 300,
        description: '50% off, Max Rs. 200'),
    'FIRST100':
        PromoRule(flat: 100, description: 'Rs. 100 off, First ride only'),
    'KARACHI20': PromoRule(
        percent: 20, maxDiscount: 200, description: '20% off, Karachi only'),
    'WELCOME30': PromoRule(
        percent: 30,
        maxDiscount: 150,
        minFare: 200,
        description: '30% off, New user'),
  };

  static Map<String, PromoRule> get promoRules => _promoRules;
  static Map<String, FareRule> get fareRules => _fareRules;

  bool get isLoading => _isLoading;
  String? get error => _error;
  Ride? get currentRide => _currentRide;
  void setCurrentRide(Ride? ride) {
    _currentRide = ride;
    notifyListeners();
  }

  set currentRide(Ride? ride) {
    _currentRide = ride;
    notifyListeners();
  }

  RideType getRideType(String v) => _getRideType(v);
  void simulateDriverAssignment() => _simulateDriverAssignment();
  List<Ride> get rideHistory => _rideHistory;
  String get selectedVehicleType => _selectedVehicleType;
  Map<String, dynamic>? get pickupLocation => _pickupLocation;
  Map<String, dynamic>? get dropLocation => _dropLocation;
  List<Map<String, dynamic>> get waypoints => _waypoints;
  List<Map<String, dynamic>> get recentPlaces => _recentPlaces;
  double get distanceKm => _distanceKm;
  double get pickupDistanceKm => _pickupDistanceKm;
  int get waitingMinutes => _waitingMinutes;
  bool get rideOtpVerified => _rideOtpVerified;
  bool get isRecalculating => _isRecalculating;
  DriverStatus get driverStatus => _driverStatus;
  DispatchCandidate? get currentDispatchCandidate => _currentDispatchCandidate;
  bool get isAccepting => _isAccepting;
  bool get isCompletingHandoff => _isCompletingHandoff;
  bool get isCompletingTrip => _isCompletingTrip;
  bool get isProcessing => _isProcessing;
  bool get isChainedFromDropoff =>
      _currentDispatchCandidate?.isChainedFromDropoff ?? false;
  double get pickupEtaMinutes =>
      _currentDispatchCandidate?.pickupEtaMinutes ?? 0.0;

  /// Parcel / courier getters
  double? get parcelWeightKg => _parcelWeightKg;
  double? get parcelLengthCm => _parcelLengthCm;
  double? get parcelWidthCm => _parcelWidthCm;
  double? get parcelHeightCm => _parcelHeightCm;
  String? get parcelTier => _parcelTier;
  static Map<String, ParcelTierRule> get parcelTierRules => _parcelTierRules;

  /// Returns true if no driver dispatch mutation is currently in flight.
  /// Prevents rapid double-taps and concurrent state corruption.
  bool get canMutateDispatch =>
      !_isProcessing &&
      !_isAccepting &&
      !_isCompletingHandoff &&
      !_isCompletingTrip;

  void _setProcessing(bool value) {
    _isProcessing = value;
    notifyListeners();
  }

  List<DriverInfo> get drivers => _drivers;

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void setError(String? value) {
    _error = value;
    notifyListeners();
  }

  void selectVehicleType(String type) {
    _selectedVehicleType = type;
    _clearStaleQuoteState();
    notifyListeners();
  }

  void setPickupLocation(Map<String, dynamic> location) {
    _pickupLocation = location;
    _clearStaleQuoteState();
    notifyListeners();
  }

  void setDropLocation(Map<String, dynamic> location) {
    _dropLocation = location;
    _clearStaleQuoteState();
    notifyListeners();
  }

  void setWaypoints(List<Map<String, dynamic>> waypoints) {
    final validated = _validateWaypoints(waypoints);
    if (validated == null) return;
    _waypoints = validated;
    _clearStaleQuoteState();
    notifyListeners();
  }

  /// Sets parcel details with validation. Returns null if invalid.
  bool setParcelDetails({
    required double weightKg,
    required double lengthCm,
    required double widthCm,
    required double heightCm,
    required String tier,
  }) {
    // Validate weight
    if (weightKg.isNaN || weightKg <= 0 || weightKg > _maxWeightKg) {
      setError('Weight must be between 0.1 and $_maxWeightKg kg');
      return false;
    }
    // Validate dimensions
    for (final dim in [lengthCm, widthCm, heightCm]) {
      if (dim.isNaN || dim <= 0 || dim > _maxDimensionCm) {
        setError('Dimensions must be between 0.1 and $_maxDimensionCm cm');
        return false;
      }
    }
    // Validate tier
    if (!_parcelTierRules.containsKey(tier)) {
      setError('Invalid parcel tier: $tier');
      return false;
    }
    final rule = _parcelTierRules[tier]!;
    if (weightKg > rule.maxWeightKg) {
      setError('Weight exceeds tier limit of ${rule.maxWeightKg} kg');
      return false;
    }
    if (lengthCm > rule.maxDimensionCm ||
        widthCm > rule.maxDimensionCm ||
        heightCm > rule.maxDimensionCm) {
      setError('Dimension exceeds tier limit of ${rule.maxDimensionCm} cm');
      return false;
    }

    _parcelWeightKg = weightKg;
    _parcelLengthCm = lengthCm;
    _parcelWidthCm = widthCm;
    _parcelHeightCm = heightCm;
    _parcelTier = tier;
    notifyListeners();
    return true;
  }

  /// Clears parcel details.
  void clearParcelDetails() {
    _parcelWeightKg = null;
    _parcelLengthCm = null;
    _parcelWidthCm = null;
    _parcelHeightCm = null;
    _parcelTier = null;
    notifyListeners();
  }

  /// Returns true if the selected vehicle type can carry the declared parcel.
  bool isVehicleCompatible(String vehicleType) {
    if (_parcelWeightKg == null || _parcelTier == null) return true;
    final rule = _parcelTierRules[_parcelTier!];
    if (rule == null) return false;
    // Vehicle tier mapping to courier tier
    final vehicleCourierTier = _vehicleToCourierTier(vehicleType);
    if (vehicleCourierTier != _parcelTier &&
        vehicleCourierTier != 'any' &&
        _parcelTier != 'any') {
      return false;
    }
    final vehicleMaxWeight = _vehicleMaxWeightKg(vehicleType);
    if (vehicleMaxWeight < _parcelWeightKg!) return false;
    return true;
  }

  /// Validates waypoints: no duplicates, no empty entries, max count enforced.
  /// Returns null if invalid.
  List<Map<String, dynamic>>? _validateWaypoints(
      List<Map<String, dynamic>> waypoints) {
    if (waypoints.length > _maxWaypoints) {
      setError('Maximum $_maxWaypoints waypoints allowed');
      return null;
    }
    final seen = <String>{};
    for (final wp in waypoints) {
      final lat = (wp['latitude'] ?? 0).toDouble();
      final lng = (wp['longitude'] ?? 0).toDouble();
      if (!lat.isFinite || !lng.isFinite) {
        setError('Invalid waypoint coordinates');
        return null;
      }
      final key = '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
      if (seen.contains(key)) {
        setError('Duplicate waypoint detected');
        return null;
      }
      seen.add(key);
    }
    return List<Map<String, dynamic>>.from(waypoints);
  }

  String _vehicleToCourierTier(String vehicleType) {
    switch (vehicleType) {
      case 'Bike':
        return 'standard';
      case 'Rickshaw':
      case 'Auto':
        return 'standard';
      case 'Economy':
      case 'Comfort AC':
      case 'Comfort':
        return 'standard';
      case 'Premium':
        return 'bulky';
      case 'Van':
      case 'XL':
        return 'heavy';
      default:
        return 'standard';
    }
  }

  double _vehicleMaxWeightKg(String vehicleType) {
    switch (vehicleType) {
      case 'Bike':
        return 10.0;
      case 'Rickshaw':
      case 'Auto':
        return 15.0;
      case 'Economy':
      case 'Comfort AC':
      case 'Comfort':
        return 20.0;
      case 'Premium':
        return 30.0;
      case 'Van':
      case 'XL':
        return 50.0;
      default:
        return 10.0;
    }
  }

  void addWaypoint(Map<String, dynamic> waypoint) {
    _waypoints = List<Map<String, dynamic>>.from(_waypoints)..add(waypoint);
    _clearStaleQuoteState();
    notifyListeners();
  }

  void removeWaypoint(int index) {
    if (index < 0 || index >= _waypoints.length) return;
    _waypoints = List<Map<String, dynamic>>.from(_waypoints)..removeAt(index);
    _clearStaleQuoteState();
    notifyListeners();
  }

  void clearWaypoints() {
    _waypoints = [];
    _clearStaleQuoteState();
    notifyListeners();
  }

  void _clearStaleQuoteState() {
    _fareQuote = null;
    _dispatchCandidate = null;
    setError(null);
  }

  Future<void> recalculateQuote() async {
    if (_isRecalculating) return;
    if (_pickupLocation == null || _dropLocation == null) return;

    _isRecalculating = true;
    notifyListeners();

    try {
      await Future.delayed(Duration.zero);
      final distance = _distanceKm > 0
          ? _distanceKm
          : _estimateDistanceKm(_pickupLocation!, _dropLocation!);
      final rule = _fareRules[_selectedVehicleType] ?? _fareRules['Bike']!;

      final baseFare = rule.base.toDouble();
      final distanceFare = distance * rule.perKm;
      final timeFare = (distance / 20.0 * 60.0).clamp(0.0, double.infinity);
      final demandMultiplier = 1.0;
      final subtotal = baseFare + distanceFare + timeFare;
      final promoDiscount = _appliedPromoCode != null &&
              _promoRules.containsKey(_appliedPromoCode!)
          ? _promoRules[_appliedPromoCode!]!.flat.toDouble()
          : 0.0;
      final total = (subtotal - promoDiscount).clamp(0.0, double.infinity);

      setFareQuote(FareQuote(
        quoteId: 'Q_${DateTime.now().millisecondsSinceEpoch}',
        baseFare: baseFare,
        distanceFare: distanceFare,
        timeFare: timeFare,
        demandMultiplier: demandMultiplier,
        subtotal: subtotal,
        total: total,
        currency: 'PKR',
        vehicleTier: _selectedVehicleType,
      ));

      setDistanceKm(distance);
    } finally {
      _isRecalculating = false;
      notifyListeners();
    }
  }

  double _estimateDistanceKm(Map<String, dynamic> a, Map<String, dynamic> b) {
    final latA = (a['latitude'] ?? 0.0).toDouble();
    final lonA = (a['longitude'] ?? 0.0).toDouble();
    final latB = (b['latitude'] ?? 0.0).toDouble();
    final lonB = (b['longitude'] ?? 0.0).toDouble();
    return _haversineKm(latA, lonA, latB, lonB);
  }

  static double _haversineKm(
      double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.asin(math.sqrt(a));
    return earthRadiusKm * c;
  }

  static double _deg2rad(double deg) => deg * (math.pi / 180.0);

  Future<void> updateDistanceAndRecalculate(double distance) async {
    _distanceKm = distance.clamp(0.0, double.infinity);
    await recalculateQuote();
  }

  void setDistanceKm(double distance) {
    _distanceKm = distance;
    notifyListeners();
  }

  void setPickupDistanceKm(double distance) {
    _pickupDistanceKm = distance;
    notifyListeners();
  }

  void setWaitingMinutes(int minutes) {
    _waitingMinutes = minutes;
    notifyListeners();
  }

  void setDriverArrived(bool arrived) {
    _driverArrived = arrived;
    notifyListeners();
  }

  double calculatePickupCharge(double pickupDistanceKm, int perKm) {
    if (pickupDistanceKm <= 1.0) {
      return 0.0;
    } else if (pickupDistanceKm <= 2.0) {
      return 100.0;
    } else {
      return 100.0 + (pickupDistanceKm - 2.0) * perKm;
    }
  }

  double calculatePaidKm(double tripDistanceKm, double pickupDistanceKm) {
    if (pickupDistanceKm <= 1.0) {
      return tripDistanceKm;
    }
    return tripDistanceKm + (pickupDistanceKm - 1.0);
  }

  double calculateWaitingCharge(int waitingMinutes) {
    if (waitingMinutes <= 3) {
      return 0.0;
    }
    return (waitingMinutes - 3) * 5.0;
  }

  double calculateNightSurcharge(double fare, DateTime rideTime) {
    final hour = rideTime.hour;
    if (hour >= 23 || hour < 6) {
      return fare * 0.20;
    }
    return 0.0;
  }

  double calculateCancellationFee(bool driverArrived) {
    if (driverArrived) {
      return 100.0;
    }
    return 0.0;
  }

  bool isRushHour(DateTime time) {
    final hour = time.hour;
    return (hour >= 8 && hour < 10) || (hour >= 17 && hour < 19);
  }

  double calculateRushHourBonus(DateTime time) {
    return isRushHour(time) ? 50.0 : 0.0;
  }

  FareBreakdown calculateFareBreakdown({
    String? promoCode,
    double? pickupDistanceKm,
    int? waitingMinutes,
    DateTime? rideTime,
    bool? driverArrivedForCancellation,
  }) {
    final rule = _fareRules[_selectedVehicleType] ?? _fareRules['Bike']!;

    final pickupDist = pickupDistanceKm ?? _pickupDistanceKm;
    final waitMins = waitingMinutes ?? _waitingMinutes;
    final time = rideTime ?? DateTime.now();
    final driverArr = driverArrivedForCancellation ?? _driverArrived;

    final paidKm = calculatePaidKm(_distanceKm, pickupDist);
    double baseFare = rule.base + (paidKm * rule.perKm);
    if (baseFare < rule.minimum) baseFare = rule.minimum.toDouble();

    final pickupCharge = calculatePickupCharge(pickupDist, rule.perKm);
    baseFare += pickupCharge;

    final waitingCharge = calculateWaitingCharge(waitMins);
    baseFare += waitingCharge;

    final nightSurcharge = calculateNightSurcharge(baseFare, time);
    baseFare += nightSurcharge;

    double promoDiscount = 0.0;
    if (promoCode != null && _promoRules.containsKey(promoCode)) {
      final promo = _promoRules[promoCode]!;
      if (promo.percent > 0) {
        double discount = baseFare * (promo.percent / 100);
        if (promo.maxDiscount > 0 && discount > promo.maxDiscount) {
          discount = promo.maxDiscount.toDouble();
        }
        promoDiscount = discount;
      } else if (promo.flat > 0) {
        promoDiscount = promo.flat.toDouble();
      }
      if (promo.minFare > 0 && (baseFare - promoDiscount) < promo.minFare) {
        promoDiscount = baseFare - promo.minFare;
      }
      if (promoDiscount < 0) promoDiscount = 0;
      if (promoDiscount > baseFare) promoDiscount = baseFare;
    }

    final fareAfterPromo = baseFare - promoDiscount;
    final passengerDiscount = fareAfterPromo * 0.10;
    final passengerPay =
        (fareAfterPromo - passengerDiscount).clamp(0.0, double.infinity);
    final driverBonus = baseFare * 0.06;
    final rushHourBonus = calculateRushHourBonus(time);
    final driverEarning = baseFare + driverBonus + rushHourBonus;
    final companyEarning = 0.0;

    final cancellationFee = calculateCancellationFee(driverArr);

    return FareBreakdown(
      baseFare: baseFare,
      distanceFare: paidKm * rule.perKm,
      promoDiscount: promoDiscount,
      pickupCharge: pickupCharge,
      waitingCharge: waitingCharge,
      nightSurcharge: nightSurcharge,
      cancellationFee: cancellationFee,
      paidKm: paidKm,
      passengerDiscount: passengerDiscount,
      passengerPay: passengerPay,
      driverBonus: driverBonus,
      driverEarning: driverEarning,
      companyEarning: companyEarning,
      total: baseFare,
      currency: 'PKR',
      rushHourBonus: rushHourBonus,
    );
  }

  double calculateFare({String? promoCode}) {
    return calculateFareBreakdown(promoCode: promoCode).passengerPay;
  }

  Future<void> requestRide(BuildContext context) async {
    if (_pickupLocation == null || _dropLocation == null) {
      setError('Please select both pickup and drop locations');
      return;
    }
    if (_distanceKm <= 0) {
      setError('Please calculate distance first');
      return;
    }

    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 2));

      final fareBreakdown =
          calculateFareBreakdown(promoCode: _appliedPromoCode);

      _currentRide = Ride(
        id: 'RIDE_${DateTime.now().millisecondsSinceEpoch}',
        passengerId: 'current_user',
        status: RideStatus.searching,
        type: _getRideType(_selectedVehicleType),
        pickupLocation: Location.fromJson(_pickupLocation!),
        dropLocation: Location.fromJson(_dropLocation!),
        fare: fareBreakdown,
        payment: PaymentInfo(method: PaymentMethod.cash),
        timestamps: RideTimestamps(requestedAt: DateTime.now()),
        metadata: {
          'promoCode': _appliedPromoCode,
          'vehicleType': _selectedVehicleType,
          'distanceKm': _distanceKm,
          'pickupDistanceKm': _pickupDistanceKm,
          'waitingMinutes': _waitingMinutes,
        },
      );

      _simulateDriverAssignment();
      notifyListeners();
    } catch (e) {
      setError('Failed to request ride: $e');
    } finally {
      setLoading(false);
    }
  }

  void _simulateDriverAssignment() {
    Future.delayed(Duration(seconds: 3), () {
      if (_currentRide == null) return;

      final availableDrivers = _drivers.where((d) {
        if (d.isWomenOnly) return false;
        if (!d.isAvailableForAssignment) return false;
        return d.type == _selectedVehicleType ||
            (_selectedVehicleType == 'Bike' && d.type == 'Mini') ||
            (_selectedVehicleType == 'Auto' && d.type == 'Mini');
      }).toList();

      final driver = availableDrivers.isNotEmpty
          ? availableDrivers[_driverIndex % availableDrivers.length]
          : _drivers
              .firstWhere((d) => !d.isWomenOnly && d.isAvailableForAssignment);

      _driverIndex++;

      _currentRide = _currentRide!.copyWith(
        status: RideStatus.accepted,
        driverId: 'driver_${driver.name.replaceAll(' ', '_')}',
        metadata: {
          ..._currentRide!.metadata ?? {},
          'driverName': driver.name,
          'driverVehicle': driver.vehicle,
          'driverPlate': driver.plate,
          'driverRating': driver.rating,
        },
      );
      notifyListeners();

      Future.delayed(Duration(seconds: 5), () {
        if (_currentRide == null) return;
        _currentRide =
            _currentRide!.copyWith(status: RideStatus.driverArriving);
        notifyListeners();

        Future.delayed(Duration(seconds: 5), () {
          if (_currentRide == null) return;
          _currentRide =
              _currentRide!.copyWith(status: RideStatus.driverArrived);
          _driverArrived = true;
          notifyListeners();
        });
      });
    });
  }

  Future<void> verifyRideOtp(String otp) async {
    if (otp == '4567') {
      _rideOtpVerified = true;
      if (_currentRide != null) {
        _currentRide = _currentRide!.copyWith(
          status: RideStatus.inProgress,
          timestamps:
              _currentRide!.timestamps.copyWith(startedAt: DateTime.now()),
        );
      }
      notifyListeners();
    } else {
      setError('Invalid Ride OTP. Please try again.');
    }
  }

  void submitDriverRating(String driverName, double rating) {
    if (rating < 1 || rating > 5) {
      setError('Rating must be between 1 and 5');
      return;
    }

    final driverIndex = _drivers.indexWhere((d) => d.name == driverName);
    if (driverIndex == -1) {
      setError('Driver not found');
      return;
    }

    final updatedDriver = _drivers[driverIndex].addRating(rating);
    _drivers[driverIndex] = updatedDriver;
    notifyListeners();
  }

  void applyPromoCode(String code) {
    final upper = code.toUpperCase();
    if (_promoRules.containsKey(upper)) {
      _appliedPromoCode = upper;
      setError(null);
      notifyListeners();
    } else {
      setError('Invalid promo code');
    }
  }

  void removePromoCode() {
    _appliedPromoCode = null;
    notifyListeners();
  }

  String? get appliedPromoCode => _appliedPromoCode;

  FareQuote? get fareQuote => _fareQuote;
  void setFareQuote(FareQuote quote) {
    _fareQuote = quote;
    notifyListeners();
  }

  void clearFareQuote() {
    _fareQuote = null;
    notifyListeners();
  }

  DispatchCandidate? get dispatchCandidate => _dispatchCandidate;
  void setDispatchCandidate(DispatchCandidate? candidate) {
    _dispatchCandidate = candidate;
    notifyListeners();
  }

  void clearDispatchCandidate() {
    _dispatchCandidate = null;
    notifyListeners();
  }

  // ---- Fare Lock ----

  FareLock? _fareLock;
  final List<LedgerEntry> _ledger = [];

  FareLock? get fareLock => _fareLock;
  List<LedgerEntry> get ledger => _ledger;

  /// Locks the final fare at trip confirmation.
  /// Once locked, post-confirmation promo edits cannot mutate these totals.
  FareLock lockFare({
    required String rideId,
    required double baseFare,
    required double distanceFare,
    required double timeFare,
    required double demandMultiplier,
    required double promoDiscount,
    required double subtotal,
    required double total,
    required String currency,
    required String vehicleTier,
  }) {
    // Reconcile to prevent negative/NaN amounts before locking.
    final safePromo = promoDiscount.isNaN || promoDiscount < 0
        ? 0.0
        : promoDiscount.clamp(0.0, subtotal);
    final safeSubtotal = subtotal.isNaN || subtotal < 0 ? 0.0 : subtotal;
    final safeTotal = total.isNaN || total < 0 ? 0.0 : total;

    _fareLock = FareLock(
      lockId: 'LOCK_${DateTime.now().millisecondsSinceEpoch}',
      rideId: rideId,
      baseFare: baseFare.isNaN || baseFare < 0 ? 0.0 : baseFare,
      distanceFare: distanceFare.isNaN || distanceFare < 0 ? 0.0 : distanceFare,
      timeFare: timeFare.isNaN || timeFare < 0 ? 0.0 : timeFare,
      demandMultiplier: demandMultiplier.isNaN || demandMultiplier < 1.0
          ? 1.0
          : demandMultiplier,
      promoDiscount: safePromo,
      subtotal: safeSubtotal,
      total: safeTotal.clamp(0.0, double.infinity),
      currency: currency,
      vehicleTier: vehicleTier,
      isLocked: true,
      lockedAt: DateTime.now(),
    );
    notifyListeners();
    return _fareLock!;
  }

  /// Reconciles the current fare lock to guarantee no negative or NaN amounts.
  FareLock? reconcilePromoDiscount() {
    if (_fareLock == null) return null;
    _fareLock = _fareLock!.reconcile();
    notifyListeners();
    return _fareLock;
  }

  /// Cancels a ride with refund calculation.
  /// Returns the refund amount (0 if driver already arrived).
  Future<double> cancelRideWithRefund({
    required String rideId,
    required bool driverArrived,
    required PaymentMethod refundMethod,
    String? idempotencyKey,
  }) async {
    // Idempotent guard
    if (idempotencyKey != null &&
        _processedCancellationIds.contains(idempotencyKey)) {
      return 0.0;
    }
    if (!canMutateDispatch || _currentRide == null) return 0.0;

    _isCancelling = true;
    notifyListeners();

    try {
      final cancellationFee = calculateCancellationFee(driverArrived);
      final lockedTotal = _fareLock?.total ?? _currentRide!.fare.total;
      final refundAmount = (lockedTotal - cancellationFee).clamp(
        0.0,
        double.infinity,
      );

      // Update ride status
      _currentRide = _currentRide!.copyWith(
        status: RideStatus.cancelled,
        timestamps: _currentRide!.timestamps.copyWith(
          cancelledAt: DateTime.now(),
        ),
        fare: _currentRide!.fare.copyWith(cancellationFee: cancellationFee),
        cancellationBy: 'passenger',
      );
      _rideHistory.insert(0, _currentRide!);
      _currentRide = null;
      _appliedPromoCode = null;
      _distanceKm = 0.0;
      _pickupDistanceKm = 0.0;
      _waitingMinutes = 0;
      _driverArrived = false;

      // Add ledger entry for cancellation fee
      if (cancellationFee > 0) {
        _ledger.add(
          LedgerEntry(
            id: 'LEDGER_${DateTime.now().millisecondsSinceEpoch}',
            rideId: rideId,
            amount: cancellationFee,
            type: LedgerType.cancellationFee,
            method: refundMethod,
            date: DateTime.now(),
            description: 'Cancellation fee (driver arrived)',
            referenceId: rideId,
          ),
        );
      }

      // Add ledger entry for refund
      if (refundAmount > 0) {
        _ledger.add(
          LedgerEntry(
            id: 'LEDGER_${DateTime.now().millisecondsSinceEpoch + 1}',
            rideId: rideId,
            amount: refundAmount,
            type: LedgerType.refund,
            method: refundMethod,
            date: DateTime.now(),
            description: 'Refund after cancellation',
            referenceId: rideId,
          ),
        );
      }

      // Actually process the refund through WalletProvider
      bool? refunded;
      if (refundAmount > 0 && idempotencyKey != null) {
        refunded = await _walletProvider?.refundWallet(
          amount: refundAmount,
          description: 'Refund after cancellation',
          rideId: rideId,
          idempotencyKey: idempotencyKey,
        );
        if (refunded == false) {
          // Refund failed - don't mark as processed so retry can work
          _processedCancellationIds.remove(idempotencyKey);
        }
      }

      if (idempotencyKey != null) {
        if (refundAmount > 0 && refunded != true) {
          // Refund failed - don't mark as processed so retry can work
        } else {
          _processedCancellationIds.add(idempotencyKey);
        }
      }

      notifyListeners();
      return refundAmount;
    } catch (e) {
      setError('Failed to cancel ride: $e');
      rethrow;
    } finally {
      _isCancelling = false;
      notifyListeners();
    }
  }

  /// Processes a refund to the wallet.
  Future<void> processRefund({
    required double amount,
    required PaymentMethod method,
    required String description,
    String? idempotencyKey,
  }) async {
    if (!_isValidAmount(amount)) return;
    if (idempotencyKey != null &&
        _processedCancellationIds.contains(idempotencyKey)) {
      return; // Idempotent: already processed
    }

    _isCancelling = true;
    notifyListeners();

    try {
      _ledger.add(
        LedgerEntry(
          id: 'LEDGER_${DateTime.now().millisecondsSinceEpoch}',
          rideId: _currentRide?.id ?? '',
          amount: amount,
          type: LedgerType.refund,
          method: method,
          date: DateTime.now(),
          description: description,
        ),
      );
      notifyListeners();

      if (idempotencyKey != null) {
        _processedCancellationIds.add(idempotencyKey);
      }
    } catch (e) {
      setError('Refund failed: $e');
    } finally {
      _isCancelling = false;
      notifyListeners();
    }
  }

  void cancelRide() {
    if (_currentRide != null) {
      final cancellationFee = calculateCancellationFee(_driverArrived);
      _currentRide = _currentRide!.copyWith(
        status: RideStatus.cancelled,
        timestamps:
            _currentRide!.timestamps.copyWith(cancelledAt: DateTime.now()),
        fare: _currentRide!.fare.copyWith(cancellationFee: cancellationFee),
      );
      _rideHistory.insert(0, _currentRide!);
      _currentRide = null;
      _rideOtpVerified = false;
      _appliedPromoCode = null;
      _distanceKm = 0.0;
      _pickupDistanceKm = 0.0;
      _waitingMinutes = 0;
      _driverArrived = false;
      notifyListeners();
    }
  }

  void clearCurrentRide() {
    _currentRide = null;
    _rideOtpVerified = false;
    _appliedPromoCode = null;
    _fareQuote = null;
    _dispatchCandidate = null;
    _parcelWeightKg = null;
    _parcelLengthCm = null;
    _parcelWidthCm = null;
    _parcelHeightCm = null;
    _parcelTier = null;
    _distanceKm = 0.0;
    _pickupDistanceKm = 0.0;
    _waitingMinutes = 0;
    _driverArrived = false;
    notifyListeners();
  }

  Future<void> ensureRecentPlacesLoaded() async {
    if (_recentPlacesLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_recentPlacesKey) ?? [];
      _recentPlaces
        ..clear()
        ..addAll(raw.map(_parsePlaceJson));
    } catch (_) {
      // In-memory fallback if storage is unavailable.
    }
    _recentPlacesLoaded = true;
  }

  static Map<String, dynamic> _parsePlaceJson(String json) {
    final parts = json.split('||');
    return {
      'label': parts.isNotEmpty ? parts[0] : '',
      'address': parts.length > 1 ? parts[1] : '',
      'latitude': parts.length > 2 ? double.tryParse(parts[2]) ?? 0.0 : 0.0,
      'longitude': parts.length > 3 ? double.tryParse(parts[3]) ?? 0.0 : 0.0,
    };
  }

  static String _serializePlace(Map<String, dynamic> place) {
    return '${place['label'] ?? ''}||${place['address'] ?? ''}||${place['latitude'] ?? 0.0}||${place['longitude'] ?? 0.0}';
  }

  Future<void> addRecentPlace(Map<String, dynamic> place) async {
    await ensureRecentPlacesLoaded();
    _recentPlaces.removeWhere((p) => p['label'] == place['label']);
    _recentPlaces.insert(0, place);
    if (_recentPlaces.length > _maxRecentPlaces) {
      _recentPlaces.removeLast();
    }
    await _persistRecentPlaces();
    notifyListeners();
  }

  Future<void> _persistRecentPlaces() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _recentPlacesKey,
        _recentPlaces.map(_serializePlace).toList(),
      );
    } catch (_) {
      // In-memory fallback if storage is unavailable.
    }
  }

  Future<void> clearRecentPlaces() async {
    await ensureRecentPlacesLoaded();
    _recentPlaces.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_recentPlacesKey);
    } catch (_) {
      // In-memory fallback if storage is unavailable.
    }
    notifyListeners();
  }

  void clearLocationState() {
    _pickupLocation = null;
    _dropLocation = null;
    _waypoints = [];
    _parcelWeightKg = null;
    _parcelLengthCm = null;
    _parcelWidthCm = null;
    _parcelHeightCm = null;
    _parcelTier = null;
    _distanceKm = 0.0;
    clearFareQuote();
    clearDispatchCandidate();
    setError(null);
    notifyListeners();
  }

  // ---- Driver dispatch / lifecycle methods ----

  void setDriverStatus(DriverStatus status) {
    _driverStatus = status;
    notifyListeners();
  }

  Future<void> acceptDispatch() async {
    // Idempotent guard: cannot accept if already processing or not in incoming state.
    if (!canMutateDispatch || _driverStatus != DriverStatus.incoming) return;

    _setProcessing(true);
    _isAccepting = true;
    notifyListeners();

    try {
      if (_currentDispatchCandidate == null) {
        setError('No dispatch candidate available');
        return;
      }

      final candidate = _currentDispatchCandidate!;

      // Build the ride first, then transition state atomically.
      _currentRide = Ride(
        id: 'RIDE_${DateTime.now().millisecondsSinceEpoch}',
        passengerId: 'dispatch_passenger',
        status: RideStatus.accepted,
        type: RideType.car,
        pickupLocation: Location(
          latitude: candidate.pickupLocation.latitude,
          longitude: candidate.pickupLocation.longitude,
        ),
        dropLocation: Location(
          latitude: candidate.dropLocation.latitude,
          longitude: candidate.dropLocation.longitude,
        ),
        fare: FareBreakdown(
          baseFare: candidate.distanceKm * 15,
          distanceFare: candidate.distanceKm * 15,
          total: candidate.distanceKm * 15,
        ),
        payment: PaymentInfo(method: PaymentMethod.cash),
        timestamps: RideTimestamps(requestedAt: DateTime.now()),
      );

      // Transition incoming -> active only after ride is built.
      _driverStatus = DriverStatus.active;
      _isAccepting = false;
      notifyListeners();

      // Simulate trip start after acceptance.
      await Future.delayed(const Duration(seconds: 1));
      if (!canMutateDispatch) return;
      notifyListeners();
    } catch (e) {
      setError('Failed to accept dispatch: $e');
      // Roll back to online on failure so driver can receive new dispatches.
      _driverStatus = DriverStatus.online;
      _isAccepting = false;
      notifyListeners();
    } finally {
      _isAccepting = false;
      _setProcessing(false);
    }
  }

  Future<void> rejectDispatch() async {
    if (!canMutateDispatch || _driverStatus != DriverStatus.incoming) return;

    _setProcessing(true);
    _isAccepting = true;
    notifyListeners();

    try {
      _driverStatus = DriverStatus.online;
      _currentDispatchCandidate = null;
      notifyListeners();
    } catch (e) {
      setError('Failed to reject dispatch: $e');
    } finally {
      _isAccepting = false;
      _setProcessing(false);
    }
  }

  Future<void> completeHandoff() async {
    if (!canMutateDispatch || _driverStatus != DriverStatus.active) return;

    _setProcessing(true);
    _isCompletingHandoff = true;
    notifyListeners();

    try {
      await Future.delayed(const Duration(seconds: 1));
      // Transition active -> completed (handoff done, ready for next dispatch).
      // When chained from dropoff, pickup ETA and handoff status remain
      // consistent because the candidate is cleared only after state settles.
      _driverStatus = DriverStatus.completed;
      _currentDispatchCandidate = null;
      notifyListeners();
    } catch (e) {
      setError('Failed to complete handoff: $e');
    } finally {
      _isCompletingHandoff = false;
      _setProcessing(false);
    }
  }

  Future<void> completeTrip() async {
    if (!canMutateDispatch || _driverStatus != DriverStatus.active) return;

    _setProcessing(true);
    _isCompletingTrip = true;
    notifyListeners();

    try {
      await Future.delayed(const Duration(seconds: 1));
      _driverStatus = DriverStatus.completed;
      _currentDispatchCandidate = null;
      if (_currentRide != null) {
        _currentRide = _currentRide!.copyWith(status: RideStatus.completed);
        _rideHistory.insert(0, _currentRide!);
      }
      notifyListeners();
    } catch (e) {
      setError('Failed to complete trip: $e');
    } finally {
      _isCompletingTrip = false;
      _setProcessing(false);
    }
  }

  Future<void> cancelTrip() async {
    if (!canMutateDispatch ||
        (_driverStatus != DriverStatus.active &&
            _driverStatus != DriverStatus.incoming)) {
      return;
    }

    _setProcessing(true);

    try {
      _driverStatus = DriverStatus.cancelled;
      _currentDispatchCandidate = null;
      if (_currentRide != null) {
        _currentRide = _currentRide!.copyWith(status: RideStatus.cancelled);
      }
      notifyListeners();
    } catch (e) {
      setError('Failed to cancel trip: $e');
    } finally {
      _setProcessing(false);
    }
  }

  RideType _getRideType(String vehicleType) {
    switch (vehicleType) {
      case 'Bike':
        return RideType.bike;
      case 'Mini':
        return RideType.car;
      case 'Economy':
        return RideType.car;
      case 'Comfort':
        return RideType.premium;
      case 'Auto':
        return RideType.rickshaw;
      case 'XL':
        return RideType.carpool;
      default:
        return RideType.bike;
    }
  }
}

class FareRule {
  final int base;
  final int perKm;
  final int minimum;

  FareRule({required this.base, required this.perKm, required this.minimum});
}

class DriverInfo {
  final String name;
  final String vehicle;
  final String plate;
  final double rating;
  final int totalRides;
  final String type;
  final bool isWomenOnly;
  final double averageRating;
  final List<double> ratings;
  final String status;
  final DateTime? suspendedUntil;

  DriverInfo({
    required this.name,
    required this.vehicle,
    required this.plate,
    required this.rating,
    required this.totalRides,
    required this.type,
    this.isWomenOnly = false,
    this.averageRating = 5.0,
    this.ratings = const [],
    this.status = 'Active',
    this.suspendedUntil,
  });

  DriverInfo copyWith({
    String? name,
    String? vehicle,
    String? plate,
    double? rating,
    int? totalRides,
    String? type,
    bool? isWomenOnly,
    double? averageRating,
    List<double>? ratings,
    String? status,
    DateTime? suspendedUntil,
  }) {
    return DriverInfo(
      name: name ?? this.name,
      vehicle: vehicle ?? this.vehicle,
      plate: plate ?? this.plate,
      rating: rating ?? this.rating,
      totalRides: totalRides ?? this.totalRides,
      type: type ?? this.type,
      isWomenOnly: isWomenOnly ?? this.isWomenOnly,
      averageRating: averageRating ?? this.averageRating,
      ratings: ratings ?? this.ratings,
      status: status ?? this.status,
      suspendedUntil: suspendedUntil ?? this.suspendedUntil,
    );
  }

  DriverInfo addRating(double newRating) {
    final updatedRatings = List<double>.from(ratings)..add(newRating);
    final newAverage =
        updatedRatings.reduce((a, b) => a + b) / updatedRatings.length;

    String newStatus = 'Active';
    DateTime? newSuspendedUntil;

    if (newAverage < 3.5) {
      newStatus = 'Suspended';
      newSuspendedUntil = DateTime.now().add(Duration(days: 1));
    } else if (newAverage < 4.0) {
      newStatus = 'Warning';
    }

    return copyWith(
      ratings: updatedRatings,
      averageRating: newAverage,
      status: newStatus,
      suspendedUntil: newSuspendedUntil,
    );
  }

  bool get isSuspended {
    if (status != 'Suspended') return false;
    if (suspendedUntil == null) return false;
    return DateTime.now().isBefore(suspendedUntil!);
  }

  bool get isAvailableForAssignment {
    if (isWomenOnly) return false;
    if (isSuspended) return false;
    return true;
  }
}

class PromoRule {
  final int percent;
  final int flat;
  final int maxDiscount;
  final int minFare;
  final String description;

  PromoRule({
    this.percent = 0,
    this.flat = 0,
    this.maxDiscount = 0,
    this.minFare = 0,
    required this.description,
  });
}

enum DriverStatus {
  offline,
  online,
  incoming,
  active,
  completed,
  cancelled,
}

/// Rule for a parcel tier: maximum weight and dimension.
class ParcelTierRule {
  final double maxWeightKg;
  final double maxDimensionCm;

  const ParcelTierRule(
      {required this.maxWeightKg, required this.maxDimensionCm});
}
