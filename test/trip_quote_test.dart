import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/models/trip_quote.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const pickup = LatLng(24.8607, 67.0011);
  const destination = LatLng(24.9125, 67.0732);

  TripQuote baseQuote({
    String quoteId = 'Q1',
    double distanceKm = 10.0,
    double durationMin = 20.0,
    String vehicleTier = 'Bike',
    double surgeMultiplier = 1.0,
    double baseFare = 50.0,
    double perKmRate = 15.0,
    double perMinRate = 2.0,
    double bookingFee = 20.0,
    double discountAmount = 0.0,
    double minimumFare = 200.0,
    String currency = 'PKR',
  }) {
    return TripQuote(
      quoteId: quoteId,
      pickupLabel: 'Clifton',
      destinationLabel: 'Gulshan',
      pickupLatLng: pickup,
      destinationLatLng: destination,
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

  group('TripQuote construction', () {
    test('creates a valid quote with all fields', () {
      final quote = baseQuote();

      expect(quote.quoteId, 'Q1');
      expect(quote.pickupLabel, 'Clifton');
      expect(quote.destinationLabel, 'Gulshan');
      expect(quote.distanceKm, 10.0);
      expect(quote.durationMin, 20.0);
      expect(quote.vehicleTier, 'Bike');
      expect(quote.surgeMultiplier, 1.0);
      expect(quote.currency, 'PKR');
    });

    test('defaults currency to PKR', () {
      final quote = baseQuote(currency: '');
      expect(quote.currency, 'PKR');
    });

    test('normalizes whitespace in labels and vehicle tier', () {
      final quote = TripQuote(
        quoteId: 'Q1',
        pickupLabel: '  Clifton  ',
        destinationLabel: '  Gulshan  ',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 5.0,
        durationMin: 10.0,
        vehicleTier: '  Bike  ',
        surgeMultiplier: 1.0,
        baseFare: 50.0,
        perKmRate: 10.0,
        perMinRate: 1.0,
        bookingFee: 0.0,
        discountAmount: 0.0,
        minimumFare: 100.0,
        currency: 'PKR',
      );
      expect(quote.pickupLabel, 'Clifton');
      expect(quote.destinationLabel, 'Gulshan');
      expect(quote.vehicleTier, 'Bike');
    });
  });

  group('FareEngine calculation', () {
    test('computes subtotal and total fare correctly', () {
      final quote = FareEngine.calculateQuote(
        quoteId: 'Q1',
        pickupLabel: 'Clifton',
        destinationLabel: 'Gulshan',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 10.0,
        durationMin: 20.0,
        vehicleTier: 'Bike',
        baseFare: 50.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 20.0,
        minimumFare: 200.0,
      );

      // subtotal = 50 + 10*15 + 20*2 + 20 = 50 + 150 + 40 + 20 = 260
      expect(quote.subtotalFare, 260.0);
      // total = 260 * 1.0 - 0 = 260, above minimum 200
      expect(quote.totalFare, 260.0);
    });

    test('enforces minimum fare floor', () {
      final quote = FareEngine.calculateQuote(
        quoteId: 'Q1',
        pickupLabel: 'A',
        destinationLabel: 'B',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 1.0,
        durationMin: 2.0,
        vehicleTier: 'Bike',
        baseFare: 10.0,
        perKmRate: 5.0,
        perMinRate: 1.0,
        bookingFee: 0.0,
        minimumFare: 100.0,
      );

      // subtotal = 10 + 1*5 + 2*1 + 0 = 17
      // total = 17 * 1.0 = 17, below minimum 100 -> clamped to 100
      expect(quote.subtotalFare, 17.0);
      expect(quote.totalFare, 100.0);
    });

    test('clamps surge multiplier to 1.0..3.0', () {
      final low = FareEngine.calculateQuote(
        quoteId: 'Q1',
        pickupLabel: 'A',
        destinationLabel: 'B',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 10.0,
        durationMin: 20.0,
        vehicleTier: 'Bike',
        baseFare: 50.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 0.0,
        minimumFare: 0.0,
        surgeMultiplier: 0.5,
      );
      expect(low.surgeMultiplier, 1.0);

      final high = FareEngine.calculateQuote(
        quoteId: 'Q2',
        pickupLabel: 'A',
        destinationLabel: 'B',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 10.0,
        durationMin: 20.0,
        vehicleTier: 'Bike',
        baseFare: 50.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 0.0,
        minimumFare: 0.0,
        surgeMultiplier: 5.0,
      );
      expect(high.surgeMultiplier, 3.0);
    });

    test('applies discount to total fare', () {
      final quote = FareEngine.calculateQuote(
        quoteId: 'Q1',
        pickupLabel: 'A',
        destinationLabel: 'B',
        pickupLatLng: pickup,
        destinationLatLng: destination,
        distanceKm: 10.0,
        durationMin: 20.0,
        vehicleTier: 'Bike',
        baseFare: 50.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 20.0,
        minimumFare: 0.0,
        discountAmount: 50.0,
      );

      // subtotal = 260, total = 260 - 50 = 210
      expect(quote.subtotalFare, 260.0);
      expect(quote.totalFare, 210.0);
    });
  });

  group('numeric guards', () {
    test('rejects NaN and Infinity for distance', () {
      final quote = baseQuote(distanceKm: double.nan);
      expect(quote.distanceKm, 0.0);
    });

    test('clamps negative distance to zero', () {
      final quote = baseQuote(distanceKm: -5.0);
      expect(quote.distanceKm, 0.0);
    });

    test('clamps negative rate to zero', () {
      final quote = baseQuote(perKmRate: -5.0);
      expect(quote.perKmRate, 0.0);
    });

    test('rounds currency deterministically', () {
      final quote = baseQuote(distanceKm: 3.333, perKmRate: 13.333);
      expect(quote.distanceKm, 3.33);
      expect(quote.perKmRate, 13.33);
    });
  });

  group('copyWith', () {
    test('produces a copy with changed fields', () {
      final original = baseQuote();

      final copy = original.copyWith(
        quoteId: 'Q2',
        distanceKm: 15.0,
        vehicleTier: 'Car',
      );

      expect(copy.quoteId, 'Q2');
      expect(copy.distanceKm, 15.0);
      expect(copy.vehicleTier, 'Car');
      expect(copy.pickupLabel, 'Clifton');
      expect(copy.baseFare, 50.0);
      expect(original.quoteId, 'Q1');
      expect(original.distanceKm, 10.0);
    });

    test('copyWith preserves equality when nothing changes', () {
      final original = baseQuote();
      final copy = original.copyWith();
      expect(copy, original);
      expect(copy.hashCode, original.hashCode);
    });
  });

  group('value equality', () {
    test('two quotes with same values are equal', () {
      final a = baseQuote();
      final b = baseQuote();
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('quotes with different quoteId are not equal', () {
      final a = baseQuote(quoteId: 'Q1');
      final b = baseQuote(quoteId: 'Q2');
      expect(a, isNot(equals(b)));
    });
  });

  group('JSON serialization', () {
    test('round-trips through JSON', () {
      final original = baseQuote(
        quoteId: 'Q1',
        distanceKm: 10.5,
        durationMin: 25.0,
        surgeMultiplier: 1.5,
        baseFare: 50.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 20.0,
        discountAmount: 10.0,
        minimumFare: 200.0,
        currency: 'PKR',
      );

      final json = original.toJson();
      final restored = TripQuote.fromJson(json);

      expect(restored, original);
      expect(restored.hashCode, original.hashCode);
      expect(json['currency'], 'PKR');
      expect(json['pickupLatLng']['latitude'], 24.8607);
      expect(json['pickupLatLng']['longitude'], 67.0011);
    });

    test('fromJson handles missing fields gracefully', () {
      final quote = TripQuote.fromJson({});
      expect(quote.quoteId, '');
      expect(quote.distanceKm, 0.0);
      expect(quote.currency, 'PKR');
      expect(quote.surgeMultiplier, 1.0);
    });
  });

  group('FareEngine helpers', () {
    test('computeSubtotal calculates correctly', () {
      final subtotal = FareEngine.computeSubtotal(
        baseFare: 50.0,
        distanceKm: 10.0,
        durationMin: 20.0,
        perKmRate: 15.0,
        perMinRate: 2.0,
        bookingFee: 20.0,
      );
      expect(subtotal, 260.0);
    });

    test('computeTotal enforces minimum fare', () {
      final total = FareEngine.computeTotal(
        subtotal: 50.0,
        surgeMultiplier: 1.0,
        discountAmount: 0.0,
        minimumFare: 100.0,
      );
      expect(total, 100.0);
    });

    test('computeTotal clamps surge', () {
      final total = FareEngine.computeTotal(
        subtotal: 100.0,
        surgeMultiplier: 5.0,
        discountAmount: 0.0,
        minimumFare: 0.0,
      );
      expect(total, 300.0);
    });
  });
}
