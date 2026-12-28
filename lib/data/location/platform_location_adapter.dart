/// Bridges the platform GPS stream into SafarRide's trust + streaming domain.
///
/// The adapter consumes raw platform location fixes, converts each into a
/// [TrustGuard]-compatible [LocationSignal], and only forwards allowed fixes
/// to the [LocationStreamer]. Blocked signals (mock provider, integrity
/// mismatch, teleport) are never forwarded to the streamer.
///
/// Platform specifics (permissions, the OS location stream) are injected
/// through [PlatformLocationSource], so no platform plugin is hardcoded here.
library;

import 'dart:async';

import 'package:safarride/location/location_streamer.dart';
import 'package:safarride/security/trust_guard.dart';

// ============================================================================
// Platform fix model
// ============================================================================

/// A raw location fix as reported by the platform (OS) location provider.
class PlatformLocationFix {
  const PlatformLocationFix({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.heading,
    this.speedMps,
    required this.timestamp,
    required this.provider,
    this.isMock = false,
    this.isDeveloperOptionsEnabled = false,
    this.isSignatureMismatch = false,
    this.pointId,
  });

  /// Latitude in degrees.
  final double latitude;

  /// Longitude in degrees.
  final double longitude;

  /// Horizontal accuracy in meters, if reported by the platform.
  final double? accuracyMeters;

  /// Heading in degrees (0..360, clockwise from true north), if reported.
  final double? heading;

  /// Speed in meters per second, if reported.
  final double? speedMps;

  /// Observation time.
  final DateTime timestamp;

  /// Provider name reported by the OS (e.g. 'gps', 'network', 'fused', 'mock').
  final String provider;

  /// True when the platform suspects a mock location source.
  final bool isMock;

  /// True when developer options are enabled on the device (integrity hint).
  final bool isDeveloperOptionsEnabled;

  /// True when the platform's location signature does not match expectations.
  final bool isSignatureMismatch;

  /// Client-generated id for this fix, if any.
  final String? pointId;

  PlatformLocationFix copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    double? heading,
    double? speedMps,
    DateTime? timestamp,
    String? provider,
    bool? isMock,
    bool? isDeveloperOptionsEnabled,
    bool? isSignatureMismatch,
    String? pointId,
  }) {
    return PlatformLocationFix(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      heading: heading ?? this.heading,
      speedMps: speedMps ?? this.speedMps,
      timestamp: timestamp ?? this.timestamp,
      provider: provider ?? this.provider,
      isMock: isMock ?? this.isMock,
      isDeveloperOptionsEnabled:
          isDeveloperOptionsEnabled ?? this.isDeveloperOptionsEnabled,
      isSignatureMismatch:
          isSignatureMismatch ?? this.isSignatureMismatch,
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
      'provider': provider,
      'isMock': isMock,
      'isDeveloperOptionsEnabled': isDeveloperOptionsEnabled,
      'isSignatureMismatch': isSignatureMismatch,
      'pointId': pointId,
    };
  }

  factory PlatformLocationFix.fromJson(Map<String, dynamic> json) {
    return PlatformLocationFix(
      latitude: (json['latitude'] ?? 0) as double,
      longitude: (json['longitude'] ?? 0) as double,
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
      provider: json['provider'] ?? 'gps',
      isMock: json['isMock'] ?? false,
      isDeveloperOptionsEnabled: json['isDeveloperOptionsEnabled'] ?? false,
      isSignatureMismatch: json['isSignatureMismatch'] ?? false,
      pointId: json['pointId'],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlatformLocationFix &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.heading == heading &&
        other.speedMps == speedMps &&
        other.timestamp == timestamp &&
        other.provider == provider &&
        other.isMock == isMock &&
        other.isDeveloperOptionsEnabled == isDeveloperOptionsEnabled &&
        other.isSignatureMismatch == isSignatureMismatch &&
        other.pointId == pointId;
  }

  @override
  int get hashCode => Object.hash(
      latitude, longitude, accuracyMeters, heading, speedMps, timestamp,
      provider, isMock, isDeveloperOptionsEnabled, isSignatureMismatch,
      pointId);

  @override
  String toString() =>
      'PlatformLocationFix($latitude,$longitude, $provider, acc=$accuracyMeters)';
}

// ============================================================================
// Platform source contract
// ============================================================================

/// The raw platform location stream and permission/service checks.
///
/// Implementations wrap the platform location plugin (e.g. geolocator) and
/// expose it through this contract so the adapter stays platform-agnostic.
abstract class PlatformLocationSource {
  /// Stream of raw platform position fixes. May emit errors when the
  /// platform location service is unavailable or permission is denied.
  Stream<PlatformLocationFix> get positionStream;

  /// True when the app holds the required location permission.
  Future<bool> hasPermission();

  /// True when platform location services are enabled.
  Future<bool> isServiceEnabled();

  /// Requests location permission from the user.
  Future<bool> requestPermission();
}

// ============================================================================
// Adaptation result
// ============================================================================

/// The outcome of adapting one platform fix into the ride domain.
class PlatformLocationResult {
  const PlatformLocationResult({
    required this.fix,
    required this.trustEvaluation,
    required this.isBlocked,
    this.sample,
    this.syncResult,
  });

  /// The original platform fix.
  final PlatformLocationFix fix;

  /// The trust evaluation produced for this fix.
  final TrustEvaluation trustEvaluation;

  /// True when the trust guard blocked the fix (not forwarded to streamer).
  final bool isBlocked;

  /// The [LocationSample] forwarded to the streamer (null when blocked).
  final LocationSample? sample;

  /// The sync result from the streamer, if the sample was forwarded.
  final SyncResult? syncResult;

  /// True when the sample was handed to the location streamer.
  bool get wasStreamed => syncResult != null;
}

// ============================================================================
// Adapter
// ============================================================================

/// Adapts platform location fixes into trust-checked, streamed samples.
///
/// For each platform fix:
///   1. Build a [LocationSignal] and evaluate it with [trustGuard].
///   2. When [TrustEvaluation.isBlocked], emit a blocked result and never
///      call the streamer.
///   3. Otherwise convert to a [LocationSample] and forward it to
///      [streamer.onSample].
class PlatformLocationAdapter {
  PlatformLocationAdapter({
    required this.source,
    required this.trustGuard,
    required this.streamer,
    required this.driverId,
    required this.rideId,
  });

  /// Platform location stream and service/permission checks.
  final PlatformLocationSource source;

  /// Trust guard that evaluates every fix before it is streamed.
  final TrustGuard trustGuard;

  /// Location streamer that receives allowed samples.
  final LocationStreamer streamer;

  /// Id of the driver whose positions are being adapted.
  final String driverId;

  /// Id of the ride the positions belong to.
  final String rideId;

  StreamSubscription<PlatformLocationFix>? _subscription;
  final StreamController<PlatformLocationResult> _resultController =
      StreamController<PlatformLocationResult>.broadcast();
  int _nextSeq = 0;

  /// Stream of adaptation results, one per platform fix.
  Stream<PlatformLocationResult> get resultStream => _resultController.stream;

  /// Adapts a single platform fix: evaluates trust and, when not blocked,
  /// converts to a [LocationSample] and forwards it to the streamer.
  Future<PlatformLocationResult> adaptFix(PlatformLocationFix fix) async {
    final signal = LocationSignal(
      subjectId: driverId,
      rideId: rideId,
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracyMeters: fix.accuracyMeters ?? 0.0,
      timestamp: fix.timestamp,
      isMockProviderFlag: fix.isMock,
      isDeveloperOptionsEnabled: fix.isDeveloperOptionsEnabled,
      isSignatureMismatch: fix.isSignatureMismatch,
      providerName: fix.provider,
    );

    final trustEval = await trustGuard.evaluateLocationSignal(signal);

    if (trustEval.isBlocked) {
      return PlatformLocationResult(
        fix: fix,
        trustEvaluation: trustEval,
        isBlocked: true,
      );
    }

    final seq = _nextSeq++;
    final sample = LocationSample(
      pointId: fix.pointId ?? 'fix_$seq',
      rideId: rideId,
      driverId: driverId,
      point: GeoPoint(
        latitude: fix.latitude,
        longitude: fix.longitude,
        accuracyMeters: fix.accuracyMeters,
        heading: fix.heading,
        speedMps: fix.speedMps,
        timestamp: fix.timestamp,
        pointId: fix.pointId,
      ),
      source: _toLocationSource(fix.provider),
      isMockSuspected: fix.isMock,
      seq: seq,
    );

    final syncResult = await streamer.onSample(sample);
    return PlatformLocationResult(
      fix: fix,
      trustEvaluation: trustEval,
      isBlocked: false,
      sample: sample,
      syncResult: syncResult,
    );
  }

  LocationSource _toLocationSource(String provider) {
    switch (provider.toLowerCase()) {
      case 'network':
        return LocationSource.network;
      case 'fused':
        return LocationSource.fused;
      case 'mock':
        return LocationSource.mock;
      case 'gps':
      default:
        return LocationSource.gps;
    }
  }

  /// Begins adapting the platform position stream. Each fix is adapted via
  /// [adaptFix] and emitted on [resultStream]. Returns the platform stream
  /// subscription; call [stop] to cancel it.
  StreamSubscription<PlatformLocationFix> start() {
    _subscription = source.positionStream.listen(
      (PlatformLocationFix fix) async {
        final result = await adaptFix(fix);
        _resultController.add(result);
      },
      onError: (Object error, StackTrace stackTrace) {
        _resultController.addError(error, stackTrace);
      },
      cancelOnError: false,
    );
    return _subscription!;
  }

  /// Stops adapting and cancels the platform stream subscription.
  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    await _resultController.close();
  }
}
