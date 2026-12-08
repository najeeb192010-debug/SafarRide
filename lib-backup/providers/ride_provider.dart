import 'package:flutter/material.dart';
import '../models/ride_model.dart';

class RideProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _error;
  Ride? _currentRide;
  List<Ride> _rideHistory = [];
  String _selectedVehicleType = 'Bike';
  Map<String, dynamic>? _pickupLocation;
  Map<String, dynamic>? _dropLocation;
  String? _appliedPromoCode;
  double _distanceKm = 0.0;
  double _pickupDistanceKm = 0.0;
  int _waitingMinutes = 0;
  DateTime? _rideStartTime;
  bool _driverArrived = false;
  bool _rideOtpVerified = false;
  int _driverIndex = 0;

  static const Map<String, FareRule> _fareRules = {
    'Bike': FareRule(base: 50, perKm: 15, minimum: 220),
    'Mini': FareRule(base: 100, perKm: 30, minimum: 390),
    'Economy': FareRule(base: 120, perKm: 35, minimum: 490),
    'Comfort': FareRule(base: 150, perKm: 45, minimum: 650),
    'Auto': FareRule(base: 70, perKm: 20, minimum: 280),
    'XL': FareRule(base: 200, perKm: 55, minimum: 790),
  };

  static List<DriverInfo> _drivers = [
    DriverInfo(name: 'Ahmed Khan', vehicle: 'Alto', plate: 'LEA-456', rating: 4.8, totalRides: 1200, type: 'Mini'),
    DriverInfo(name: 'Bilal', vehicle: 'Swift', plate: 'KHI-7890', rating: 4.7, totalRides: 950, type: 'Economy'),
    DriverInfo(name: 'Usman', vehicle: 'Corolla', plate: 'KHI-1122', rating: 4.9, totalRides: 1500, type: 'Comfort'),
    DriverInfo(name: 'Fatima', vehicle: 'Corolla', plate: 'KHI-3344', rating: 4.9, totalRides: 800, type: 'Comfort', isWomenOnly: true),
  ];

  static const Map<String, PromoRule> _promoRules = {
    'SAFAR50': PromoRule(percent: 50, maxDiscount: 200, minFare: 300, description: '50% off, Max Rs. 200'),
    'FIRST100': PromoRule(flat: 100, description: 'Rs. 100 off, First ride only'),
    'KARACHI20': PromoRule(percent: 20, maxDiscount: 200, description: '20% off, Karachi only'),
    'WELCOME30': PromoRule(percent: 30, maxDiscount: 150, minFare: 200, description: '30% off, New user'),
  };

  bool get isLoading => _isLoading;
  String? get error => _error;
  Ride? get currentRide => _currentRide;
  List<Ride> get rideHistory => _rideHistory;
  String get selectedVehicleType => _selectedVehicleType;
  Map<String, dynamic>? get pickupLocation => _pickupLocation;
  Map<String, dynamic>? get dropLocation => _dropLocation;
  double get distanceKm => _distanceKm;
  double get pickupDistanceKm => _pickupDistanceKm;
  int get waitingMinutes => _waitingMinutes;
  bool get rideOtpVerified => _rideOtpVerified;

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
    notifyListeners();
  }

  void setPickupLocation(Map<String, dynamic> location) {
    _pickupLocation = location;
    notifyListeners();
  }

  void setDropLocation(Map<String, dynamic> location) {
    _dropLocation = location;
    notifyListeners();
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
    final passengerPay = (fareAfterPromo - passengerDiscount).clamp(0.0, double.infinity);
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

      final fareBreakdown = calculateFareBreakdown(promoCode: _appliedPromoCode);
      final rule = _fareRules[_selectedVehicleType]!;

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
          : _drivers.firstWhere((d) => !d.isWomenOnly && d.isAvailableForAssignment);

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
        _currentRide = _currentRide!.copyWith(status: RideStatus.driverArriving);
        notifyListeners();

        Future.delayed(Duration(seconds: 5), () {
          if (_currentRide == null) return;
          _currentRide = _currentRide!.copyWith(status: RideStatus.driverArrived);
          _driverArrived = true;
          notifyListeners();
        });
      });
    });
  }

  Future<void> verifyRideOtp(String otp) async {
    if (otp == '4567') {
      _rideOtpVerified = true;
      _rideStartTime = DateTime.now();
      if (_currentRide != null) {
        _currentRide = _currentRide!.copyWith(
          status: RideStatus.inProgress,
          timestamps: _currentRide!.timestamps.copyWith(startedAt: DateTime.now()),
        );
      }
      notifyListeners();
    } else {
      setError('Invalid Ride OTP. Please try again.');
    }
  }

  void _completeRide() {
    if (_currentRide != null) {
      _currentRide = _currentRide!.copyWith(
        status: RideStatus.completed,
        timestamps: _currentRide!.timestamps.copyWith(completedAt: DateTime.now()),
      );
      _rideHistory.insert(0, _currentRide!);
      _currentRide = null;
      _rideOtpVerified = false;
      _appliedPromoCode = null;
      _distanceKm = 0.0;
      _pickupDistanceKm = 0.0;
      _waitingMinutes = 0;
      _driverArrived = false;
      _rideStartTime = null;
      notifyListeners();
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
    if (_promoRules.containsKey(code.toUpperCase())) {
      _appliedPromoCode = code.toUpperCase();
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

  void cancelRide() {
    if (_currentRide != null) {
      final cancellationFee = calculateCancellationFee(_driverArrived);
      _currentRide = _currentRide!.copyWith(
        status: RideStatus.cancelled,
        timestamps: _currentRide!.timestamps.copyWith(cancelledAt: DateTime.now()),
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
      _rideStartTime = null;
      notifyListeners();
    }
  }

  void clearCurrentRide() {
    _currentRide = null;
    _rideOtpVerified = false;
    _appliedPromoCode = null;
    _distanceKm = 0.0;
    _pickupDistanceKm = 0.0;
    _waitingMinutes = 0;
    _driverArrived = false;
    _rideStartTime = null;
    notifyListeners();
  }

  RideType _getRideType(String vehicleType) {
    switch (vehicleType) {
      case 'Bike': return RideType.bike;
      case 'Mini': return RideType.car;
      case 'Economy': return RideType.car;
      case 'Comfort': return RideType.premium;
      case 'Auto': return RideType.rickshaw;
      case 'XL': return RideType.carpool;
      default: return RideType.bike;
    }
  }
}

class FareBreakdown {
  final double baseFare;
  final double distanceFare;
  final double promoDiscount;
  final double pickupCharge;
  final double waitingCharge;
  final double nightSurcharge;
  final double cancellationFee;
  final double paidKm;
  final double passengerDiscount;
  final double passengerPay;
  final double driverBonus;
  final double driverEarning;
  final double companyEarning;
  final double total;
  final String currency;
  final double rushHourBonus;

  FareBreakdown({
    required this.baseFare,
    required this.distanceFare,
    this.promoDiscount = 0.0,
    this.pickupCharge = 0.0,
    this.waitingCharge = 0.0,
    this.nightSurcharge = 0.0,
    this.cancellationFee = 0.0,
    this.paidKm = 0.0,
    this.passengerDiscount = 0.0,
    required this.passengerPay,
    required this.driverBonus,
    required this.driverEarning,
    required this.companyEarning,
    required this.total,
    required this.currency,
    this.rushHourBonus = 0.0,
  });

  FareBreakdown copyWith({
    double? baseFare,
    double? distanceFare,
    double? promoDiscount,
    double? pickupCharge,
    double? waitingCharge,
    double? nightSurcharge,
    double? cancellationFee,
    double? paidKm,
    double? passengerDiscount,
    double? passengerPay,
    double? driverBonus,
    double? driverEarning,
    double? companyEarning,
    double? total,
    String? currency,
    double? rushHourBonus,
  }) {
    return FareBreakdown(
      baseFare: baseFare ?? this.baseFare,
      distanceFare: distanceFare ?? this.distanceFare,
      promoDiscount: promoDiscount ?? this.promoDiscount,
      pickupCharge: pickupCharge ?? this.pickupCharge,
      waitingCharge: waitingCharge ?? this.waitingCharge,
      nightSurcharge: nightSurcharge ?? this.nightSurcharge,
      cancellationFee: cancellationFee ?? this.cancellationFee,
      paidKm: paidKm ?? this.paidKm,
      passengerDiscount: passengerDiscount ?? this.passengerDiscount,
      passengerPay: passengerPay ?? this.passengerPay,
      driverBonus: driverBonus ?? this.driverBonus,
      driverEarning: driverEarning ?? this.driverEarning,
      companyEarning: companyEarning ?? this.companyEarning,
      total: total ?? this.total,
      currency: currency ?? this.currency,
      rushHourBonus: rushHourBonus ?? this.rushHourBonus,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'baseFare': baseFare,
      'distanceFare': distanceFare,
      'promoDiscount': promoDiscount,
      'pickupCharge': pickupCharge,
      'waitingCharge': waitingCharge,
      'nightSurcharge': nightSurcharge,
      'cancellationFee': cancellationFee,
      'paidKm': paidKm,
      'passengerDiscount': passengerDiscount,
      'passengerPay': passengerPay,
      'driverBonus': driverBonus,
      'driverEarning': driverEarning,
      'companyEarning': companyEarning,
      'total': total,
      'currency': currency,
      'rushHourBonus': rushHourBonus,
    };
  }

  factory FareBreakdown.fromJson(Map<String, dynamic> json) {
    return FareBreakdown(
      baseFare: (json['baseFare'] ?? 0).toDouble(),
      distanceFare: (json['distanceFare'] ?? 0).toDouble(),
      promoDiscount: (json['promoDiscount'] ?? 0).toDouble(),
      pickupCharge: (json['pickupCharge'] ?? 0).toDouble(),
      waitingCharge: (json['waitingCharge'] ?? 0).toDouble(),
      nightSurcharge: (json['nightSurcharge'] ?? 0).toDouble(),
      cancellationFee: (json['cancellationFee'] ?? 0).toDouble(),
      paidKm: (json['paidKm'] ?? 0).toDouble(),
      passengerDiscount: (json['passengerDiscount'] ?? 0).toDouble(),
      passengerPay: (json['passengerPay'] ?? 0).toDouble(),
      driverBonus: (json['driverBonus'] ?? 0).toDouble(),
      driverEarning: (json['driverEarning'] ?? 0).toDouble(),
      companyEarning: (json['companyEarning'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'PKR',
      rushHourBonus: (json['rushHourBonus'] ?? 0).toDouble(),
    );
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
    final newAverage = updatedRatings.reduce((a, b) => a + b) / updatedRatings.length;
    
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