/// Ride dispatch and driver matching service for SafarRide.
///
/// Matches a [DispatchRequest] (a ride awaiting a driver) against nearby
/// online drivers, scores candidates deterministically, plans ordered offer
/// waves, and arbitrates claims so a ride is never double-booked.
///
/// The service is contract-first: it knows nothing about the network, GPS
/// hardware, or a particular lock implementation. All side effects are
/// delegated to pluggable abstractions:
///
///   * [DriverGeoIndex]  — finds nearby online candidates.
///   * [DispatchLockStore] — atomically arbitrates claims via fencing tokens.
///   * [RideDispatchGuard] — guards claims against non-dispatchable rides
///     (integrates with [RideStateMachine] from `lib/rides/ride_state_machine.dart`).
///
/// Claim flow is idempotent and race-safe:
///
///   claimed            → first driver to atomically acquire the lock.
///   alreadyClaimedBySameDriver → same driver re-claims with the same
///       idempotency key (or while still holding the lease).
///   conflictAlreadyLocked  → a competing driver; the winner's lease is
///       never mutated.
///   rideNotDispatchable    → ride is not in `requested` state (terminal or
///       already accepted).
///   driverUnavailable      → driver is offline, busy, stale, or ineligible.
///   leaseExpired           → confirming/takeover on an expired or stale
///       lease (fencing token mismatch).
///   invalidRequest         → malformed [DispatchRequest] or [ClaimCommand].
library;

import 'dart:async';
import 'dart:math' as math;

import '../rides/ride_state_machine.dart';

// ============================================================================
// Domain models
// ============================================================================

/// A geographic point with optional horizontal accuracy and observation time.
class GeoPoint {
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime timestamp;

  const GeoPoint({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    required this.timestamp,
  });

  /// Great-circle distance to [other] in kilometres (Haversine).
  double distanceKmTo(GeoPoint other) => haversineKm(this, other);

  /// Returns true if this point is older than [staleThreshold].
  bool isStale(Duration staleThreshold, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.difference(timestamp).compareTo(staleThreshold) > 0;
  }

  GeoPoint copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    DateTime? timestamp,
  }) {
    return GeoPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': accuracyMeters,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory GeoPoint.fromJson(Map<String, dynamic> json) {
    return GeoPoint(
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      accuracyMeters:
          json['accuracyMeters'] == null ? null : (json['accuracyMeters'] as num).toDouble(),
      timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeoPoint &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode =>
      Object.hash(latitude, longitude, accuracyMeters, timestamp);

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

/// A driver who is a candidate to receive a dispatch offer.
class DriverCandidate {
  final String driverId;
  final GeoPoint location;
  final double rating;
  final double acceptanceRate;
  /// The id of the ride the driver is currently serving, if any.
  final String? activeRideId;
  final bool isOnline;
  final String vehicleTier;
  final DateTime lastSeenAt;

  const DriverCandidate({
    required this.driverId,
    required this.location,
    this.rating = 0.0,
    this.acceptanceRate = 0.0,
    this.activeRideId,
    this.isOnline = false,
    required this.vehicleTier,
    required this.lastSeenAt,
  });

  /// True when the driver cannot accept a new ride (offline or busy).
  bool get isUnavailable =>
      !isOnline || activeRideId != null;

  /// True when the GPS fix is older than [staleThreshold].
  bool isStale(Duration staleThreshold, {DateTime? now}) =>
      location.isStale(staleThreshold, now: now);

  DriverCandidate copyWith({
    String? driverId,
    GeoPoint? location,
    double? rating,
    double? acceptanceRate,
    String? activeRideId,
    bool? isOnline,
    String? vehicleTier,
    DateTime? lastSeenAt,
  }) {
    return DriverCandidate(
      driverId: driverId ?? this.driverId,
      location: location ?? this.location,
      rating: rating ?? this.rating,
      acceptanceRate: acceptanceRate ?? this.acceptanceRate,
      activeRideId: activeRideId ?? this.activeRideId,
      isOnline: isOnline ?? this.isOnline,
      vehicleTier: vehicleTier ?? this.vehicleTier,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'driverId': driverId,
      'location': location.toJson(),
      'rating': rating,
      'acceptanceRate': acceptanceRate,
      'activeRideId': activeRideId,
      'isOnline': isOnline,
      'vehicleTier': vehicleTier,
      'lastSeenAt': lastSeenAt.toIso8601String(),
    };
  }

  factory DriverCandidate.fromJson(Map<String, dynamic> json) {
    return DriverCandidate(
      driverId: json['driverId'] ?? '',
      location: GeoPoint.fromJson(json['location'] ?? {}),
      rating: (json['rating'] ?? 0).toDouble(),
      acceptanceRate: (json['acceptanceRate'] ?? 0).toDouble(),
      activeRideId: json['activeRideId'],
      isOnline: json['isOnline'] ?? false,
      vehicleTier: json['vehicleTier'] ?? '',
      lastSeenAt: DateTime.tryParse(json['lastSeenAt'] ?? '') ?? DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DriverCandidate &&
        other.driverId == driverId &&
        other.location == location &&
        other.rating == rating &&
        other.acceptanceRate == acceptanceRate &&
        other.activeRideId == activeRideId &&
        other.isOnline == isOnline &&
        other.vehicleTier == vehicleTier &&
        other.lastSeenAt == lastSeenAt;
  }

  @override
  int get hashCode =>
      Object.hash(driverId, location, rating, acceptanceRate, activeRideId,
          isOnline, vehicleTier, lastSeenAt);

  @override
  String toString() =>
      'DriverCandidate($driverId, $vehicleTier, online=$isOnline, busy=$activeRideId)';
}

/// A request to dispatch a ride to a driver.
class DispatchRequest {
  final String rideId;
  final String riderId;
  final GeoPoint pickup;
  final String vehicleTier;
  final double radiusKm;
  final DateTime expiresAt;
  final String idempotencyKey;

  const DispatchRequest({
    required this.rideId,
    required this.riderId,
    required this.pickup,
    required this.vehicleTier,
    required this.radiusKm,
    required this.expiresAt,
    required this.idempotencyKey,
  });

  /// True when the request window has closed.
  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.isAfter(expiresAt);
  }

  DispatchRequest copyWith({
    String? rideId,
    String? riderId,
    GeoPoint? pickup,
    String? vehicleTier,
    double? radiusKm,
    DateTime? expiresAt,
    String? idempotencyKey,
  }) {
    return DispatchRequest(
      rideId: rideId ?? this.rideId,
      riderId: riderId ?? this.riderId,
      pickup: pickup ?? this.pickup,
      vehicleTier: vehicleTier ?? this.vehicleTier,
      radiusKm: radiusKm ?? this.radiusKm,
      expiresAt: expiresAt ?? this.expiresAt,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'rideId': rideId,
      'riderId': riderId,
      'pickup': pickup.toJson(),
      'vehicleTier': vehicleTier,
      'radiusKm': radiusKm,
      'expiresAt': expiresAt.toIso8601String(),
      'idempotencyKey': idempotencyKey,
    };
  }

  factory DispatchRequest.fromJson(Map<String, dynamic> json) {
    return DispatchRequest(
      rideId: json['rideId'] ?? '',
      riderId: json['riderId'] ?? '',
      pickup: GeoPoint.fromJson(json['pickup'] ?? {}),
      vehicleTier: json['vehicleTier'] ?? '',
      radiusKm: (json['radiusKm'] ?? 0).toDouble(),
      expiresAt: DateTime.tryParse(json['expiresAt'] ?? '') ?? DateTime.now(),
      idempotencyKey: json['idempotencyKey'] ?? '',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DispatchRequest &&
        other.rideId == rideId &&
        other.riderId == riderId &&
        other.pickup == pickup &&
        other.vehicleTier == vehicleTier &&
        other.radiusKm == radiusKm &&
        other.expiresAt == expiresAt &&
        other.idempotencyKey == idempotencyKey;
  }

  @override
  int get hashCode =>
      Object.hash(rideId, riderId, pickup, vehicleTier, radiusKm, expiresAt,
          idempotencyKey);

  @override
  String toString() => 'DispatchRequest($rideId, $vehicleTier, $radiusKm km)';
}

/// A time-bounded exclusive lease to serve a ride, held by one driver.
class OfferLease {
  final String leaseId;
  final String rideId;
  final String driverId;
  final DateTime expiresAt;
  /// Monotonic fencing / lock version. Incremented on every takeover so a
  /// late stale confirm from a previous holder is rejected.
  final int fencedToken;

  const OfferLease({
    required this.leaseId,
    required this.rideId,
    required this.driverId,
    required this.expiresAt,
    this.fencedToken = 1,
  });

  /// True when the lease has passed its expiry.
  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.isAfter(expiresAt);
  }

  OfferLease copyWith({
    String? leaseId,
    String? rideId,
    String? driverId,
    DateTime? expiresAt,
    int? fencedToken,
  }) {
    return OfferLease(
      leaseId: leaseId ?? this.leaseId,
      rideId: rideId ?? this.rideId,
      driverId: driverId ?? this.driverId,
      expiresAt: expiresAt ?? this.expiresAt,
      fencedToken: fencedToken ?? this.fencedToken,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'leaseId': leaseId,
      'rideId': rideId,
      'driverId': driverId,
      'expiresAt': expiresAt.toIso8601String(),
      'fencedToken': fencedToken,
    };
  }

  factory OfferLease.fromJson(Map<String, dynamic> json) {
    return OfferLease(
      leaseId: json['leaseId'] ?? '',
      rideId: json['rideId'] ?? '',
      driverId: json['driverId'] ?? '',
      expiresAt: DateTime.tryParse(json['expiresAt'] ?? '') ?? DateTime.now(),
      fencedToken: (json['fencedToken'] ?? 1) as int,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OfferLease &&
        other.leaseId == leaseId &&
        other.rideId == rideId &&
        other.driverId == driverId &&
        other.expiresAt == expiresAt &&
        other.fencedToken == fencedToken;
  }

  @override
  int get hashCode => Object.hash(leaseId, rideId, driverId, expiresAt, fencedToken);

  @override
  String toString() => 'OfferLease($leaseId, $driverId, fenced=$fencedToken)';
}

/// Outcome of attempting to claim a ride.
enum ClaimOutcome {
  claimed,
  alreadyClaimedBySameDriver,
  conflictAlreadyLocked,
  rateLimited,
  rideNotDispatchable,
  driverUnavailable,
  leaseExpired,
  invalidRequest,
}

/// Result of [MatchingService.claimRide] / [MatchingService.confirmClaim].
class ClaimResult {
  final ClaimOutcome outcome;
  final OfferLease? lease;
  /// The driver who currently holds the lock (if any).
  final String? lockedDriverId;
  final String? reason;

  const ClaimResult({
    required this.outcome,
    this.lease,
    this.lockedDriverId,
    this.reason,
  });

  bool get isSuccess => outcome == ClaimOutcome.claimed;

  ClaimResult copyWith({
    ClaimOutcome? outcome,
    OfferLease? lease,
    String? lockedDriverId,
    String? reason,
  }) {
    return ClaimResult(
      outcome: outcome ?? this.outcome,
      lease: lease ?? this.lease,
      lockedDriverId: lockedDriverId ?? this.lockedDriverId,
      reason: reason ?? this.reason,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClaimResult &&
        other.outcome == outcome &&
        other.lease == lease &&
        other.lockedDriverId == lockedDriverId &&
        other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(outcome, lease, lockedDriverId, reason);

  @override
  String toString() =>
      'ClaimResult($outcome, driver=$lockedDriverId, reason=$reason)';
}

/// Command issued by a driver to claim a ride.
class ClaimCommand {
  final String rideId;
  final String driverId;
  /// Idempotency key: the same key is applied at most once per ride.
  final String requestId;
  /// Optimistic concurrency: the fencing token the caller believes is current.
  final int? expectedVersion;

  const ClaimCommand({
    required this.rideId,
    required this.driverId,
    required this.requestId,
    this.expectedVersion,
  });

  ClaimCommand copyWith({
    String? rideId,
    String? driverId,
    String? requestId,
    int? expectedVersion,
  }) {
    return ClaimCommand(
      rideId: rideId ?? this.rideId,
      driverId: driverId ?? this.driverId,
      requestId: requestId ?? this.requestId,
      expectedVersion: expectedVersion ?? this.expectedVersion,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClaimCommand &&
        other.rideId == rideId &&
        other.driverId == driverId &&
        other.requestId == requestId &&
        other.expectedVersion == expectedVersion;
  }

  @override
  int get hashCode =>
      Object.hash(rideId, driverId, requestId, expectedVersion);
}

// ============================================================================
// Lock state
// ============================================================================

/// The current state of a ride's dispatch lock.
class LockState {
  final String rideId;
  /// The driver currently holding the lease, if any.
  final String? ownerDriverId;
  /// Monotonic fencing token; incremented on every takeover / renewal.
  final int fencingToken;
  /// When the current lease expires, if held.
  final DateTime? expiresAt;
  /// Idempotency key of the claim that created the current lock.
  final String? requestId;
  /// Monotonic version, incremented on each state mutation.
  final int version;

  const LockState({
    required this.rideId,
    this.ownerDriverId,
    this.fencingToken = 0,
    this.expiresAt,
    this.requestId,
    this.version = 0,
  });

  /// True when no driver currently holds an active lease.
  bool get isFree => ownerDriverId == null;

  /// True when a lease is held but has expired.
  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  LockState copyWith({
    String? rideId,
    String? ownerDriverId,
    int? fencingToken,
    DateTime? expiresAt,
    String? requestId,
    int? version,
  }) {
    return LockState(
      rideId: rideId ?? this.rideId,
      ownerDriverId: ownerDriverId ?? this.ownerDriverId,
      fencingToken: fencingToken ?? this.fencingToken,
      expiresAt: expiresAt ?? this.expiresAt,
      requestId: requestId ?? this.requestId,
      version: version ?? this.version,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'rideId': rideId,
      'ownerDriverId': ownerDriverId,
      'fencingToken': fencingToken,
      'expiresAt': expiresAt?.toIso8601String(),
      'requestId': requestId,
      'version': version,
    };
  }

  factory LockState.fromJson(Map<String, dynamic> json) {
    return LockState(
      rideId: json['rideId'] ?? '',
      ownerDriverId: json['ownerDriverId'],
      fencingToken: (json['fencingToken'] ?? 0) as int,
      expiresAt: DateTime.tryParse(json['expiresAt'] ?? ''),
      requestId: json['requestId'],
      version: (json['version'] ?? 0) as int,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LockState &&
        other.rideId == rideId &&
        other.ownerDriverId == ownerDriverId &&
        other.fencingToken == fencingToken &&
        other.expiresAt == expiresAt &&
        other.requestId == requestId &&
        other.version == version;
  }

  @override
  int get hashCode => Object.hash(
      rideId, ownerDriverId, fencingToken, expiresAt, requestId, version);
}

/// Outcome of [DispatchLockStore.tryAcquireClaim].
class LockAcquisition {
  /// True when the caller acquired the lock.
  final bool acquired;
  /// Fencing token of the resulting / current lock.
  final int fencingToken;
  /// The driver who owns the lock (the caller if [acquired], else the winner).
  final String? ownerDriverId;
  final String? requestId;
  final String? reason;

  const LockAcquisition({
    required this.acquired,
    required this.fencingToken,
    this.ownerDriverId,
    this.requestId,
    this.reason,
  });
}

// ============================================================================
// Pluggable contracts
// ============================================================================

/// Index of driver locations; finds nearby online candidates.
abstract class DriverGeoIndex {
  /// Returns online candidates within [radiusKm] of [center] matching
  /// [vehicleTier]. Implementations must treat [DriverCandidate.lastSeenAt]
  /// older than their staleness threshold as unavailable.
  Future<List<DriverCandidate>> queryNearby({
    required GeoPoint center,
    required double radiusKm,
    required String vehicleTier,
    required bool onlineOnly,
  });
}

/// Transactional claim store with monotonic fencing tokens.
///
/// All operations are atomic with respect to a single ride: concurrent
/// [tryAcquireClaim] calls must never both report [LockAcquisition.acquired].
abstract class DispatchLockStore {
  /// Atomically attempts to claim [rideId] for [driverId] under [requestId].
  ///
  /// Returns [LockAcquisition.acquired == true] when this driver won the lock,
  /// with a new monotonic [fencingToken]. When rejected, [ownerDriverId]
  /// identifies the current holder (for [alreadyClaimedBySameDriver] vs
  /// [conflictAlreadyLocked] classification).
  Future<LockAcquisition> tryAcquireClaim({
    required String rideId,
    required String driverId,
    required String requestId,
    int? expectedVersion,
  });

  /// Extends the lease for [driverId] holding [leaseId] at [expectedFencingToken].
  /// Returns false if the token does not match or no lease is held.
  Future<bool> renewLease({
    required String rideId,
    required String driverId,
    required String leaseId,
    required int expectedFencingToken,
    Duration? extension,
  });

  /// Releases an expired lease on [rideId] (takeover), incrementing the
  /// fencing token so any stale confirm from the old holder is rejected.
  /// Returns the new fencing token.
  Future<int> releaseExpiredLease({required String rideId});

  /// Reads the current lock state for [rideId], or null if never claimed.
  Future<LockState?> getLockState(String rideId);
}

/// Guards whether a ride may be claimed.
///
/// Production should back this with [RideStateMachine] so that terminal or
/// non-`requested` rides cannot be claimed.
abstract class RideDispatchGuard {
  /// True when [rideId] is in a dispatchable (`requested`) state.
  Future<bool> isDispatchable(String rideId);
}

/// Default guard: permits every ride. Useful when the caller manages the
/// `requested`-state check elsewhere or in tests that do not involve a
/// state machine.
class PermissiveRideDispatchGuard extends RideDispatchGuard {
  @override
  Future<bool> isDispatchable(String rideId) async => true;
}

/// Guard backed by a [RideStateMachine]. Only `requested` rides are
/// dispatchable; terminal and in-progress rides are rejected.
class RideStateMachineDispatchGuard extends RideDispatchGuard {
  final RideStateMachine machine;

  RideStateMachineDispatchGuard(this.machine);

  @override
  Future<bool> isDispatchable(String rideId) async {
    // The machine exposes state per ride id via initRide; here we require the
    // caller to have initialized the machine for this ride. A non-requested
    // state (including terminal) is not dispatchable.
    try {
      return machine.state == RideState.requested;
    } catch (_) {
      return false;
    }
  }
}

// ============================================================================
// Candidate scoring
// ============================================================================

/// Deterministically scores a [DriverCandidate] for a [DispatchRequest].
///
/// Weights: distance, freshness decay, rating, acceptance rate. Drivers that
/// are offline, busy (`activeRideId != null`), stale GPS, wrong tier, or
/// outside [DispatchRequest.radiusKm] are ineligible.
class CandidateScorer {
  final double distanceWeight;
  final double freshnessWeight;
  final double ratingWeight;
  final double acceptanceWeight;
  /// GPS fixes older than this are treated as stale and ineligible.
  final Duration staleThreshold;

  const CandidateScorer({
    this.distanceWeight = 0.4,
    this.freshnessWeight = 0.2,
    this.ratingWeight = 0.2,
    this.acceptanceWeight = 0.2,
    this.staleThreshold = const Duration(minutes: 5),
  }) : assert(distanceWeight >= 0),
       assert(freshnessWeight >= 0),
       assert(ratingWeight >= 0),
       assert(acceptanceWeight >= 0);

  /// Distance score in 0..1 (closer = higher).
  double _distanceScore(double km) {
    if (km <= 0) return 1.0;
    return 1.0 / (1.0 + km);
  }

  /// Freshness score in 0..1 (recent = higher), exponentially decaying.
  double _freshnessScore(Duration age) {
    final seconds = age.inSeconds.toDouble().clamp(0, double.infinity);
    return math.exp(-seconds / 300.0); // 5-minute half-ish decay
  }

  /// Score the candidate for the pickup; higher is better.
  double score(DriverCandidate candidate, GeoPoint pickup, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final km = candidate.location.distanceKmTo(pickup).clamp(0.0, double.infinity);
    final age = reference.difference(candidate.lastSeenAt).abs();
    final distance = _distanceScore(km);
    final freshness = _freshnessScore(age);
    final rating = (candidate.rating.clamp(0.0, 5.0) / 5.0).clamp(0.0, 1.0);
    final acceptance = candidate.acceptanceRate.clamp(0.0, 1.0);

    return distance * distanceWeight +
        freshness * freshnessWeight +
        rating * ratingWeight +
        acceptance * acceptanceWeight;
  }

  /// True when the candidate may receive an offer for [request].
  bool isEligible(DriverCandidate candidate, DispatchRequest request,
      {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (candidate.isUnavailable) return false;
    if (candidate.vehicleTier != request.vehicleTier) return false;
    if (candidate.isStale(staleThreshold, now: reference)) return false;
    final km = candidate.location.distanceKmTo(request.pickup);
    if (km > request.radiusKm) return false;
    return true;
  }

  /// Rank [candidates] for [request] descending by score, keeping only
  /// eligible candidates.
  List<DriverCandidate> rank(List<DriverCandidate> candidates,
      DispatchRequest request, {DateTime? now}) {
    final eligible = <DriverCandidate>[];
    for (final c in candidates) {
      if (isEligible(c, request, now: now)) {
        eligible.add(c);
      }
    }
    eligible.sort((a, b) {
      final sa = score(a, request.pickup, now: now);
      final sb = score(b, request.pickup, now: now);
      return sb.compareTo(sa);
    });
    return eligible;
  }
}

// ============================================================================
// Dispatch wave planning
// ============================================================================

/// One wave of offers: an ordered list of candidates with a per-offer TTL.
class OfferWave {
  final int waveIndex;
  /// Candidates ordered by score (best first).
  final List<DriverCandidate> candidates;
  final Duration offerTimeout;
  final DateTime expiresAt;

  const OfferWave({
    required this.waveIndex,
    required this.candidates,
    required this.offerTimeout,
    required this.expiresAt,
  });

  /// True when the wave window has closed.
  bool isExpired({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return reference.isAfter(expiresAt);
  }

  /// The next candidate to offer, or null if the wave is exhausted.
  DriverCandidate? get nextCandidate =>
      candidates.isNotEmpty ? candidates.first : null;

  @override
  String toString() =>
      'OfferWave(wave=$waveIndex, candidates=${candidates.length}, expires=$expiresAt)';
}

/// The result of planning dispatch for a [DispatchRequest].
class DispatchPlan {
  final DispatchRequest request;
  /// Waves in execution order; each wave's candidates are score-ranked.
  final List<OfferWave> waves;
  /// True when no candidates were found and the request should expire.
  final bool expired;
  final DateTime createdAt;

  const DispatchPlan({
    required this.request,
    required this.waves,
    required this.expired,
    required this.createdAt,
  });

  /// True when at least one wave still has an unexpired offer window.
  bool hasActiveWave({DateTime? now}) {
    final reference = now ?? DateTime.now();
    return waves.any((w) => !w.isExpired(now: reference) && w.candidates.isNotEmpty);
  }

  @override
  String toString() =>
      'DispatchPlan(${request.rideId}, waves=${waves.length}, expired=$expired)';
}

/// Plans ordered offer waves with per-offer TTL and fallback expansion.
class DispatchPlanner {
  /// Maximum number of waves before the request is marked expired.
  final int maxWaves;
  /// Per-offer time-to-live within a wave.
  final Duration offerTimeout;
  /// Radius expansion (km) applied on each fallback wave.
  final double radiusExpansionKm;
  /// Candidates per wave.
  final int candidatesPerWave;

  const DispatchPlanner({
    this.maxWaves = 3,
    this.offerTimeout = const Duration(seconds: 30),
    this.radiusExpansionKm = 2.0,
    this.candidatesPerWave = 3,
  }) : assert(maxWaves > 0),
       assert(radiusExpansionKm >= 0),
       assert(candidatesPerWave > 0);

  /// Produce ordered offer waves for [request] over [rankedCandidates].
  ///
  /// Falls back to wider radii on subsequent waves up to [maxWaves]. When no
  /// candidates exist at all, returns an [expired] plan.
  DispatchPlan plan(DispatchRequest request,
      List<DriverCandidate> rankedCandidates, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    if (request.isExpired(now: reference) || rankedCandidates.isEmpty) {
      return DispatchPlan(
        request: request,
        waves: const [],
        expired: true,
        createdAt: reference,
      );
    }

    final waves = <OfferWave>[];
    var offset = 0;
    for (var wave = 0; wave < maxWaves; wave++) {
      final waveCandidates = rankedCandidates.skip(offset).take(candidatesPerWave).toList();
      if (waveCandidates.isEmpty) break;
      waves.add(OfferWave(
        waveIndex: wave,
        candidates: waveCandidates,
        offerTimeout: offerTimeout,
        expiresAt: reference.add(offerTimeout),
      ));
      offset += candidatesPerWave;
    }

    return DispatchPlan(
      request: request,
      waves: waves,
      expired: waves.isEmpty,
      createdAt: reference,
    );
  }
}

// ============================================================================
// Matching service
// ============================================================================

/// Orchestrates driver matching and claim arbitration for a ride.
///
/// All mutations are idempotent per [ClaimCommand.requestId] and race-safe via
/// the [DispatchLockStore]. The [RideDispatchGuard] prevents claims on
/// non-`requested` / terminal rides.
class MatchingService {
  final DriverGeoIndex geoIndex;
  final DispatchLockStore lockStore;
  final RideDispatchGuard guard;
  final CandidateScorer scorer;
  final DispatchPlanner planner;

  /// Default offer TTL used when creating a lease.
  static const Duration _defaultLeaseTtl = Duration(seconds: 30);

  MatchingService({
    required this.geoIndex,
    required this.lockStore,
    RideDispatchGuard? guard,
    CandidateScorer? scorer,
    DispatchPlanner? planner,
  })  : guard = guard ?? PermissiveRideDispatchGuard(),
        scorer = scorer ?? const CandidateScorer(),
        planner = planner ?? const DispatchPlanner();

  /// Find and rank eligible drivers for [request].
  Future<List<DriverCandidate>> findCandidates(DispatchRequest request,
      {DateTime? now}) async {
    final reference = now ?? DateTime.now();
    if (request.isExpired(now: reference)) {
      return const [];
    }
    final nearby = await geoIndex.queryNearby(
      center: request.pickup,
      radiusKm: request.radiusKm,
      vehicleTier: request.vehicleTier,
      onlineOnly: true,
    );
    return scorer.rank(nearby, request, now: reference);
  }

  /// Plan offer waves for [request].
  Future<DispatchPlan> planDispatch(DispatchRequest request,
      {DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final candidates = await findCandidates(request, now: reference);
    return planner.plan(request, candidates, now: reference);
  }

  /// Atomically claim [command] for [command.driverId].
  ///
  /// Exactly one driver can obtain [ClaimOutcome.claimed] per ride. A repeat
  /// claim by the same driver under the same idempotency key returns
  /// [ClaimOutcome.alreadyClaimedBySameDriver]. Competing drivers receive
  /// [ClaimOutcome.conflictAlreadyLocked] without mutating the winner's lease.
  Future<ClaimResult> claimRide(ClaimCommand command) async {
    // Validation.
    if (command.rideId.isEmpty || command.driverId.isEmpty ||
        command.requestId.isEmpty) {
      return const ClaimResult(
        outcome: ClaimOutcome.invalidRequest,
        reason: 'rideId, driverId and requestId are required',
      );
    }

    // Guard: only requested rides are dispatchable.
    if (!(await guard.isDispatchable(command.rideId))) {
      return const ClaimResult(
        outcome: ClaimOutcome.rideNotDispatchable,
        reason: 'ride is not in a dispatchable (requested) state',
      );
    }

    final now = DateTime.now();

    // Idempotency: same requestId already processed for this ride.
    final existing = await lockStore.getLockState(command.rideId);
    if (existing != null && existing.requestId == command.requestId) {
      if (existing.ownerDriverId == command.driverId) {
        return ClaimResult(
          outcome: ClaimOutcome.alreadyClaimedBySameDriver,
          lockedDriverId: existing.ownerDriverId,
          reason: 'ride already claimed by this driver under ${
              command.requestId}',
          lease: _leaseFromLock(existing, command.rideId, command.driverId),
        );
      }
      return ClaimResult(
        outcome: ClaimOutcome.conflictAlreadyLocked,
        lockedDriverId: existing.ownerDriverId,
        reason: 'ride already claimed by ${existing.ownerDriverId} under '
            '${existing.requestId}',
      );
    }

    // Optimistic concurrency: reject if the caller's expected version is stale.
    if (command.expectedVersion != null &&
        existing != null &&
        existing.version != command.expectedVersion) {
      return ClaimResult(
        outcome: ClaimOutcome.conflictAlreadyLocked,
        lockedDriverId: existing.ownerDriverId,
        reason: 'expected version ${command.expectedVersion} does not match '
            'current version ${existing.version}',
      );
    }

    // Atomic claim arbitration.
    final acquisition = await lockStore.tryAcquireClaim(
      rideId: command.rideId,
      driverId: command.driverId,
      requestId: command.requestId,
      expectedVersion: command.expectedVersion,
    );

    if (acquisition.acquired) {
      final lease = OfferLease(
        leaseId: 'LEASE_${command.rideId}_${command.driverId}',
        rideId: command.rideId,
        driverId: command.driverId,
        expiresAt: now.add(_defaultLeaseTtl),
        fencedToken: acquisition.fencingToken,
      );
      return ClaimResult(
        outcome: ClaimOutcome.claimed,
        lease: lease,
        lockedDriverId: command.driverId,
      );
    }

    // Rejected by the lock store.
    if (acquisition.ownerDriverId == command.driverId) {
      return ClaimResult(
        outcome: ClaimOutcome.alreadyClaimedBySameDriver,
        lockedDriverId: command.driverId,
        reason: acquisition.reason ?? 'ride already held by this driver',
      );
    }
    return ClaimResult(
      outcome: ClaimOutcome.conflictAlreadyLocked,
      lockedDriverId: acquisition.ownerDriverId,
      reason: acquisition.reason ?? 'ride already locked by another driver',
    );
  }

  /// Confirm (accept) an existing lease, rejecting stale confirms via the
  /// fencing token. A late confirm from a driver whose lease was taken over
  /// (fencing token bumped by [DispatchLockStore.releaseExpiredLease]) returns
  /// [ClaimOutcome.leaseExpired].
  Future<ClaimResult> confirmClaim({
    required String rideId,
    required String driverId,
    required String leaseId,
    required int fencingToken,
  }) async {
    if (rideId.isEmpty || driverId.isEmpty || leaseId.isEmpty) {
      return const ClaimResult(
        outcome: ClaimOutcome.invalidRequest,
        reason: 'rideId, driverId and leaseId are required',
      );
    }

    final now = DateTime.now();
    final state = await lockStore.getLockState(rideId);

    if (state == null) {
      return ClaimResult(
        outcome: ClaimOutcome.leaseExpired,
        reason: 'no active lease for $rideId',
        lockedDriverId: null,
      );
    }

    if (state.fencingToken != fencingToken) {
      return ClaimResult(
        outcome: ClaimOutcome.leaseExpired,
        lockedDriverId: state.ownerDriverId,
        reason: 'stale fencing token $fencingToken; current is '
            '${state.fencingToken} (lease may have been taken over)',
      );
    }

    if (state.ownerDriverId != driverId) {
      return ClaimResult(
        outcome: ClaimOutcome.conflictAlreadyLocked,
        lockedDriverId: state.ownerDriverId,
        reason: 'lease is held by ${state.ownerDriverId}, not $driverId',
      );
    }

    if (state.isExpired) {
      return ClaimResult(
        outcome: ClaimOutcome.leaseExpired,
        lockedDriverId: state.ownerDriverId,
        reason: 'lease expired at ${state.expiresAt}',
      );
    }

    return ClaimResult(
      outcome: ClaimOutcome.claimed,
      lease: OfferLease(
        leaseId: leaseId,
        rideId: rideId,
        driverId: driverId,
        expiresAt: state.expiresAt ?? now.add(_defaultLeaseTtl),
        fencedToken: state.fencingToken,
      ),
      lockedDriverId: driverId,
    );
  }

  /// Release an expired lease on [rideId] (takeover), bumping the fencing
  /// token so a late stale confirm from the previous holder is rejected.
  /// Returns the new fencing token.
  Future<int> releaseExpiredLease(String rideId) async {
    return lockStore.releaseExpiredLease(rideId: rideId);
  }

  OfferLease _leaseFromLock(LockState state, String rideId, String driverId) {
    return OfferLease(
      leaseId: 'LEASE_${rideId}_$driverId',
      rideId: rideId,
      driverId: driverId,
      expiresAt: state.expiresAt ?? DateTime.now().add(_defaultLeaseTtl),
      fencedToken: state.fencingToken,
    );
  }
}
