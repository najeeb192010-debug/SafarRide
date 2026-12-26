class Ride {
  final String id;
  final String passengerId;
  final String? driverId;
  final RideStatus status;
  final RideType type;
  final Location pickupLocation;
  final Location dropLocation;
  final List<Location>? waypoints;
  final FareBreakdown fare;
  final PaymentInfo payment;
  final RideTimestamps timestamps;
  final RideRating? rating;
  final String? cancellationReason;
  final String? cancellationBy;
  final Map<String, dynamic>? metadata;

  Ride({
    required this.id,
    required this.passengerId,
    this.driverId,
    this.status = RideStatus.requested,
    required this.type,
    required this.pickupLocation,
    required this.dropLocation,
    this.waypoints,
    required this.fare,
    required this.payment,
    required this.timestamps,
    this.rating,
    this.cancellationReason,
    this.cancellationBy,
    this.metadata,
  });

  factory Ride.fromJson(Map<String, dynamic> json) {
    return Ride(
      id: json['id'] ?? '',
      passengerId: json['passengerId'] ?? '',
      driverId: json['driverId'],
      status: RideStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => RideStatus.requested,
      ),
      type: RideType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => RideType.bike,
      ),
      pickupLocation: Location.fromJson(json['pickupLocation'] ?? {}),
      dropLocation: Location.fromJson(json['dropLocation'] ?? {}),
      waypoints: (json['waypoints'] as List?)
          ?.map((e) => Location.fromJson(e))
          .toList(),
      fare: FareBreakdown.fromJson(json['fare'] ?? {}),
      payment: PaymentInfo.fromJson(json['payment'] ?? {}),
      timestamps: RideTimestamps.fromJson(json['timestamps'] ?? {}),
      rating:
          json['rating'] != null ? RideRating.fromJson(json['rating']) : null,
      cancellationReason: json['cancellationReason'],
      cancellationBy: json['cancellationBy'],
      metadata: json['metadata'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'passengerId': passengerId,
      'driverId': driverId,
      'status': status.name,
      'type': type.name,
      'pickupLocation': pickupLocation.toJson(),
      'dropLocation': dropLocation.toJson(),
      'waypoints': waypoints?.map((e) => e.toJson()).toList(),
      'fare': fare.toJson(),
      'payment': payment.toJson(),
      'timestamps': timestamps.toJson(),
      'rating': rating?.toJson(),
      'cancellationReason': cancellationReason,
      'cancellationBy': cancellationBy,
      'metadata': metadata,
    };
  }

  Ride copyWith({
    String? id,
    String? passengerId,
    String? driverId,
    RideStatus? status,
    RideType? type,
    Location? pickupLocation,
    Location? dropLocation,
    List<Location>? waypoints,
    FareBreakdown? fare,
    PaymentInfo? payment,
    RideTimestamps? timestamps,
    RideRating? rating,
    String? cancellationReason,
    String? cancellationBy,
    Map<String, dynamic>? metadata,
  }) {
    return Ride(
      id: id ?? this.id,
      passengerId: passengerId ?? this.passengerId,
      driverId: driverId ?? this.driverId,
      status: status ?? this.status,
      type: type ?? this.type,
      pickupLocation: pickupLocation ?? this.pickupLocation,
      dropLocation: dropLocation ?? this.dropLocation,
      waypoints: waypoints ?? this.waypoints,
      fare: fare ?? this.fare,
      payment: payment ?? this.payment,
      timestamps: timestamps ?? this.timestamps,
      rating: rating ?? this.rating,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      cancellationBy: cancellationBy ?? this.cancellationBy,
      metadata: metadata ?? this.metadata,
    );
  }

  bool get isActive => [
        RideStatus.requested,
        RideStatus.searching,
        RideStatus.accepted,
        RideStatus.driverArriving,
        RideStatus.driverArrived,
        RideStatus.inProgress,
      ].contains(status);

  bool get isCompleted => status == RideStatus.completed;
  bool get isCancelled => status == RideStatus.cancelled;
}

enum RideStatus {
  requested,
  searching,
  accepted,
  driverArriving,
  driverArrived,
  inProgress,
  completed,
  cancelled,
  disputed,
}

enum RideType {
  bike,
  car,
  rickshaw,
  carpool,
  premium,
}

class FareBreakdown {
  final double baseFare;
  final double distanceFare;
  final double promoDiscount;
  final double passengerDiscount;
  final double passengerPay;
  final double driverBonus;
  final double driverEarning;
  final double companyEarning;
  final double total;
  final String currency;
  final double pickupCharge;
  final double waitingCharge;
  final double tollCharge;
  final double nightSurcharge;
  final double cancellationFee;
  final double paidKm;
  final double rushHourBonus;
  double get surgeAmount => rushHourBonus;

  FareBreakdown({
    this.baseFare = 0,
    this.distanceFare = 0,
    this.promoDiscount = 0,
    this.passengerDiscount = 0,
    this.passengerPay = 0,
    this.driverBonus = 0,
    this.driverEarning = 0,
    this.companyEarning = 0,
    required this.total,
    this.currency = 'PKR',
    this.pickupCharge = 0.0,
    this.waitingCharge = 0.0,
    this.tollCharge = 0.0,
    this.nightSurcharge = 0.0,
    this.cancellationFee = 0.0,
    this.paidKm = 0.0,
    this.rushHourBonus = 0.0,
  });

  factory FareBreakdown.fromJson(Map<String, dynamic> json) {
    return FareBreakdown(
      baseFare: (json['baseFare'] ?? 0).toDouble(),
      distanceFare: (json['distanceFare'] ?? 0).toDouble(),
      promoDiscount: (json['promoDiscount'] ?? 0).toDouble(),
      passengerDiscount: (json['passengerDiscount'] ?? 0).toDouble(),
      passengerPay: (json['passengerPay'] ?? 0).toDouble(),
      driverBonus: (json['driverBonus'] ?? 0).toDouble(),
      driverEarning: (json['driverEarning'] ?? 0).toDouble(),
      companyEarning: (json['companyEarning'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'PKR',
      pickupCharge: (json['pickupCharge'] ?? 0).toDouble(),
      waitingCharge: (json['waitingCharge'] ?? 0).toDouble(),
      tollCharge: (json['tollCharge'] ?? 0).toDouble(),
      nightSurcharge: (json['nightSurcharge'] ?? 0).toDouble(),
      cancellationFee: (json['cancellationFee'] ?? 0).toDouble(),
      paidKm: (json['paidKm'] ?? 0).toDouble(),
      rushHourBonus: (json['rushHourBonus'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'baseFare': baseFare,
      'distanceFare': distanceFare,
      'promoDiscount': promoDiscount,
      'passengerDiscount': passengerDiscount,
      'passengerPay': passengerPay,
      'driverBonus': driverBonus,
      'driverEarning': driverEarning,
      'companyEarning': companyEarning,
      'total': total,
      'currency': currency,
      'pickupCharge': pickupCharge,
      'waitingCharge': waitingCharge,
      'nightSurcharge': nightSurcharge,
      'cancellationFee': cancellationFee,
      'paidKm': paidKm,
      'rushHourBonus': rushHourBonus,
    };
  }

  FareBreakdown copyWith({
    double? baseFare,
    double? distanceFare,
    double? promoDiscount,
    double? passengerDiscount,
    double? passengerPay,
    double? driverBonus,
    double? driverEarning,
    double? companyEarning,
    double? total,
    String? currency,
    double? pickupCharge,
    double? waitingCharge,
    double? nightSurcharge,
    double? cancellationFee,
    double? paidKm,
    double? rushHourBonus,
  }) {
    return FareBreakdown(
      baseFare: baseFare ?? this.baseFare,
      distanceFare: distanceFare ?? this.distanceFare,
      promoDiscount: promoDiscount ?? this.promoDiscount,
      passengerDiscount: passengerDiscount ?? this.passengerDiscount,
      passengerPay: passengerPay ?? this.passengerPay,
      driverBonus: driverBonus ?? this.driverBonus,
      driverEarning: driverEarning ?? this.driverEarning,
      companyEarning: companyEarning ?? this.companyEarning,
      total: total ?? this.total,
      currency: currency ?? this.currency,
      pickupCharge: pickupCharge ?? this.pickupCharge,
      waitingCharge: waitingCharge ?? this.waitingCharge,
      nightSurcharge: nightSurcharge ?? this.nightSurcharge,
      cancellationFee: cancellationFee ?? this.cancellationFee,
      paidKm: paidKm ?? this.paidKm,
      rushHourBonus: rushHourBonus ?? this.rushHourBonus,
    );
  }

  double get subtotal =>
      baseFare + pickupCharge + waitingCharge + nightSurcharge + rushHourBonus;
}

class PaymentInfo {
  final PaymentMethod method;
  final PaymentStatus status;
  final String? transactionId;
  final String? paymentGatewayRef;
  final double amountPaid;
  final DateTime? paidAt;
  final Map<String, dynamic>? gatewayResponse;

  PaymentInfo({
    this.method = PaymentMethod.cash,
    this.status = PaymentStatus.pending,
    this.transactionId,
    this.paymentGatewayRef,
    this.amountPaid = 0,
    this.paidAt,
    this.gatewayResponse,
  });

  factory PaymentInfo.fromJson(Map<String, dynamic> json) {
    return PaymentInfo(
      method: PaymentMethod.values.firstWhere(
        (e) => e.name == json['method'],
        orElse: () => PaymentMethod.cash,
      ),
      status: PaymentStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => PaymentStatus.pending,
      ),
      transactionId: json['transactionId'],
      paymentGatewayRef: json['paymentGatewayRef'],
      amountPaid: (json['amountPaid'] ?? 0).toDouble(),
      paidAt: DateTime.tryParse(json['paidAt'] ?? ''),
      gatewayResponse: json['gatewayResponse'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'method': method.name,
      'status': status.name,
      'transactionId': transactionId,
      'paymentGatewayRef': paymentGatewayRef,
      'amountPaid': amountPaid,
      'paidAt': paidAt?.toIso8601String(),
      'gatewayResponse': gatewayResponse,
    };
  }
}

enum PaymentMethod {
  cash,
  wallet,
  card,
  upi,
  bankTransfer,
  easypaisa,
  jazzcash,
}

enum PaymentStatus {
  pending,
  processing,
  completed,
  failed,
  refunded,
  partiallyRefunded,
}

class RideTimestamps {
  final DateTime requestedAt;
  final DateTime? acceptedAt;
  final DateTime? driverArrivingAt;
  final DateTime? driverArrivedAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;

  RideTimestamps({
    required this.requestedAt,
    this.acceptedAt,
    this.driverArrivingAt,
    this.driverArrivedAt,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
  });

  RideTimestamps copyWith({
    DateTime? requestedAt,
    DateTime? acceptedAt,
    DateTime? driverArrivingAt,
    DateTime? driverArrivedAt,
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? cancelledAt,
  }) {
    return RideTimestamps(
      requestedAt: requestedAt ?? this.requestedAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      driverArrivingAt: driverArrivingAt ?? this.driverArrivingAt,
      driverArrivedAt: driverArrivedAt ?? this.driverArrivedAt,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      cancelledAt: cancelledAt ?? this.cancelledAt,
    );
  }

  factory RideTimestamps.fromJson(Map<String, dynamic> json) {
    return RideTimestamps(
      requestedAt:
          DateTime.tryParse(json['requestedAt'] ?? '') ?? DateTime.now(),
      acceptedAt: DateTime.tryParse(json['acceptedAt'] ?? ''),
      driverArrivingAt: DateTime.tryParse(json['driverArrivingAt'] ?? ''),
      driverArrivedAt: DateTime.tryParse(json['driverArrivedAt'] ?? ''),
      startedAt: DateTime.tryParse(json['startedAt'] ?? ''),
      completedAt: DateTime.tryParse(json['completedAt'] ?? ''),
      cancelledAt: DateTime.tryParse(json['cancelledAt'] ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'requestedAt': requestedAt.toIso8601String(),
      'acceptedAt': acceptedAt?.toIso8601String(),
      'driverArrivingAt': driverArrivingAt?.toIso8601String(),
      'driverArrivedAt': driverArrivedAt?.toIso8601String(),
      'startedAt': startedAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'cancelledAt': cancelledAt?.toIso8601String(),
    };
  }

  Duration? get tripDuration {
    if (startedAt != null && completedAt != null) {
      return completedAt!.difference(startedAt!);
    }
    return null;
  }

  Duration? get waitTime {
    if (acceptedAt != null && startedAt != null) {
      return startedAt!.difference(acceptedAt!);
    }
    return null;
  }
}

class RideRating {
  final double driverRating;
  final double passengerRating;
  final String? driverFeedback;
  final String? passengerFeedback;
  final List<String>? driverTags;
  final List<String>? passengerTags;
  final DateTime? ratedAt;

  RideRating({
    required this.driverRating,
    required this.passengerRating,
    this.driverFeedback,
    this.passengerFeedback,
    this.driverTags,
    this.passengerTags,
    this.ratedAt,
  });

  factory RideRating.fromJson(Map<String, dynamic> json) {
    return RideRating(
      driverRating: (json['driverRating'] ?? 0).toDouble(),
      passengerRating: (json['passengerRating'] ?? 0).toDouble(),
      driverFeedback: json['driverFeedback'],
      passengerFeedback: json['passengerFeedback'],
      driverTags: List<String>.from(json['driverTags'] ?? []),
      passengerTags: List<String>.from(json['passengerTags'] ?? []),
      ratedAt: DateTime.tryParse(json['ratedAt'] ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'driverRating': driverRating,
      'passengerRating': passengerRating,
      'driverFeedback': driverFeedback,
      'passengerFeedback': passengerFeedback,
      'driverTags': driverTags,
      'passengerTags': passengerTags,
      'ratedAt': ratedAt?.toIso8601String(),
    };
  }
}

class Location {
  final double latitude;
  final double longitude;
  final String? address;
  final String? name;

  Location({
    required this.latitude,
    required this.longitude,
    this.address,
    this.name,
  });

  factory Location.fromJson(Map<String, dynamic> json) {
    return Location(
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      address: json['address'],
      name: json['name'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'name': name,
    };
  }
}

/// A locked fare snapshot taken at trip confirmation.
/// Once locked, post-confirmation promo edits cannot mutate these totals.
class FareLock {
  final String lockId;
  final String rideId;
  final double baseFare;
  final double distanceFare;
  final double timeFare;
  final double demandMultiplier;
  final double promoDiscount;
  final double subtotal;
  final double total;
  final String currency;
  final String vehicleTier;
  final bool isLocked;
  final DateTime lockedAt;

  FareLock({
    required this.lockId,
    required this.rideId,
    required this.baseFare,
    required this.distanceFare,
    required this.timeFare,
    required this.demandMultiplier,
    required this.promoDiscount,
    required this.subtotal,
    required this.total,
    this.currency = 'PKR',
    this.vehicleTier = 'Bike',
    this.isLocked = true,
    required this.lockedAt,
  });

  factory FareLock.fromJson(Map<String, dynamic> json) {
    return FareLock(
      lockId: json['lockId'] ?? '',
      rideId: json['rideId'] ?? '',
      baseFare: (json['baseFare'] ?? 0).toDouble(),
      distanceFare: (json['distanceFare'] ?? 0).toDouble(),
      timeFare: (json['timeFare'] ?? 0).toDouble(),
      demandMultiplier: (json['demandMultiplier'] ?? 1.0).toDouble(),
      promoDiscount: (json['promoDiscount'] ?? 0).toDouble(),
      subtotal: (json['subtotal'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'PKR',
      vehicleTier: json['vehicleTier'] ?? 'Bike',
      isLocked: json['isLocked'] ?? true,
      lockedAt: DateTime.tryParse(json['lockedAt'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'lockId': lockId,
      'rideId': rideId,
      'baseFare': baseFare,
      'distanceFare': distanceFare,
      'timeFare': timeFare,
      'demandMultiplier': demandMultiplier,
      'promoDiscount': promoDiscount,
      'subtotal': subtotal,
      'total': total,
      'currency': currency,
      'vehicleTier': vehicleTier,
      'isLocked': isLocked,
      'lockedAt': lockedAt.toIso8601String(),
    };
  }

  FareLock copyWith({
    String? lockId,
    String? rideId,
    double? baseFare,
    double? distanceFare,
    double? timeFare,
    double? demandMultiplier,
    double? promoDiscount,
    double? subtotal,
    double? total,
    String? currency,
    String? vehicleTier,
    bool? isLocked,
    DateTime? lockedAt,
  }) {
    return FareLock(
      lockId: lockId ?? this.lockId,
      rideId: rideId ?? this.rideId,
      baseFare: baseFare ?? this.baseFare,
      distanceFare: distanceFare ?? this.distanceFare,
      timeFare: timeFare ?? this.timeFare,
      demandMultiplier: demandMultiplier ?? this.demandMultiplier,
      promoDiscount: promoDiscount ?? this.promoDiscount,
      subtotal: subtotal ?? this.subtotal,
      total: total ?? this.total,
      currency: currency ?? this.currency,
      vehicleTier: vehicleTier ?? this.vehicleTier,
      isLocked: isLocked ?? this.isLocked,
      lockedAt: lockedAt ?? this.lockedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FareLock &&
        other.lockId == lockId &&
        other.rideId == rideId &&
        other.baseFare == baseFare &&
        other.distanceFare == distanceFare &&
        other.timeFare == timeFare &&
        other.demandMultiplier == demandMultiplier &&
        other.promoDiscount == promoDiscount &&
        other.subtotal == subtotal &&
        other.total == total &&
        other.currency == currency &&
        other.vehicleTier == vehicleTier &&
        other.isLocked == isLocked &&
        other.lockedAt == lockedAt;
  }

  @override
  int get hashCode {
    return lockId.hashCode ^
        rideId.hashCode ^
        baseFare.hashCode ^
        distanceFare.hashCode ^
        timeFare.hashCode ^
        demandMultiplier.hashCode ^
        promoDiscount.hashCode ^
        subtotal.hashCode ^
        total.hashCode ^
        currency.hashCode ^
        vehicleTier.hashCode ^
        isLocked.hashCode ^
        lockedAt.hashCode;
  }

  /// Reconciles a FareLock to guarantee no negative or NaN amounts.
  /// Returns a new FareLock with all amounts clamped to >= 0.
  FareLock reconcile() {
    final safeBase = baseFare.isNaN || baseFare < 0 ? 0.0 : baseFare;
    final safeDistance =
        distanceFare.isNaN || distanceFare < 0 ? 0.0 : distanceFare;
    final safeTime = timeFare.isNaN || timeFare < 0 ? 0.0 : timeFare;
    final safeDemand = demandMultiplier.isNaN || demandMultiplier < 1.0
        ? 1.0
        : demandMultiplier;
    final safePromo =
        promoDiscount.isNaN || promoDiscount < 0 ? 0.0 : promoDiscount;
    final safeSubtotal = subtotal.isNaN || subtotal < 0 ? 0.0 : subtotal;
    final safeTotal = total.isNaN || total < 0 ? 0.0 : total;

    return FareLock(
      lockId: lockId,
      rideId: rideId,
      baseFare: safeBase,
      distanceFare: safeDistance,
      timeFare: safeTime,
      demandMultiplier: safeDemand,
      promoDiscount: safePromo.clamp(0.0, safeSubtotal),
      subtotal: safeSubtotal,
      total: safeTotal.clamp(0.0, double.infinity),
      currency: currency,
      vehicleTier: vehicleTier,
      isLocked: isLocked,
      lockedAt: lockedAt,
    );
  }
}

/// A ledger entry for cancellation/refund tracking.
class LedgerEntry {
  final String id;
  final String rideId;
  final double amount;
  final LedgerType type;
  final PaymentMethod method;
  final DateTime date;
  final String description;
  final String? referenceId;

  LedgerEntry({
    required this.id,
    required this.rideId,
    required this.amount,
    required this.type,
    required this.method,
    required this.date,
    required this.description,
    this.referenceId,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    return LedgerEntry(
      id: json['id'] ?? '',
      rideId: json['rideId'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      type: LedgerType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => LedgerType.refund,
      ),
      method: PaymentMethod.values.firstWhere(
        (e) => e.name == json['method'],
        orElse: () => PaymentMethod.cash,
      ),
      date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      description: json['description'] ?? '',
      referenceId: json['referenceId'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'rideId': rideId,
      'amount': amount,
      'type': type.name,
      'method': method.name,
      'date': date.toIso8601String(),
      'description': description,
      'referenceId': referenceId,
    };
  }

  LedgerEntry copyWith({
    String? id,
    String? rideId,
    double? amount,
    LedgerType? type,
    PaymentMethod? method,
    DateTime? date,
    String? description,
    String? referenceId,
  }) {
    return LedgerEntry(
      id: id ?? this.id,
      rideId: rideId ?? this.rideId,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      method: method ?? this.method,
      date: date ?? this.date,
      description: description ?? this.description,
      referenceId: referenceId ?? this.referenceId,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LedgerEntry && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

enum LedgerType {
  refund,
  cancellationFee,
  payment,
  adjustment,
}
