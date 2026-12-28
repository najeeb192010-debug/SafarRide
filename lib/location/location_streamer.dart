/// Location streaming, smoothing, and burst sync for SafarRide.
///
/// Captures driver location samples, applies distance/time throttling and
/// battery-aware streaming profiles, buffers points in a bounded ring buffer
/// during Karachi tunnel/flyover signal drops, and replays them in ordered
/// bursts once connectivity returns. Also provides UI pose interpolation
/// (linear/bearing) with bounded dead-reckoning extrapolation so map markers
/// do not drift off-road during long signal gaps.
///
/// Contract-first: there are no hardcoded network or GPS plugins. All side
/// effects go through [LocationTelemetrySink] and [LocationBufferStore], and
/// time comes from an injectable [Clock] so every behavior is deterministically
/// testable.
///
/// The models follow the same conventions as `GeoPoint` in
/// `lib/dispatch/matching_service.dart`: immutable classes with `copyWith`,
/// `toJson`/`fromJson`, `operator ==` and `hashCode`.
library;

import 'dart:math' as math;

// ============================================================================
// GeoPoint (location domain)
// ============================================================================

/// A geographic point with optional accuracy, heading, speed and observation
/// time. Mirrors the `GeoPoint` conventions used by the dispatch module while
/// adding the telemetry fields needed for live location streaming.
class GeoPoint {
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? heading;     // degrees, 0..360, clockwise from true north
  final double? speedMps;    // meters per second
  final DateTime timestamp;
  final String? pointId;     // client-generated id for this observation

  const GeoPoint({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.heading,
    this.speedMps,
    required this.timestamp,
    this.pointId,
  });

  /// Great-circle distance to [other] in kilometres (Haversine).
  double distanceKmTo(GeoPoint other) => haversineKm(this, other);

  /// Distance to [other] in metres.
  double distanceMetersTo(GeoPoint other) => distanceKmTo(other) * 1000.0;

  /// Returns true when this fix is older than [staleThreshold].
  bool isStale(Duration staleThreshold, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.difference(timestamp).compareTo(staleThreshold) > 0;
  }

  GeoPoint copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    double? heading,
    double? speedMps,
    DateTime? timestamp,
    String? pointId,
  }) {
    return GeoPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      heading: heading ?? this.heading,
      speedMps: speedMps ?? this.speedMps,
      timestamp: timestamp ?? this.timestamp,
      pointId: pointId ?? this.pointId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': accuracyMeters,
      'heading': heading,
      'speedMps': speedMps,
      'timestamp': timestamp.toIso8601String(),
      'pointId': pointId,
    };
  }

  factory GeoPoint.fromJson(Map<String, dynamic> json) {
    return GeoPoint(
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      accuracyMeters: json['accuracyMeters'] == null
          ? null
          : (json['accuracyMeters'] as num).toDouble(),
      heading: json['heading'] == null
          ? null
          : (json['heading'] as num).toDouble(),
      speedMps: json['speedMps'] == null
          ? null
          : (json['speedMps'] as num).toDouble(),
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
      pointId: json['pointId'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeoPoint &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.heading == heading &&
        other.speedMps == speedMps &&
        other.timestamp == timestamp &&
        other.pointId == pointId;
  }

  @override
  int get hashCode => Object.hash(
      latitude, longitude, accuracyMeters, heading, speedMps, timestamp, pointId);

  @override
  String toString() => 'GeoPoint($latitude,$longitude)';
}

/// Haversine great-circle distance between two points in kilometres.
double haversineKm(GeoPoint a, GeoPoint b) {
  const earthRadiusKm = 6371.0;
  final lat1 = _deg2rad(a.latitude);
  final lat2 = _deg2rad(b.latitude);
  final dLat = _deg2rad(b.latitude - a.latitude);
  final dLon = _deg2rad(b.longitude - a.longitude);
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) *
          math.sin(dLon / 2) * math.sin(dLon / 2);
  return 2 * earthRadiusKm * math.asin(math.sqrt(h));
}

double _deg2rad(double deg) => deg * (math.pi / 180.0);

/// Initial bearing from [a] to [b] in degrees, 0..360.
double initialBearing(GeoPoint a, GeoPoint b) {
  final lat1 = _deg2rad(a.latitude);
  final lat2 = _deg2rad(b.latitude);
  final dLon = _deg2rad(b.longitude - a.longitude);
  final y = math.sin(dLon) * math.cos(lat2);
  final x = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return ((math.atan2(y, x) * 180.0 / math.pi) + 360.0) % 360.0;
}

/// Normalise an angle in degrees to the 0..360 range.
double _norm360(double degrees) => ((degrees % 360.0) + 360.0) % 360.0;

/// Shortest-path angular interpolation between [from] and [to] bearings by
/// [fraction] (0..1), handling the 0/360 wrap.
double _lerpBearing(double from, double to, double fraction) {
  var delta = _norm360(to - from);
  if (delta > 180.0) delta -= 360.0;
  return _norm360(from + delta * fraction);
}

// ============================================================================
// Source & config
// ============================================================================

/// Origin of a location fix.
enum LocationSource {
  gps,
  network,
  fused,
  mock,
}

/// Battery-aware streaming profile. Presets produce a [StreamConfig] tuned for
/// an active trip versus an idle online driver.
class StreamingProfile {
  final String name;
  final StreamConfig config;

  const StreamingProfile({required this.name, required this.config});

  /// High-frequency profile for an active ride: tight distance/time thresholds
  /// so driver markers move smoothly for the rider.
  static StreamConfig get activeTrip => StreamConfig(
        minDistanceMeters: 5.0,
        minInterval: const Duration(seconds: 1),
        maxIdleInterval: const Duration(seconds: 10),
        maxAccuracyMeters: 50.0,
        ringBufferCapacity: 200,
        burstBatchSize: 20,
        activeRidePollInterval: const Duration(seconds: 1),
        idlePollInterval: const Duration(seconds: 30),
        interpolationStepMs: 200,
      );

  /// Low-frequency profile for an idle online driver: saves battery on
  /// budget devices while still allowing a periodic heartbeat.
  static StreamConfig get idleOnline => StreamConfig(
        minDistanceMeters: 25.0,
        minInterval: const Duration(seconds: 30),
        maxIdleInterval: const Duration(minutes: 2),
        maxAccuracyMeters: 100.0,
        ringBufferCapacity: 100,
        burstBatchSize: 10,
        activeRidePollInterval: const Duration(seconds: 30),
        idlePollInterval: const Duration(minutes: 5),
        interpolationStepMs: 1000,
      );
}

/// Tuning for the location streamer.
class StreamConfig {
  final double minDistanceMeters;
  final Duration minInterval;
  /// Maximum silence before a heartbeat sample is forced even without
  /// movement (keeps the connection warm).
  final Duration maxIdleInterval;
  /// Fixes worse than this are flagged/dropped when a better recent fix exists.
  final double maxAccuracyMeters;
  final int ringBufferCapacity;
  final int burstBatchSize;
  final Duration activeRidePollInterval;
  final Duration idlePollInterval;
  final int interpolationStepMs;

  StreamConfig({
    this.minDistanceMeters = 10.0,
    this.minInterval = const Duration(seconds: 5),
    this.maxIdleInterval = const Duration(minutes: 1),
    this.maxAccuracyMeters = 100.0,
    this.ringBufferCapacity = 50,
    this.burstBatchSize = 10,
    this.activeRidePollInterval = const Duration(seconds: 10),
    this.idlePollInterval = const Duration(minutes: 5),
    this.interpolationStepMs = 500,
  }) : assert(minDistanceMeters >= 0),
       assert(minInterval.inMilliseconds > 0),
       assert(maxIdleInterval.inMilliseconds > 0),
       assert(maxAccuracyMeters >= 0),
       assert(ringBufferCapacity > 0),
       assert(burstBatchSize > 0),
       assert(interpolationStepMs > 0);

  StreamConfig copyWith({
    double? minDistanceMeters,
    Duration? minInterval,
    Duration? maxIdleInterval,
    double? maxAccuracyMeters,
    int? ringBufferCapacity,
    int? burstBatchSize,
    Duration? activeRidePollInterval,
    Duration? idlePollInterval,
    int? interpolationStepMs,
  }) {
    return StreamConfig(
      minDistanceMeters: minDistanceMeters ?? this.minDistanceMeters,
      minInterval: minInterval ?? this.minInterval,
      maxIdleInterval: maxIdleInterval ?? this.maxIdleInterval,
      maxAccuracyMeters: maxAccuracyMeters ?? this.maxAccuracyMeters,
      ringBufferCapacity: ringBufferCapacity ?? this.ringBufferCapacity,
      burstBatchSize: burstBatchSize ?? this.burstBatchSize,
      activeRidePollInterval:
          activeRidePollInterval ?? this.activeRidePollInterval,
      idlePollInterval: idlePollInterval ?? this.idlePollInterval,
      interpolationStepMs: interpolationStepMs ?? this.interpolationStepMs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'minDistanceMeters': minDistanceMeters,
      'minInterval': minInterval.inMilliseconds,
      'maxIdleInterval': maxIdleInterval.inMilliseconds,
      'maxAccuracyMeters': maxAccuracyMeters,
      'ringBufferCapacity': ringBufferCapacity,
      'burstBatchSize': burstBatchSize,
      'activeRidePollInterval': activeRidePollInterval.inMilliseconds,
      'idlePollInterval': idlePollInterval.inMilliseconds,
      'interpolationStepMs': interpolationStepMs,
    };
  }

  factory StreamConfig.fromJson(Map<String, dynamic> json) {
    return StreamConfig(
      minDistanceMeters: (json['minDistanceMeters'] ?? 10).toDouble(),
      minInterval: Duration(milliseconds: (json['minInterval'] ?? 5000) as int),
      maxIdleInterval: Duration(milliseconds: (json['maxIdleInterval'] ?? 60000) as int),
      maxAccuracyMeters: (json['maxAccuracyMeters'] ?? 100).toDouble(),
      ringBufferCapacity: (json['ringBufferCapacity'] ?? 50) as int,
      burstBatchSize: (json['burstBatchSize'] ?? 10) as int,
      activeRidePollInterval: Duration(
          milliseconds: (json['activeRidePollInterval'] ?? 10000) as int),
      idlePollInterval: Duration(
          milliseconds: (json['idlePollInterval'] ?? 300000) as int),
      interpolationStepMs: (json['interpolationStepMs'] ?? 500) as int,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StreamConfig &&
        other.minDistanceMeters == minDistanceMeters &&
        other.minInterval == minInterval &&
        other.maxIdleInterval == maxIdleInterval &&
        other.maxAccuracyMeters == maxAccuracyMeters &&
        other.ringBufferCapacity == ringBufferCapacity &&
        other.burstBatchSize == burstBatchSize &&
        other.activeRidePollInterval == activeRidePollInterval &&
        other.idlePollInterval == idlePollInterval &&
        other.interpolationStepMs == interpolationStepMs;
  }

  @override
  int get hashCode => Object.hash(
      minDistanceMeters,
      minInterval,
      maxIdleInterval,
      maxAccuracyMeters,
      ringBufferCapacity,
      burstBatchSize,
      activeRidePollInterval,
      idlePollInterval,
      interpolationStepMs);
}

// ============================================================================
// Telemetry models
// ============================================================================

/// A single location observation produced by a driver device.
class LocationSample {
  final String pointId;
  final String? rideId;
  final String driverId;
  final GeoPoint point;
  final LocationSource source;
  final bool isMockSuspected;
  /// Monotonic sequence used to order replay after reconnect.
  final int seq;

  const LocationSample({
    required this.pointId,
    this.rideId,
    required this.driverId,
    required this.point,
    this.source = LocationSource.gps,
    this.isMockSuspected = false,
    required this.seq,
  });

  LocationSample copyWith({
    String? pointId,
    String? rideId,
    String? driverId,
    GeoPoint? point,
    LocationSource? source,
    bool? isMockSuspected,
    int? seq,
  }) {
    return LocationSample(
      pointId: pointId ?? this.pointId,
      rideId: rideId ?? this.rideId,
      driverId: driverId ?? this.driverId,
      point: point ?? this.point,
      source: source ?? this.source,
      isMockSuspected: isMockSuspected ?? this.isMockSuspected,
      seq: seq ?? this.seq,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'pointId': pointId,
      'rideId': rideId,
      'driverId': driverId,
      'point': point.toJson(),
      'source': source.name,
      'isMockSuspected': isMockSuspected,
      'seq': seq,
    };
  }

  factory LocationSample.fromJson(Map<String, dynamic> json) {
    return LocationSample(
      pointId: json['pointId'] ?? '',
      rideId: json['rideId'],
      driverId: json['driverId'] ?? '',
      point: GeoPoint.fromJson(json['point'] ?? {}),
      source: LocationSource.values.firstWhere(
        (e) => e.name == json['source'],
        orElse: () => LocationSource.gps,
      ),
      isMockSuspected: json['isMockSuspected'] ?? false,
      seq: (json['seq'] ?? 0) as int,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationSample &&
        other.pointId == pointId &&
        other.rideId == rideId &&
        other.driverId == driverId &&
        other.point == point &&
        other.source == source &&
        other.isMockSuspected == isMockSuspected &&
        other.seq == seq;
  }

  @override
  int get hashCode =>
      Object.hash(pointId, rideId, driverId, point, source, isMockSuspected, seq);

  @override
  String toString() => 'LocationSample($pointId, $driverId, seq=$seq)';
}

/// A bounded batch of samples prepared for the telemetry sink.
class LocationBatch {
  final String batchId;
  final String driverId;
  final String? rideId;
  final List<LocationSample> samples;
  final DateTime createdAt;
  final bool isBurstReplay;

  const LocationBatch({
    required this.batchId,
    required this.driverId,
    this.rideId,
    required this.samples,
    required this.createdAt,
    this.isBurstReplay = false,
  });

  LocationBatch copyWith({
    String? batchId,
    String? driverId,
    String? rideId,
    List<LocationSample>? samples,
    DateTime? createdAt,
    bool? isBurstReplay,
  }) {
    return LocationBatch(
      batchId: batchId ?? this.batchId,
      driverId: driverId ?? this.driverId,
      rideId: rideId ?? this.rideId,
      samples: samples ?? this.samples,
      createdAt: createdAt ?? this.createdAt,
      isBurstReplay: isBurstReplay ?? this.isBurstReplay,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'batchId': batchId,
      'driverId': driverId,
      'rideId': rideId,
      'samples': samples.map((e) => e.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'isBurstReplay': isBurstReplay,
    };
  }

  factory LocationBatch.fromJson(Map<String, dynamic> json) {
    return LocationBatch(
      batchId: json['batchId'] ?? '',
      driverId: json['driverId'] ?? '',
      rideId: json['rideId'],
      samples: (json['samples'] as List? ?? const [])
          .map((e) => LocationSample.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      isBurstReplay: json['isBurstReplay'] ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationBatch &&
        other.batchId == batchId &&
        other.driverId == driverId &&
        other.rideId == rideId &&
        other.samples == samples &&
        other.createdAt == createdAt &&
        other.isBurstReplay == isBurstReplay;
  }

  @override
  int get hashCode => Object.hash(
      batchId, driverId, rideId, samples, createdAt, isBurstReplay);

  @override
  String toString() =>
      'LocationBatch($batchId, ${samples.length} samples, burst=$isBurstReplay)';
}

/// Smoothed UI pose exported to the map layer.
class SmoothedPose {
  final GeoPoint point;
  final double bearingDeg;
  final double speedMps;
  /// Normalised progress along the current segment (0..1) when interpolating.
  final double progress;
  /// True when the pose was dead-reckoned beyond the last real fix.
  final bool isExtrapolated;
  final DateTime updatedAt;

  const SmoothedPose({
    required this.point,
    required this.bearingDeg,
    required this.speedMps,
    required this.progress,
    required this.isExtrapolated,
    required this.updatedAt,
  });

  SmoothedPose copyWith({
    GeoPoint? point,
    double? bearingDeg,
    double? speedMps,
    double? progress,
    bool? isExtrapolated,
    DateTime? updatedAt,
  }) {
    return SmoothedPose(
      point: point ?? this.point,
      bearingDeg: bearingDeg ?? this.bearingDeg,
      speedMps: speedMps ?? this.speedMps,
      progress: progress ?? this.progress,
      isExtrapolated: isExtrapolated ?? this.isExtrapolated,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'point': point.toJson(),
      'bearingDeg': bearingDeg,
      'speedMps': speedMps,
      'progress': progress,
      'isExtrapolated': isExtrapolated,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory SmoothedPose.fromJson(Map<String, dynamic> json) {
    return SmoothedPose(
      point: GeoPoint.fromJson(json['point'] ?? {}),
      bearingDeg: (json['bearingDeg'] ?? 0) as double,
      speedMps: (json['speedMps'] ?? 0) as double,
      progress: (json['progress'] ?? 0) as double,
      isExtrapolated: json['isExtrapolated'] ?? false,
      updatedAt: DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SmoothedPose &&
        other.point == point &&
        other.bearingDeg == bearingDeg &&
        other.speedMps == speedMps &&
        other.progress == progress &&
        other.isExtrapolated == isExtrapolated &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode =>
      Object.hash(point, bearingDeg, speedMps, progress, isExtrapolated, updatedAt);

  @override
  String toString() =>
      'SmoothedPose($point, bearing=$bearingDeg, extrapolated=$isExtrapolated)';
}

// ============================================================================
// Sync outcomes
// ============================================================================

/// Outcome of attempting to synchronise a batch of location samples.
enum SyncOutcome {
  /// Batch accepted by the telemetry sink.
  sent,
  /// Sink unreachable; samples were buffered locally for later replay.
  bufferedOffline,
  /// Fix rejected as stale / unusable.
  droppedStale,
  /// Sample suppressed by distance/time throttling.
  throttled,
  /// Part of a burst was accepted; the tail remains buffered for retry.
  partialBurst,
}

/// Result of a sync / buffer operation.
class SyncResult {
  final SyncOutcome outcome;
  final int acceptedCount;
  final int bufferedCount;
  final int remainingBufferSize;
  final String? reason;

  const SyncResult({
    required this.outcome,
    this.acceptedCount = 0,
    this.bufferedCount = 0,
    required this.remainingBufferSize,
    this.reason,
  });

  bool get isSuccess => outcome == SyncOutcome.sent;

  SyncResult copyWith({
    SyncOutcome? outcome,
    int? acceptedCount,
    int? bufferedCount,
    int? remainingBufferSize,
    String? reason,
  }) {
    return SyncResult(
      outcome: outcome ?? this.outcome,
      acceptedCount: acceptedCount ?? this.acceptedCount,
      bufferedCount: bufferedCount ?? this.bufferedCount,
      remainingBufferSize:
          remainingBufferSize ?? this.remainingBufferSize,
      reason: reason ?? this.reason,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SyncResult &&
        other.outcome == outcome &&
        other.acceptedCount == acceptedCount &&
        other.bufferedCount == bufferedCount &&
        other.remainingBufferSize == remainingBufferSize &&
        other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(
      outcome, acceptedCount, bufferedCount, remainingBufferSize, reason);

  @override
  String toString() =>
      'SyncResult($outcome, accepted=$acceptedCount, remaining=$remainingBufferSize)';
}

/// Acknowledgement returned by [LocationTelemetrySink.sendBatch].
class BatchAck {
  final bool ok;
  /// Number of samples in the batch that were durably accepted.
  final int acceptedCount;
  final String? reason;

  const BatchAck({
    required this.ok,
    required this.acceptedCount,
    this.reason,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BatchAck &&
        other.ok == ok &&
        other.acceptedCount == acceptedCount &&
        other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(ok, acceptedCount, reason);
}

/// Thrown by [LocationTelemetrySink] when the connection drops transiently.
/// Samples stay in the local buffer and are retried on [LocationStreamer.flushBurst].
class TransientSyncException implements Exception {
  final String? reason;

  TransientSyncException([this.reason]);

  @override
  String toString() =>
      'TransientSyncException${reason != null ? ': $reason' : ''}';
}

// ============================================================================
// Pluggable contracts
// ============================================================================

/// Sinks location batches to the backend. May throw [TransientSyncException]
/// on disconnect; the streamer keeps unsent samples buffered locally.
abstract class LocationTelemetrySink {
  /// Sends [batch] and returns an acknowledgement. Throws on transient
  /// disconnect; a non-ok ack with fewer `acceptedCount` than the batch size
  /// signals a partial failure.
  Future<BatchAck> sendBatch(LocationBatch batch);
}

/// Optional persistence hook for the unsent sample buffer, used to recover
/// tunnel/flyover points after an app kill.
abstract class LocationBufferStore {
  /// Loads previously persisted unsent samples, or null if none.
  Future<List<LocationSample>?> loadBuffer();

  /// Persists [samples] as the current unsent buffer.
  Future<void> saveBuffer(List<LocationSample> samples);
}

/// Injectable clock for deterministic time in tests.
class Clock {
  final DateTime Function() now;

  Clock({required this.now});

  /// Wall-clock now.
  Clock.system() : now = DateTime.now;

  /// Fixed clock returning [fixed] on every call.
  Clock.fixed(DateTime fixed) : this(now: () => fixed);
}

// ============================================================================
// Pose smoothing & interpolation
// ============================================================================

/// Exponential moving average smoother with heading-aware bearing smoothing
/// and bounded dead-reckoning extrapolation for the UI map layer.
class LocationSmoother {
  final double alpha;
  final Duration extrapolationCap;
  final Clock clock;

  final List<GeoPoint> _history = [];
  double? _emaLat;
  double? _emaLng;
  double? _emaHeading;
  double? _emaSpeed;
  bool _initialized = false;

  LocationSmoother({
    this.alpha = 0.3,
    this.extrapolationCap = const Duration(seconds: 30),
    required this.clock,
  }) : assert(alpha > 0 && alpha <= 1),
       assert(extrapolationCap.inMilliseconds > 0);

  /// Feeds a raw sample and returns the smoothed pose.
  SmoothedPose add(LocationSample sample) {
    final p = sample.point;
    if (!_initialized) {
      _emaLat = p.latitude;
      _emaLng = p.longitude;
      _emaHeading = p.heading;
      _emaSpeed = p.speedMps;
      _initialized = true;
    } else {
      _emaLat = _emaLat! * (1.0 - alpha) + p.latitude * alpha;
      _emaLng = _emaLng! * (1.0 - alpha) + p.longitude * alpha;
      if (p.heading != null && _emaHeading != null) {
        _emaHeading = _lerpBearing(_emaHeading!, p.heading!, alpha);
      }
      if (p.speedMps != null && _emaSpeed != null) {
        _emaSpeed = _emaSpeed! * (1.0 - alpha) + p.speedMps! * alpha;
      }
    }
    _history.add(p);
    if (_history.length > 2) _history.removeAt(0);

    return _poseAt(p.timestamp, extrapolated: false);
  }

  /// Returns the pose at [targetTime], interpolating between the last two
  /// fixes when it falls between them, and dead-reckoning (capped at
  /// [extrapolationCap]) when it is beyond the last fix.
  SmoothedPose samplePoseAt(DateTime targetTime) {
    if (_history.isEmpty) {
      return SmoothedPose(
        point: GeoPoint(latitude: 0, longitude: 0, timestamp: targetTime),
        bearingDeg: 0,
        speedMps: 0,
        progress: 0,
        isExtrapolated: false,
        updatedAt: clock.now(),
      );
    }
    final first = _history.first;
    final last = _history.last;

    // At or before the first fix: return the first fix.
    if (_history.length == 1 || !targetTime.isAfter(first.timestamp)) {
      return _poseAt(first.timestamp, extrapolated: false, targetTime: targetTime);
    }

    // Between the first and last fix: linear/bearing interpolation.
    if (!targetTime.isAfter(last.timestamp)) {
      final gapMs = last.timestamp.difference(first.timestamp).inMilliseconds;
      if (gapMs > 0) {
        final fraction = ((targetTime.difference(first.timestamp).inMilliseconds) /
                gapMs)
            .clamp(0.0, 1.0);
        return _interpolate(first, last, fraction, targetTime, extrapolated: false);
      }
      return _poseAt(last.timestamp, extrapolated: false, targetTime: targetTime);
    }

    // Beyond the last fix: bounded dead-reckoning.
    final velocity = _velocityMps(first, last);
    final overrunMs = targetTime.difference(last.timestamp).inMilliseconds;
    final capMs = extrapolationCap.inMilliseconds;
    final useMs = overrunMs.clamp(0, capMs);
    final isExtrapolated = overrunMs > capMs;
    final offsetM = velocity * (useMs / 1000.0);
    final bearing = _history.length >= 2
        ? initialBearing(first, last)
        : (last.heading ?? 0.0);
    final extrapolated = _project(last, bearing, offsetM, targetTime);
    return _poseAt(extrapolated.timestamp,
        extrapolated: isExtrapolated, targetTime: targetTime, point: extrapolated);
  }

  SmoothedPose _poseAt(DateTime timestamp,
      {bool extrapolated = false, DateTime? targetTime, GeoPoint? point}) {
    return SmoothedPose(
      point: point ??
          GeoPoint(
            latitude: _emaLat ?? 0,
            longitude: _emaLng ?? 0,
            heading: _emaHeading,
            speedMps: _emaSpeed,
            timestamp: timestamp,
          ),
      bearingDeg: _emaHeading ?? 0.0,
      speedMps: _emaSpeed ?? 0.0,
      progress: 1.0,
      isExtrapolated: extrapolated,
      updatedAt: targetTime ?? clock.now(),
    );
  }

  SmoothedPose _interpolate(GeoPoint a, GeoPoint b, double fraction,
      DateTime targetTime, {required bool extrapolated}) {
    final lat = a.latitude + (b.latitude - a.latitude) * fraction;
    final lng = a.longitude + (b.longitude - a.longitude) * fraction;
    final bearing = _lerpBearing(a.heading ?? 0.0, b.heading ?? 0.0, fraction);
    final speed = (a.speedMps ?? 0) + ((b.speedMps ?? 0) - (a.speedMps ?? 0)) * fraction;
    return SmoothedPose(
      point: GeoPoint(
        latitude: lat,
        longitude: lng,
        accuracyMeters: b.accuracyMeters,
        heading: bearing,
        speedMps: speed,
        timestamp: targetTime,
      ),
      bearingDeg: bearing,
      speedMps: speed,
      progress: fraction.clamp(0.0, 1.0),
      isExtrapolated: extrapolated,
      updatedAt: targetTime,
    );
  }

  double _velocityMps(GeoPoint a, GeoPoint b) {
    final gapSec = b.timestamp.difference(a.timestamp).inMilliseconds / 1000.0;
    if (gapSec <= 0) return 0.0;
    return a.distanceMetersTo(b) / gapSec;
  }

  GeoPoint _project(GeoPoint from, double bearingDeg, double offsetM,
      DateTime timestamp) {
    final lat1 = _deg2rad(from.latitude);
    final lon1 = _deg2rad(from.longitude);
    final brng = _deg2rad(bearingDeg);
    final angular = offsetM / 6371000.0;
    final lat2 = math.asin(
        math.sin(lat1) * math.cos(angular) +
            math.cos(lat1) * math.sin(angular) * math.cos(brng));
    final lon2 = lon1 +
        math.atan2(math.sin(brng) * math.sin(angular) * math.cos(lat1),
            math.cos(angular) - math.sin(lat1) * math.sin(lat2));
    return GeoPoint(
      latitude: lat2 * 180.0 / math.pi,
      longitude: lon2 * 180.0 / math.pi,
      heading: bearingDeg,
      speedMps: from.speedMps,
      timestamp: timestamp,
    );
  }
}

// ============================================================================
// Location streamer
// ============================================================================

/// Streams location samples with throttling, bounded buffering and burst sync.
///
/// * `onSample` applies distance/time throttling and accuracy filtering, then
///   either forwards the sample to the sink or buffers it when offline.
/// * `flushBurst` replays buffered samples in ascending `seq` order, in
///   batches of at most `burstBatchSize`, once connectivity returns.
/// * The ring buffer keeps the newest `ringBufferCapacity` samples for UI
///   smoothing and tracks evicted points in `droppedCount`.
class LocationStreamer {
  final String driverId;
  final StreamConfig config;
  final LocationTelemetrySink sink;
  final Clock clock;
  final LocationBufferStore? store;

  final List<LocationSample> _ring = [];
  final List<LocationSample> _pending = [];
  final Map<String, LocationSample> _lastSampleByDriver = {};
  int _droppedCount = 0;
  int _batchSeq = 0;

  /// Unmodifiable view of the ring buffer (newest last).
  List<LocationSample> get ringBuffer => List.unmodifiable(_ring);

  /// Number of samples evicted from the ring buffer due to capacity overflow.
  int get droppedCount => _droppedCount;

  /// Number of unsent samples currently buffered.
  int get pendingCount => _pending.length;

  LocationStreamer({
    required this.driverId,
    required this.config,
    required this.sink,
    required this.clock,
    this.store,
  });

  /// Persists the current unsent buffer to the store, if one is configured.
  Future<void> persistBuffer() async {
    if (store == null) return;
    await store!.saveBuffer(_pending);
  }

  /// Loads unsent samples from the store into the buffer (app-kill recovery).
  /// Samples are merged in ascending `seq` order ahead of any already pending.
  Future<void> recoverBuffer() async {
    if (store == null) return;
    final saved = await store!.loadBuffer();
    if (saved == null || saved.isEmpty) return;
    final merged = <LocationSample>{..._pending, ...saved}
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    _pending
      ..clear()
      ..addAll(merged);
    await persistBuffer();
  }

  /// Processes a raw location sample.
  ///
  /// Returns [SyncOutcome.throttled] when micro-jitter is below the distance
  /// and time thresholds (unless an idle heartbeat is due), [SyncOutcome.droppedStale]
  /// when an accuracy spike is worse than a recent fix, [SyncOutcome.sent] when
  /// the sample was forwarded, [SyncOutcome.bufferedOffline] when it could not
  /// be sent and was queued, or [SyncOutcome.partialBurst] when only part of a
  /// batch was accepted.
  Future<SyncResult> onSample(LocationSample sample) async {
    final now = clock.now();

    // --- Distance / time throttling ---
    final last = _lastSampleByDriver[driverId];
    if (last != null) {
      final distM = sample.point.distanceMetersTo(last.point);
      final elapsed = now.difference(last.point.timestamp).abs();
      final idleDue =
          elapsed.compareTo(config.maxIdleInterval) >= 0;
      final movingEnough = distM >= config.minDistanceMeters;
      final frequentEnough = elapsed.compareTo(config.minInterval) >= 0;
      if (!movingEnough && !frequentEnough && !idleDue) {
        return const SyncResult(
          outcome: SyncOutcome.throttled,
          remainingBufferSize: 0,
        );
      }
    }

    // --- Accuracy filtering ---
    final acc = sample.point.accuracyMeters;
    if (acc != null && acc > config.maxAccuracyMeters) {
      if (last != null &&
          last.point.accuracyMeters != null &&
          last.point.accuracyMeters! < acc) {
        return const SyncResult(
          outcome: SyncOutcome.droppedStale,
          remainingBufferSize: 0,
        );
      }
    }

    // --- Buffer in ring + pending ---
    _addToRing(sample);
    _lastSampleByDriver[driverId] = sample;
    _pending.add(sample);

    // --- Attempt to forward ---
    return _drainPending(now);
  }

  /// Replays buffered samples in ascending seq order, in bounded batches,
  /// once connectivity returns. Stops at the first transient failure and
  /// leaves the unsent tail intact for the next attempt.
  Future<SyncResult> flushBurst() async {
    final now = clock.now();
    return _drainPending(now, burst: true);
  }

  void _addToRing(LocationSample sample) {
    _ring.add(sample);
    if (_ring.length > config.ringBufferCapacity) {
      _ring.removeAt(0);
      _droppedCount++;
    }
  }

  Future<SyncResult> _drainPending(DateTime now, {bool burst = false}) async {
    var accepted = 0;
    String? reason;
    while (_pending.isNotEmpty) {
      final take = _pending.take(config.burstBatchSize).toList();
      final batch = LocationBatch(
        batchId: 'BATCH_${driverId}_${_batchSeq++}',
        driverId: driverId,
        rideId: take.first.rideId,
        samples: take,
        createdAt: now,
        isBurstReplay: burst,
      );
      try {
        final ack = await sink.sendBatch(batch);
        final takeCount = ack.acceptedCount.clamp(0, take.length);
        accepted += takeCount;
        _pending.removeRange(0, takeCount);
        if (!ack.ok || takeCount < take.length) {
          reason = ack.reason ?? 'partial batch';
          break;
        }
      } on TransientSyncException catch (e) {
        reason = e.reason;
        break;
      }
      if (!burst) {
        // Outside of an explicit burst flush, attempt only a single batch
        // per sample so the caller controls pacing.
        break;
      }
    }

    final remaining = _pending.length;
    SyncOutcome outcome;
    if (remaining == 0) {
      outcome = SyncOutcome.sent;
    } else if (accepted > 0) {
      outcome = SyncOutcome.partialBurst;
    } else {
      outcome = SyncOutcome.bufferedOffline;
    }

    await persistBuffer();
    return SyncResult(
      outcome: outcome,
      acceptedCount: accepted,
      bufferedCount: remaining,
      remainingBufferSize: remaining,
      reason: reason,
    );
  }
}
