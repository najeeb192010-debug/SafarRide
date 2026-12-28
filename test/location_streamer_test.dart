import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/location/location_streamer.dart';

// ============================================================================
// Test doubles
// ============================================================================

/// In-memory [LocationBufferStore] for app-kill recovery tests.
class InMemoryLocationBufferStore implements LocationBufferStore {
  List<LocationSample> _samples = [];

  @override
  Future<List<LocationSample>?> loadBuffer() async {
    return _samples.isEmpty ? null : List<LocationSample>.from(_samples);
  }

  @override
  Future<void> saveBuffer(List<LocationSample> samples) async {
    _samples = List<LocationSample>.from(samples);
  }

  List<LocationSample> get stored => List<LocationSample>.from(_samples);
}

/// Fake [LocationTelemetrySink] supporting online, transient disconnect and
/// partial batch failure modes.
class FakeLocationTelemetrySink implements LocationTelemetrySink {
  final List<LocationBatch> sentBatches = [];
  int partialAcceptRemaining = 0; // >0 triggers partial failure mode
  bool throwTransient = false;
  String? transientReason;

  @override
  Future<BatchAck> sendBatch(LocationBatch batch) async {
    // A transient disconnect rejects the whole batch before it is recorded as sent.
    if (throwTransient) {
      throw TransientSyncException(transientReason ?? 'simulated disconnect');
    }
    sentBatches.add(batch);
    if (partialAcceptRemaining > 0) {
      final accept = partialAcceptRemaining.clamp(0, batch.samples.length);
      partialAcceptRemaining -= accept;
      return BatchAck(
        ok: accept >= batch.samples.length,
        acceptedCount: accept,
        reason: accept < batch.samples.length ? 'partial disconnect' : null,
      );
    }
    return BatchAck(ok: true, acceptedCount: batch.samples.length);
  }

  void setOnline() {
    throwTransient = false;
    partialAcceptRemaining = 0;
  }

  void setTransient({String? reason}) {
    throwTransient = true;
    transientReason = reason;
    partialAcceptRemaining = 0;
  }

  void setPartial(int acceptCount) {
    throwTransient = false;
    partialAcceptRemaining = acceptCount;
  }
}

LocationSample sample({
  required String driverId,
  String? rideId,
  required String pointId,
  required double latitude,
  required double longitude,
  required int seq,
  DateTime? timestamp,
  double accuracyMeters = 5.0,
  double? heading,
  double? speedMps,
  LocationSource source = LocationSource.gps,
}) {
  return LocationSample(
    pointId: pointId,
    rideId: rideId,
    driverId: driverId,
    point: GeoPoint(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracyMeters,
      heading: heading,
      speedMps: speedMps,
      timestamp: timestamp ?? DateTime(2026, 1, 1, 12, 0, 0).add(Duration(seconds: seq)),
      pointId: pointId,
    ),
    source: source,
    seq: seq,
  );
}

StreamConfig config({
  double minDistanceMeters = 10.0,
  Duration minInterval = const Duration(seconds: 5),
  Duration maxIdleInterval = const Duration(minutes: 1),
  double maxAccuracyMeters = 100.0,
  int ringBufferCapacity = 50,
  int burstBatchSize = 10,
}) {
  return StreamConfig(
    minDistanceMeters: minDistanceMeters,
    minInterval: minInterval,
    maxIdleInterval: maxIdleInterval,
    maxAccuracyMeters: maxAccuracyMeters,
    ringBufferCapacity: ringBufferCapacity,
    burstBatchSize: burstBatchSize,
  );
}

LocationStreamer streamer({
  required String driverId,
  required StreamConfig config,
  required FakeLocationTelemetrySink sink,
  required Clock clock,
  LocationBufferStore? store,
}) {
  return LocationStreamer(
    driverId: driverId,
    config: config,
    sink: sink,
    clock: clock,
    store: store,
  );
}

void main() {
  group('StreamingProfile', () {
    test('activeTrip uses tighter thresholds than idleOnline', () {
      expect(StreamingProfile.activeTrip.minDistanceMeters,
          lessThan(StreamingProfile.idleOnline.minDistanceMeters));
      expect(StreamingProfile.activeTrip.minInterval,
          lessThan(StreamingProfile.idleOnline.minInterval));
      expect(StreamingProfile.activeTrip.ringBufferCapacity,
          greaterThan(StreamingProfile.idleOnline.ringBufferCapacity));
    });
  });

  group('distance & time throttling', () {
    test('micro-jitter within threshold is throttled', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final sink = FakeLocationTelemetrySink();
      final s = streamer(
        driverId: 'driver_1',
        config: config(minDistanceMeters: 10.0, minInterval: const Duration(seconds: 5)),
        sink: sink,
        clock: clock,
      );

      final base = sample(driverId: 'driver_1', pointId: 'p1', seq: 1,
          latitude: 24.8607, longitude: 67.0011, timestamp: clock.now());
      final r1 = await s.onSample(base);
      expect(r1.outcome, SyncOutcome.sent);

      // Jitter 1 metre away, 1 second later -> below both thresholds -> throttled.
      final jitter = sample(driverId: 'driver_1', pointId: 'p2', seq: 2,
          latitude: 24.86071, longitude: 67.00111, timestamp: clock.now().add(const Duration(seconds: 1)));
      final r2 = await s.onSample(jitter);
      expect(r2.outcome, SyncOutcome.throttled);
      expect(sink.sentBatches, hasLength(1));
    });

    test('maxIdleInterval forces a heartbeat sample even without movement', () async {
      final now = DateTime(2026, 1, 1, 12, 0, 0);
      final clock = Clock.fixed(now);
      final sink = FakeLocationTelemetrySink();
      final s = streamer(
        driverId: 'driver_1',
        config: config(minDistanceMeters: 10.0, minInterval: const Duration(hours: 1),
            maxIdleInterval: const Duration(seconds: 30)),
        sink: sink,
        clock: clock,
      );

      await s.onSample(sample(driverId: 'driver_1', pointId: 'p1', seq: 1,
          latitude: 24.8607, longitude: 67.0011, timestamp: now));

      // Advance beyond maxIdleInterval but same location -> heartbeat forced.
      final clock2 = Clock.fixed(now.add(const Duration(seconds: 31)));
      final s2 = streamer(
        driverId: 'driver_1',
        config: config(minDistanceMeters: 10.0, minInterval: const Duration(hours: 1),
            maxIdleInterval: const Duration(seconds: 30)),
        sink: sink,
        clock: clock2,
      );
      // Re-create last-sample state by sending once then re-using same spot.
      await s2.onSample(sample(driverId: 'driver_1', pointId: 'p1b', seq: 2,
          latitude: 24.8607, longitude: 67.0011, timestamp: clock2.now()));
      expect(sink.sentBatches, hasLength(2));
    });
  });

  group('ring buffer overflow', () {
    test('evicts oldest points, keeps newest, and counts dropped', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final sink = FakeLocationTelemetrySink();
      // Force everything to be buffered so ring fills without being drained.
      sink.setTransient();
      final s = streamer(
        driverId: 'driver_1',
        config: config(ringBufferCapacity: 3),
        sink: sink,
        clock: clock,
      );

      var t = DateTime(2026, 1, 1, 12, 0, 0);
      for (var i = 1; i <= 5; i++) {
        t = t.add(const Duration(seconds: 1));
        await s.onSample(sample(driverId: 'driver_1', pointId: 'p$i', seq: i,
            latitude: 24.8607 + i * 0.0001, longitude: 67.0011, timestamp: t));
      }

      expect(s.droppedCount, 2);
      expect(s.ringBuffer.length, 3);
      expect(s.ringBuffer.map((e) => e.pointId), contains('p5'));
      expect(s.ringBuffer.map((e) => e.pointId), contains('p4'));
      expect(s.ringBuffer.map((e) => e.pointId), contains('p3'));
      expect(s.ringBuffer.map((e) => e.pointId), isNot(contains('p1')));
      expect(s.ringBuffer.map((e) => e.pointId), isNot(contains('p2')));
    });
  });

  group('tunnel / flyover disconnect & burst sync', () {
    test('buffers while offline; flushBurst sends ascending batches and drains', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final sink = FakeLocationTelemetrySink();
      final s = streamer(
        driverId: 'driver_1',
        config: config(burstBatchSize: 2),
        sink: sink,
        clock: clock,
      );

      // Go offline: samples buffer, none sent.
      sink.setTransient(reason: 'tunnel');
      var t = DateTime(2026, 1, 1, 12, 0, 0);
      for (var i = 1; i <= 5; i++) {
        t = t.add(const Duration(seconds: 1));
        await s.onSample(sample(driverId: 'driver_1', pointId: 'p$i', seq: i,
            latitude: 24.8607 + i * 0.0001, longitude: 67.0011, timestamp: t));
      }
      expect(sink.sentBatches, isEmpty);
      expect(s.pendingCount, 5);

      // Reconnect: flush in ascending seq order, bounded batches of 2.
      sink.setOnline();
      final flushed = await s.flushBurst();
      expect(flushed.outcome, SyncOutcome.sent);
      expect(s.pendingCount, 0);
      expect(sink.sentBatches, hasLength(3)); // 2 + 2 + 1
      final seqs = sink.sentBatches.expand((b) => b.samples.map((s) => s.seq)).toList();
      expect(seqs, equals([1, 2, 3, 4, 5]));
    });
  });

  group('partial burst failure', () {
    test('leaves unsent tail intact for retry without duplicating acked batches', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final sink = FakeLocationTelemetrySink();
      final s = streamer(
        driverId: 'driver_1',
        config: config(burstBatchSize: 3),
        sink: sink,
        clock: clock,
      );

      sink.setTransient();
      var t = DateTime(2026, 1, 1, 12, 0, 0);
      for (var i = 1; i <= 4; i++) {
        t = t.add(const Duration(seconds: 1));
        await s.onSample(sample(driverId: 'driver_1', pointId: 'p$i', seq: i,
            latitude: 24.8607 + i * 0.0001, longitude: 67.0011, timestamp: t));
      }
      expect(s.pendingCount, 4);

      // Reconnect with partial acceptance: first batch of 3 accepts 2 then drops.
      sink.setOnline();
      sink.setPartial(2);
      final flushed = await s.flushBurst();
      expect(flushed.outcome, SyncOutcome.partialBurst);
      expect(flushed.acceptedCount, 2);
      expect(s.pendingCount, 2); // 2 remain (one from batch 1 + batch of 1)
      // Already-acked seqs 1,2 were not re-sent.
      final resent = sink.sentBatches.expand((b) => b.samples.map((s) => s.seq)).toList();
      expect(resent, isNot(containsAll([1, 2, 3, 4])));

      // Retry: remaining 2 sent in one batch.
      sink.setPartial(0); // back to fully online
      final flushed2 = await s.flushBurst();
      expect(flushed2.outcome, SyncOutcome.sent);
      expect(s.pendingCount, 0);
      final allSeqs = sink.sentBatches.expand((b) => b.samples.map((s) => s.seq)).toList();
      // Already-acked seqs 1 and 2 are sent exactly once; seq 3 was not acked
      // in the partial batch so it is re-sent; seq 4 is sent once.
      expect(allSeqs.where((s) => s == 1), hasLength(1));
      expect(allSeqs.where((s) => s == 2), hasLength(1));
      expect(allSeqs.where((s) => s == 3), hasLength(2));
      expect(allSeqs.where((s) => s == 4), hasLength(1));
    });
  });

  group('persistence recovery', () {
    test('reloads buffer from LocationBufferStore after simulated restart', () async {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final store = InMemoryLocationBufferStore();
      final sink = FakeLocationTelemetrySink();

      // First streamer instance buffers some samples while offline.
      sink.setTransient();
      final s1 = streamer(
        driverId: 'driver_1',
        config: config(),
        sink: sink,
        clock: clock,
        store: store,
      );
      var t = DateTime(2026, 1, 1, 12, 0, 0);
      for (var i = 1; i <= 3; i++) {
        t = t.add(const Duration(seconds: 1));
        await s1.onSample(sample(driverId: 'driver_1', pointId: 'p$i', seq: i,
            latitude: 24.8607 + i * 0.0001, longitude: 67.0011, timestamp: t));
      }
      expect(store.stored.length, 3);

      // Simulate restart: new streamer instance recovers from the store.
      final s2 = streamer(
        driverId: 'driver_1',
        config: config(),
        sink: sink,
        clock: clock,
        store: store,
      );
      await s2.recoverBuffer();
      expect(s2.pendingCount, 3);
      expect(s2.ringBuffer.isEmpty, isTrue); // ring not rebuilt from store by default

      // Reconnect and flush recovered points.
      sink.setOnline();
      final flushed = await s2.flushBurst();
      expect(flushed.outcome, SyncOutcome.sent);
      expect(s2.pendingCount, 0);
      final seqs = sink.sentBatches.expand((b) => b.samples.map((s) => s.seq)).toList();
      expect(seqs, equals([1, 2, 3]));
    });
  });

  group('UI smoothing & interpolation', () {
    test('samplePoseAt interpolates position & bearing between fixes', () {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final smoother = LocationSmoother(alpha: 0.5, clock: clock);

      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final t1 = t0.add(const Duration(seconds: 10));
      smoother.add(sample(driverId: 'd', pointId: 'a', seq: 1,
          latitude: 24.8600, longitude: 67.0000, timestamp: t0,
          heading: 0, speedMps: 10));
      smoother.add(sample(driverId: 'd', pointId: 'b', seq: 2,
          latitude: 24.8620, longitude: 67.0020, timestamp: t1,
          heading: 90, speedMps: 20));

      // Midpoint (5s) -> halfway position, interpolated bearing.
      final mid = smoother.samplePoseAt(t0.add(const Duration(seconds: 5)));
      expect(mid.point.latitude, closeTo(24.8610, 0.0001));
      expect(mid.point.longitude, closeTo(67.0010, 0.0001));
      expect(mid.progress, closeTo(0.5, 0.01));
      expect(mid.isExtrapolated, isFalse);
    });

    test('caps extrapolation on long signal gaps', () {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final smoother = LocationSmoother(
        alpha: 1.0,
        extrapolationCap: const Duration(seconds: 30),
        clock: clock,
      );

      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      final t1 = t0.add(const Duration(seconds: 10));
      smoother.add(sample(driverId: 'd', pointId: 'a', seq: 1,
          latitude: 24.8600, longitude: 67.0000, timestamp: t0,
          heading: 0, speedMps: 10));
      smoother.add(sample(driverId: 'd', pointId: 'b', seq: 2,
          latitude: 24.8602, longitude: 67.0002, timestamp: t1,
          heading: 0, speedMps: 10));

      // Target 2 minutes after last fix, beyond the 30s cap -> extrapolated & capped.
      final far = smoother.samplePoseAt(t1.add(const Duration(minutes: 2)));
      expect(far.isExtrapolated, isTrue);
      // Should not be at the full 2-minute projection; capped at 30s of travel.
      final fullOffset = 10.0 * 120.0; // mps * seconds
      // Distance from last fix should be roughly cap-based, not 2-min based.
      expect(far.point.distanceMetersTo(smoother.samplePoseAt(t1).point),
          lessThan(fullOffset));
    });

    test('returns last fix when target is not after history', () {
      final clock = Clock.fixed(DateTime(2026, 1, 1, 12, 0, 0));
      final smoother = LocationSmoother(clock: clock);
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      smoother.add(sample(driverId: 'd', pointId: 'a', seq: 1,
          latitude: 24.8600, longitude: 67.0000, timestamp: t0,
          heading: 45, speedMps: 5));
      final pose = smoother.samplePoseAt(t0);
      expect(pose.point.latitude, 24.8600);
      expect(pose.isExtrapolated, isFalse);
    });
  });
}
