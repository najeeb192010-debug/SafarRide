import 'package:latlong2/latlong.dart';

/// A fare quote breaking down the components of a ride fare.
class FareQuote {
  final String quoteId;
  final double baseFare;
  final double distanceFare;
  final double timeFare;
  final double demandMultiplier;
  final double subtotal;
  final double total;
  final String currency;
  final String? vehicleTier;

  FareQuote({
    required this.quoteId,
    required this.baseFare,
    required this.distanceFare,
    required this.timeFare,
    required this.demandMultiplier,
    required this.subtotal,
    required this.total,
    this.currency = 'PKR',
    this.vehicleTier,
  });

  factory FareQuote.fromJson(Map<String, dynamic> json) {
    return FareQuote(
      quoteId: json['quoteId'] ?? '',
      baseFare: (json['baseFare'] ?? 0).toDouble(),
      distanceFare: (json['distanceFare'] ?? 0).toDouble(),
      timeFare: (json['timeFare'] ?? 0).toDouble(),
      demandMultiplier: (json['demandMultiplier'] ?? 1.0).toDouble(),
      subtotal: (json['subtotal'] ?? 0).toDouble(),
      total: (json['total'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'PKR',
      vehicleTier: json['vehicleTier'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'quoteId': quoteId,
      'baseFare': baseFare,
      'distanceFare': distanceFare,
      'timeFare': timeFare,
      'demandMultiplier': demandMultiplier,
      'subtotal': subtotal,
      'total': total,
      'currency': currency,
      'vehicleTier': vehicleTier,
    };
  }

  FareQuote copyWith({
    String? quoteId,
    double? baseFare,
    double? distanceFare,
    double? timeFare,
    double? demandMultiplier,
    double? subtotal,
    double? total,
    String? currency,
    String? vehicleTier,
  }) {
    return FareQuote(
      quoteId: quoteId ?? this.quoteId,
      baseFare: baseFare ?? this.baseFare,
      distanceFare: distanceFare ?? this.distanceFare,
      timeFare: timeFare ?? this.timeFare,
      demandMultiplier: demandMultiplier ?? this.demandMultiplier,
      subtotal: subtotal ?? this.subtotal,
      total: total ?? this.total,
      currency: currency ?? this.currency,
      vehicleTier: vehicleTier ?? this.vehicleTier,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FareQuote &&
        other.quoteId == quoteId &&
        other.baseFare == baseFare &&
        other.distanceFare == distanceFare &&
        other.timeFare == timeFare &&
        other.demandMultiplier == demandMultiplier &&
        other.subtotal == subtotal &&
        other.total == total &&
        other.currency == currency &&
        other.vehicleTier == vehicleTier;
  }

  @override
  int get hashCode {
    return quoteId.hashCode ^
        baseFare.hashCode ^
        distanceFare.hashCode ^
        timeFare.hashCode ^
        demandMultiplier.hashCode ^
        subtotal.hashCode ^
        total.hashCode ^
        currency.hashCode ^
        vehicleTier.hashCode;
  }
}

/// A candidate for dispatch scoring, representing either an idle rider/driver
/// or a near-completion drop-off chain candidate.
class DispatchCandidate {
  final String id;
  final String type; // 'idle' | 'chain'
  final String courierTier;
  final double weightLimitKg;
  final LatLng currentLocation;
  final LatLng pickupLocation;
  final LatLng dropLocation;
  final double pickupEtaMinutes;
  final double remainingDropoffMinutes;
  final bool isChainedFromDropoff;
  final double distanceKm;
  final double rating;
  final bool isOnline;
  final bool isAvailable;

  DispatchCandidate({
    required this.id,
    required this.type,
    required this.courierTier,
    required this.weightLimitKg,
    required this.currentLocation,
    required this.pickupLocation,
    required this.dropLocation,
    required this.pickupEtaMinutes,
    required this.remainingDropoffMinutes,
    required this.isChainedFromDropoff,
    required this.distanceKm,
    required this.rating,
    required this.isOnline,
    required this.isAvailable,
  });

  factory DispatchCandidate.fromJson(Map<String, dynamic> json) {
    return DispatchCandidate(
      id: json['id'] ?? '',
      type: json['type'] ?? 'idle',
      courierTier: json['courierTier'] ?? 'standard',
      weightLimitKg: (json['weightLimitKg'] ?? 0).toDouble(),
      currentLocation: LatLng(
        (json['currentLocation']?['latitude'] ?? 0).toDouble(),
        (json['currentLocation']?['longitude'] ?? 0).toDouble(),
      ),
      pickupLocation: LatLng(
        (json['pickupLocation']?['latitude'] ?? 0).toDouble(),
        (json['pickupLocation']?['longitude'] ?? 0).toDouble(),
      ),
      dropLocation: LatLng(
        (json['dropLocation']?['latitude'] ?? 0).toDouble(),
        (json['dropLocation']?['longitude'] ?? 0).toDouble(),
      ),
      pickupEtaMinutes: (json['pickupEtaMinutes'] ?? 0).toDouble(),
      remainingDropoffMinutes:
          (json['remainingDropoffMinutes'] ?? 0).toDouble(),
      isChainedFromDropoff: json['isChainedFromDropoff'] ?? false,
      distanceKm: (json['distanceKm'] ?? 0).toDouble(),
      rating: (json['rating'] ?? 0).toDouble(),
      isOnline: json['isOnline'] ?? false,
      isAvailable: json['isAvailable'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'courierTier': courierTier,
      'weightLimitKg': weightLimitKg,
      'currentLocation': {
        'latitude': currentLocation.latitude,
        'longitude': currentLocation.longitude,
      },
      'pickupLocation': {
        'latitude': pickupLocation.latitude,
        'longitude': pickupLocation.longitude,
      },
      'dropLocation': {
        'latitude': dropLocation.latitude,
        'longitude': dropLocation.longitude,
      },
      'pickupEtaMinutes': pickupEtaMinutes,
      'remainingDropoffMinutes': remainingDropoffMinutes,
      'isChainedFromDropoff': isChainedFromDropoff,
      'distanceKm': distanceKm,
      'rating': rating,
      'isOnline': isOnline,
      'isAvailable': isAvailable,
    };
  }

  DispatchCandidate copyWith({
    String? id,
    String? type,
    String? courierTier,
    double? weightLimitKg,
    LatLng? currentLocation,
    LatLng? pickupLocation,
    LatLng? dropLocation,
    double? pickupEtaMinutes,
    double? remainingDropoffMinutes,
    bool? isChainedFromDropoff,
    double? distanceKm,
    double? rating,
    bool? isOnline,
    bool? isAvailable,
  }) {
    return DispatchCandidate(
      id: id ?? this.id,
      type: type ?? this.type,
      courierTier: courierTier ?? this.courierTier,
      weightLimitKg: weightLimitKg ?? this.weightLimitKg,
      currentLocation: currentLocation ?? this.currentLocation,
      pickupLocation: pickupLocation ?? this.pickupLocation,
      dropLocation: dropLocation ?? this.dropLocation,
      pickupEtaMinutes: pickupEtaMinutes ?? this.pickupEtaMinutes,
      remainingDropoffMinutes:
          remainingDropoffMinutes ?? this.remainingDropoffMinutes,
      isChainedFromDropoff: isChainedFromDropoff ?? this.isChainedFromDropoff,
      distanceKm: distanceKm ?? this.distanceKm,
      rating: rating ?? this.rating,
      isOnline: isOnline ?? this.isOnline,
      isAvailable: isAvailable ?? this.isAvailable,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DispatchCandidate &&
        other.id == id &&
        other.type == type &&
        other.courierTier == courierTier &&
        other.weightLimitKg == weightLimitKg &&
        other.currentLocation.latitude == currentLocation.latitude &&
        other.currentLocation.longitude == currentLocation.longitude &&
        other.pickupLocation.latitude == pickupLocation.latitude &&
        other.pickupLocation.longitude == pickupLocation.longitude &&
        other.dropLocation.latitude == dropLocation.latitude &&
        other.dropLocation.longitude == dropLocation.longitude &&
        other.pickupEtaMinutes == pickupEtaMinutes &&
        other.remainingDropoffMinutes == remainingDropoffMinutes &&
        other.isChainedFromDropoff == isChainedFromDropoff &&
        other.distanceKm == distanceKm &&
        other.rating == rating &&
        other.isOnline == isOnline &&
        other.isAvailable == isAvailable;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        type.hashCode ^
        courierTier.hashCode ^
        weightLimitKg.hashCode ^
        currentLocation.latitude.hashCode ^
        currentLocation.longitude.hashCode ^
        pickupLocation.latitude.hashCode ^
        pickupLocation.longitude.hashCode ^
        dropLocation.latitude.hashCode ^
        dropLocation.longitude.hashCode ^
        pickupEtaMinutes.hashCode ^
        remainingDropoffMinutes.hashCode ^
        isChainedFromDropoff.hashCode ^
        distanceKm.hashCode ^
        rating.hashCode ^
        isOnline.hashCode ^
        isAvailable.hashCode;
  }
}

/// Deterministic scoring helper for dispatch decisions.
///
/// Compares idle riders against near-completion drop-off chain candidates
/// using route ETA plus a handoff buffer rather than straight-line distance
/// alone. Lower scores are better.
class DispatchScorer {
  static const double _baseEtaWeight = 1.0;
  static const double _handoffBufferMinutes = 3.0;
  static const double _chainBonus = -2.0;
  static const double _distancePenaltyPerKm = 0.5;
  static const double _ratingBonus = -0.5;

  DispatchScorer._();

  /// Scores a single candidate. Lower is better. Returns null if the candidate
  /// cannot serve the request (offline, unavailable, or weight incompatible).
  static double? score({
    required DispatchCandidate candidate,
    required double requestedWeightKg,
    required String requestedTier,
  }) {
    if (!candidate.isOnline) return null;
    if (!candidate.isAvailable) return null;

    // Courier tier / weight limit compatibility check.
    if (!_isCompatible(
      candidate: candidate,
      requestedWeightKg: requestedWeightKg,
      requestedTier: requestedTier,
    )) {
      return null;
    }

    double score = 0.0;

    // Base ETA to pickup.
    score += candidate.pickupEtaMinutes * _baseEtaWeight;

    // Handoff buffer: chain candidates need extra buffer to complete their
    // current drop-off before starting the new pickup.
    if (candidate.isChainedFromDropoff) {
      score += candidate.remainingDropoffMinutes + _handoffBufferMinutes;
      score += _chainBonus;
    }

    // Distance penalty (route-aware, not straight-line).
    score += candidate.distanceKm * _distancePenaltyPerKm;

    // Rating bonus (higher rated = lower score).
    score -= candidate.rating * _ratingBonus;

    return _round2(score);
  }

  static bool _isCompatible({
    required DispatchCandidate candidate,
    required double requestedWeightKg,
    required String requestedTier,
  }) {
    if (candidate.weightLimitKg < requestedWeightKg) return false;
    if (candidate.courierTier != requestedTier &&
        candidate.courierTier != 'any' &&
        requestedTier != 'any') {
      return false;
    }
    return true;
  }

  /// Ranks a list of candidates by score, returning only viable candidates
  /// sorted ascending (best first).
  static List<ScoredCandidate> rank({
    required List<DispatchCandidate> candidates,
    required double requestedWeightKg,
    required String requestedTier,
  }) {
    final scored = <ScoredCandidate>[];
    for (final c in candidates) {
      final s = score(
        candidate: c,
        requestedWeightKg: requestedWeightKg,
        requestedTier: requestedTier,
      );
      if (s != null) {
        scored.add(ScoredCandidate(candidate: c, score: s));
      }
    }
    scored.sort((a, b) => a.score.compareTo(b.score));
    return scored;
  }

  static double _round2(double v) {
    if (v.isNaN || v.isInfinite) return 0.0;
    return (v * 100).round() / 100;
  }
}

/// A scored dispatch candidate, ready for selection.
class ScoredCandidate {
  final DispatchCandidate candidate;
  final double score;

  ScoredCandidate({
    required this.candidate,
    required this.score,
  });

  @override
  String toString() {
    return 'ScoredCandidate(id: ${candidate.id}, type: ${candidate.type}, score: $score)';
  }
}
