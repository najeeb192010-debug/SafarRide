import 'package:latlong2/latlong.dart';

class TripQuote {
  final String quoteId;
  final String pickupLabel;
  final String destinationLabel;
  final LatLng pickupLatLng;
  final LatLng destinationLatLng;
  final double distanceKm;
  final double durationMin;
  final String vehicleTier;
  final double surgeMultiplier;
  final double baseFare;
  final double perKmRate;
  final double perMinRate;
  final double bookingFee;
  final double discountAmount;
  final double minimumFare;
  final double subtotalFare;
  final double totalFare;
  final String currency;

  TripQuote({
    required this.quoteId,
    required String pickupLabel,
    required String destinationLabel,
    required this.pickupLatLng,
    required this.destinationLatLng,
    required double distanceKm,
    required double durationMin,
    required String vehicleTier,
    required double surgeMultiplier,
    required double baseFare,
    required double perKmRate,
    required double perMinRate,
    required double bookingFee,
    required double discountAmount,
    required double minimumFare,
    double? subtotalFare,
    double? totalFare,
    required String currency,
  })  :         distanceKm = _sanitizeDistance(distanceKm),
        durationMin = _sanitizeDuration(durationMin),
        pickupLabel = pickupLabel.trim().isEmpty ? 'Pickup' : pickupLabel.trim(),
        destinationLabel = destinationLabel.trim().isEmpty ? 'Destination' : destinationLabel.trim(),
        vehicleTier = vehicleTier.trim().isEmpty ? 'Standard' : vehicleTier.trim(),
        surgeMultiplier = _clampSurge(surgeMultiplier),
        baseFare = _sanitizeMoney(baseFare),
        perKmRate = _sanitizeRate(perKmRate),
        perMinRate = _sanitizeRate(perMinRate),
        bookingFee = _sanitizeMoney(bookingFee),
        discountAmount = _sanitizeMoney(discountAmount),
        minimumFare = _sanitizeMoney(minimumFare),
        currency = currency.trim().isEmpty ? 'PKR' : currency.trim(),
        subtotalFare = subtotalFare ??
            _round2(
              _sanitizeMoney(baseFare) +
                  _sanitizeDistance(distanceKm) * _sanitizeRate(perKmRate) +
                  _sanitizeDuration(durationMin) * _sanitizeRate(perMinRate) +
                  _sanitizeMoney(bookingFee),
            ),
        totalFare = totalFare ??
            _enforceMinimumFare(
              _round2(
                (_sanitizeMoney(baseFare) +
                        _sanitizeDistance(distanceKm) * _sanitizeRate(perKmRate) +
                        _sanitizeDuration(durationMin) * _sanitizeRate(perMinRate) +
                        _sanitizeMoney(bookingFee)) *
                    _clampSurge(surgeMultiplier) -
                    _sanitizeMoney(discountAmount),
              ),
              _sanitizeMoney(minimumFare),
            );

  static double _sanitizeDistance(double v) {
    if (v.isNaN || v.isInfinite || v < 0) return 0.0;
    return _round2(v);
  }

  static double _sanitizeDuration(double v) {
    if (v.isNaN || v.isInfinite || v < 0) return 0.0;
    return _round2(v);
  }

  static double _sanitizeMoney(double v) {
    if (v.isNaN || v.isInfinite || v < 0) return 0.0;
    return _round2(v);
  }

  static double _sanitizeRate(double v) {
    if (v.isNaN || v.isInfinite || v < 0) return 0.0;
    return _round2(v);
  }

  static double _clampSurge(double v) {
    if (v.isNaN || v.isInfinite) return 1.0;
    if (v < 1.0) return 1.0;
    if (v > 3.0) return 3.0;
    return _round2(v);
  }

  static double _round2(double v) {
    if (v.isNaN || v.isInfinite) return 0.0;
    return (v * 100).round() / 100;
  }

  static double _enforceMinimumFare(double total, double minimum) {
    final t = _round2(total);
    final m = _round2(minimum);
    return t < m ? m : t;
  }

  factory TripQuote.fromJson(Map<String, dynamic> json) {
    return TripQuote(
      quoteId: json['quoteId'] ?? '',
      pickupLabel: json['pickupLabel'] ?? '',
      destinationLabel: json['destinationLabel'] ?? '',
      pickupLatLng: LatLng(
        (json['pickupLatLng']?['latitude'] ?? 0.0).toDouble(),
        (json['pickupLatLng']?['longitude'] ?? 0.0).toDouble(),
      ),
      destinationLatLng: LatLng(
        (json['destinationLatLng']?['latitude'] ?? 0.0).toDouble(),
        (json['destinationLatLng']?['longitude'] ?? 0.0).toDouble(),
      ),
      distanceKm: (json['distanceKm'] ?? 0).toDouble(),
      durationMin: (json['durationMin'] ?? 0).toDouble(),
      vehicleTier: json['vehicleTier'] ?? 'Standard',
      surgeMultiplier: (json['surgeMultiplier'] ?? 1.0).toDouble(),
      baseFare: (json['baseFare'] ?? 0).toDouble(),
      perKmRate: (json['perKmRate'] ?? 0).toDouble(),
      perMinRate: (json['perMinRate'] ?? 0).toDouble(),
      bookingFee: (json['bookingFee'] ?? 0).toDouble(),
      discountAmount: (json['discountAmount'] ?? 0).toDouble(),
      minimumFare: (json['minimumFare'] ?? 0).toDouble(),
      subtotalFare: (json['subtotalFare'] ?? 0).toDouble(),
      totalFare: (json['totalFare'] ?? 0).toDouble(),
      currency: json['currency'] ?? 'PKR',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'quoteId': quoteId,
      'pickupLabel': pickupLabel,
      'destinationLabel': destinationLabel,
      'pickupLatLng': {
        'latitude': pickupLatLng.latitude,
        'longitude': pickupLatLng.longitude,
      },
      'destinationLatLng': {
        'latitude': destinationLatLng.latitude,
        'longitude': destinationLatLng.longitude,
      },
      'distanceKm': distanceKm,
      'durationMin': durationMin,
      'vehicleTier': vehicleTier,
      'surgeMultiplier': surgeMultiplier,
      'baseFare': baseFare,
      'perKmRate': perKmRate,
      'perMinRate': perMinRate,
      'bookingFee': bookingFee,
      'discountAmount': discountAmount,
      'minimumFare': minimumFare,
      'subtotalFare': subtotalFare,
      'totalFare': totalFare,
      'currency': currency,
    };
  }

  TripQuote copyWith({
    String? quoteId,
    String? pickupLabel,
    String? destinationLabel,
    LatLng? pickupLatLng,
    LatLng? destinationLatLng,
    double? distanceKm,
    double? durationMin,
    String? vehicleTier,
    double? surgeMultiplier,
    double? baseFare,
    double? perKmRate,
    double? perMinRate,
    double? bookingFee,
    double? discountAmount,
    double? minimumFare,
    double? subtotalFare,
    double? totalFare,
    String? currency,
  }) {
    return TripQuote(
      quoteId: quoteId ?? this.quoteId,
      pickupLabel: pickupLabel ?? this.pickupLabel,
      destinationLabel: destinationLabel ?? this.destinationLabel,
      pickupLatLng: pickupLatLng ?? this.pickupLatLng,
      destinationLatLng: destinationLatLng ?? this.destinationLatLng,
      distanceKm: distanceKm ?? this.distanceKm,
      durationMin: durationMin ?? this.durationMin,
      vehicleTier: vehicleTier ?? this.vehicleTier,
      surgeMultiplier: surgeMultiplier ?? this.surgeMultiplier,
      baseFare: baseFare ?? this.baseFare,
      perKmRate: perKmRate ?? this.perKmRate,
      perMinRate: perMinRate ?? this.perMinRate,
      bookingFee: bookingFee ?? this.bookingFee,
      discountAmount: discountAmount ?? this.discountAmount,
      minimumFare: minimumFare ?? this.minimumFare,
      subtotalFare: subtotalFare ?? this.subtotalFare,
      totalFare: totalFare ?? this.totalFare,
      currency: currency ?? this.currency,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TripQuote &&
        other.quoteId == quoteId &&
        other.pickupLabel == pickupLabel &&
        other.destinationLabel == destinationLabel &&
        other.pickupLatLng.latitude == pickupLatLng.latitude &&
        other.pickupLatLng.longitude == pickupLatLng.longitude &&
        other.destinationLatLng.latitude == destinationLatLng.latitude &&
        other.destinationLatLng.longitude == destinationLatLng.longitude &&
        other.distanceKm == distanceKm &&
        other.durationMin == durationMin &&
        other.vehicleTier == vehicleTier &&
        other.surgeMultiplier == surgeMultiplier &&
        other.baseFare == baseFare &&
        other.perKmRate == perKmRate &&
        other.perMinRate == perMinRate &&
        other.bookingFee == bookingFee &&
        other.discountAmount == discountAmount &&
        other.minimumFare == minimumFare &&
        other.subtotalFare == subtotalFare &&
        other.totalFare == totalFare &&
        other.currency == currency;
  }

  @override
  int get hashCode {
    return quoteId.hashCode ^
        pickupLabel.hashCode ^
        destinationLabel.hashCode ^
        pickupLatLng.latitude.hashCode ^
        pickupLatLng.longitude.hashCode ^
        destinationLatLng.latitude.hashCode ^
        destinationLatLng.longitude.hashCode ^
        distanceKm.hashCode ^
        durationMin.hashCode ^
        vehicleTier.hashCode ^
        surgeMultiplier.hashCode ^
        baseFare.hashCode ^
        perKmRate.hashCode ^
        perMinRate.hashCode ^
        bookingFee.hashCode ^
        discountAmount.hashCode ^
        minimumFare.hashCode ^
        subtotalFare.hashCode ^
        totalFare.hashCode ^
        currency.hashCode;
  }
}

class FareEngine {
  static const double minSurge = 1.0;
  static const double maxSurge = 3.0;

  FareEngine._();

  static TripQuote calculateQuote({
    required String quoteId,
    required String pickupLabel,
    required String destinationLabel,
    required LatLng pickupLatLng,
    required LatLng destinationLatLng,
    required double distanceKm,
    required double durationMin,
    required String vehicleTier,
    double surgeMultiplier = 1.0,
    required double baseFare,
    required double perKmRate,
    required double perMinRate,
    double bookingFee = 0.0,
    double discountAmount = 0.0,
    required double minimumFare,
    String currency = 'PKR',
  }) {
    return TripQuote(
      quoteId: quoteId,
      pickupLabel: pickupLabel,
      destinationLabel: destinationLabel,
      pickupLatLng: pickupLatLng,
      destinationLatLng: destinationLatLng,
      distanceKm: distanceKm,
      durationMin: durationMin,
      vehicleTier: vehicleTier,
      surgeMultiplier: surgeMultiplier,
      baseFare: baseFare,
      perKmRate: perKmRate,
      perMinRate: perMinRate,
      bookingFee: bookingFee,
      discountAmount: discountAmount,
      minimumFare: minimumFare,
      currency: currency,
    );
  }

  static double computeSubtotal({
    required double baseFare,
    required double distanceKm,
    required double durationMin,
    required double perKmRate,
    required double perMinRate,
    double bookingFee = 0.0,
  }) {
    return TripQuote._round2(
      TripQuote._sanitizeMoney(baseFare) +
          TripQuote._sanitizeDistance(distanceKm) *
              TripQuote._sanitizeRate(perKmRate) +
          TripQuote._sanitizeDuration(durationMin) *
              TripQuote._sanitizeRate(perMinRate) +
          TripQuote._sanitizeMoney(bookingFee),
    );
  }

  static double computeTotal({
    required double subtotal,
    required double surgeMultiplier,
    required double discountAmount,
    required double minimumFare,
  }) {
    return TripQuote._enforceMinimumFare(
      TripQuote._round2(
        subtotal * TripQuote._clampSurge(surgeMultiplier) -
            TripQuote._sanitizeMoney(discountAmount),
      ),
      TripQuote._sanitizeMoney(minimumFare),
    );
  }
}
