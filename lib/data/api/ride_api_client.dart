/// Ride-hailing API client contract for SafarRide.
///
/// Contract-first: [RideApiClient] declares every ride API operation the
/// domain needs, and [FakeRideApiClient] is an in-memory implementation used
/// by tests. A concrete implementation (Dio/http) adapts this contract to a
/// real transport without the domain knowing about it.
///
/// No credentials, API keys, or tokens are hardcoded here. Transport
/// configuration (base URL, auth headers) is injected through the
/// constructor.
library;

// ============================================================================
// Domain models
// ============================================================================

/// Lifecycle status of a ride.
enum RideStatus {
  requested,
  claimed,
  arrived,
  ongoing,
  completed,
  cancelled,
}

/// A ride resource as stored by the server.
class Ride {
  final String id;
  final String riderId;
  final String? driverId;
  final RideStatus status;
  /// Optimistic-concurrency version. Clients send the last observed version
  /// as `If-Match`; the server rejects stale versions with a
  /// [VersionConflictException].
  final int version;
  /// Opaque entity tag derived from [version]; echoed in `If-None-Match` /
  /// `If-Match` precondition headers.
  final String etag;
  final int? fareMinor;
  final String? currency;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const Ride({
    required this.id,
    required this.riderId,
    this.driverId,
    required this.status,
    required this.version,
    required this.etag,
    this.fareMinor,
    this.currency,
    required this.createdAt,
    this.updatedAt,
  });

  Ride copyWith({
    String? id,
    String? riderId,
    String? driverId,
    RideStatus? status,
    int? version,
    String? etag,
    int? fareMinor,
    String? currency,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Ride(
      id: id ?? this.id,
      riderId: riderId ?? this.riderId,
      driverId: driverId ?? this.driverId,
      status: status ?? this.status,
      version: version ?? this.version,
      etag: etag ?? this.etag,
      fareMinor: fareMinor ?? this.fareMinor,
      currency: currency ?? this.currency,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'riderId': riderId,
      'driverId': driverId,
      'status': status.name,
      'version': version,
      'etag': etag,
      'fareMinor': fareMinor,
      'currency': currency,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory Ride.fromJson(Map<String, dynamic> json) {
    return Ride(
      id: json['id'] ?? '',
      riderId: json['riderId'] ?? '',
      driverId: json['driverId'],
      status: RideStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => RideStatus.requested,
      ),
      version: (json['version'] ?? 0) as int,
      etag: json['etag'] ?? '',
      fareMinor: json['fareMinor'] as int?,
      currency: json['currency'],
      createdAt:
          DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] ?? ''),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Ride &&
        other.id == id &&
        other.riderId == riderId &&
        other.driverId == driverId &&
        other.status == status &&
        other.version == version &&
        other.etag == etag &&
        other.fareMinor == fareMinor &&
        other.currency == currency &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
      id, riderId, driverId, status, version, etag,
      fareMinor, currency, createdAt, updatedAt);

  @override
  String toString() =>
      'Ride($id, $riderId, $status, v$version, etag=$etag)';
}

/// Request to create a new ride.
class CreateRideRequest {
  final String riderId;
  final String vehicleTier;
  final double pickupLatitude;
  final double pickupLongitude;
  final double? destinationLatitude;
  final double? destinationLongitude;
  final Map<String, dynamic>? metadata;

  const CreateRideRequest({
    required this.riderId,
    required this.vehicleTier,
    required this.pickupLatitude,
    required this.pickupLongitude,
    this.destinationLatitude,
    this.destinationLongitude,
    this.metadata,
  });

  CreateRideRequest copyWith({
    String? riderId,
    String? vehicleTier,
    double? pickupLatitude,
    double? pickupLongitude,
    double? destinationLatitude,
    double? destinationLongitude,
    Map<String, dynamic>? metadata,
  }) {
    return CreateRideRequest(
      riderId: riderId ?? this.riderId,
      vehicleTier: vehicleTier ?? this.vehicleTier,
      pickupLatitude: pickupLatitude ?? this.pickupLatitude,
      pickupLongitude: pickupLongitude ?? this.pickupLongitude,
      destinationLatitude:
          destinationLatitude ?? this.destinationLatitude,
      destinationLongitude:
          destinationLongitude ?? this.destinationLongitude,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CreateRideRequest &&
        other.riderId == riderId &&
        other.vehicleTier == vehicleTier &&
        other.pickupLatitude == pickupLatitude &&
        other.pickupLongitude == pickupLongitude &&
        other.destinationLatitude == destinationLatitude &&
        other.destinationLongitude == destinationLongitude &&
        other.metadata == metadata;
  }

  @override
  int get hashCode => Object.hash(
      riderId, vehicleTier, pickupLatitude, pickupLongitude,
      destinationLatitude, destinationLongitude, metadata);
}

/// Request to update an existing ride.
class UpdateRideRequest {
  final RideStatus? status;
  final String? driverId;
  final int? fareMinor;
  final String? currency;

  const UpdateRideRequest({
    this.status,
    this.driverId,
    this.fareMinor,
    this.currency,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UpdateRideRequest &&
        other.status == status &&
        other.driverId == driverId &&
        other.fareMinor == fareMinor &&
        other.currency == currency;
  }

  @override
  int get hashCode => Object.hash(status, driverId, fareMinor, currency);
}

// ============================================================================
// Errors
// ============================================================================

/// Base class for errors raised by [RideApiClient] implementations.
abstract class RideApiException implements Exception {
  const RideApiException({
    required this.message,
    this.statusCode,
    this.isRetryable = false,
  });

  /// Human-readable description of the failure.
  final String message;

  /// HTTP status code, when the failure came from the server.
  final int? statusCode;

  /// True when the request may be safely retried (transient transport or
  /// server failures). False for client errors and version conflicts.
  final bool isRetryable;

  @override
  String toString() =>
      '$runtimeType: $message${statusCode == null ? '' : ' (HTTP $statusCode)'}';
}

/// Transport-level failure (DNS, socket, timeout). Always retryable.
class NetworkException extends RideApiException {
  const NetworkException({
    required super.message,
    this.cause,
    this.stackTrace,
  }) : super(isRetryable: true);

  final Object? cause;
  final StackTrace? stackTrace;
}

/// The server is temporarily unavailable or rate-limiting (429, 5xx).
/// Retryable after a backoff.
class ServerException extends RideApiException {
  const ServerException({
    required super.message,
    required super.statusCode,
  }) : super(isRetryable: true);
}

/// Client error (400, 401, 403, 404, ...). Not retryable as-is.
class ClientException extends RideApiException {
  const ClientException({
    required super.message,
    required super.statusCode,
  }) : super(isRetryable: false);
}

/// Optimistic-concurrency / version conflict (409, stale `If-Match` or
/// stale `version`). Not retryable until the caller re-fetches the current
/// resource and resubmits with its current version/etag.
class VersionConflictException extends RideApiException {
  const VersionConflictException({
    required super.message,
    super.statusCode,
    this.etag,
    this.currentVersion,
  }) : super(isRetryable: false);

  /// The server's current entity tag, if known.
  final String? etag;

  /// The server's current version, if known.
  final int? currentVersion;
}

/// Maps any error thrown by the API client to a retryability decision used
/// by retry policies. Unknown errors are treated as non-retryable.
bool isRetryableError(Object error, [StackTrace? stackTrace]) {
  if (error is RideApiException) return error.isRetryable;
  return false;
}

// ============================================================================
// Contract interface
// ============================================================================

/// Contract for the ride backend API.
///
/// All side effects (HTTP, auth headers, base URL) are encapsulated by an
/// implementation; the domain depends only on this interface.
abstract class RideApiClient {
  /// Base URL for all requests. Injected so no endpoint or secret is
  /// hardcoded in this library.
  final String baseUrl;

  RideApiClient({required this.baseUrl});

  /// Returns the ride [rideId]. Pass [ifNoneMatch] with the last observed
  /// `etag` to get a [ClientException] (status 304) when unchanged.
  Future<Ride> getRide({
    required String rideId,
    String? ifNoneMatch,
  });

  /// Creates a ride. [idempotencyKey] guarantees the ride is created at most
  /// once: resubmitting the same key returns the previously created ride
  /// without a duplicate server-side write.
  Future<Ride> createRide({
    required CreateRideRequest request,
    required String idempotencyKey,
  });

  /// Updates [rideId] optimistically. [ifMatch] must match the server's
  /// current `etag`; otherwise a [VersionConflictException] is thrown and no
  /// write occurs. [idempotencyKey] guarantees at-most-once application of
  /// the update.
  Future<Ride> updateRide({
    required String rideId,
    required UpdateRideRequest request,
    required String idempotencyKey,
    String? ifMatch,
  });

  /// Deletes [rideId]. [ifMatch] guards against deleting a ride that has
  /// changed since it was last read.
  Future<void> deleteRide({
    required String rideId,
    String? ifMatch,
  });
}

// ============================================================================
// Fake implementation (in-memory, for tests and offline development)
// ============================================================================

/// In-memory [RideApiClient] for tests and offline development.
///
/// Behaves like a real server with respect to idempotency keys and version
/// conflicts, but stores everything in memory. Failures can be injected to
/// exercise retry and error-mapping paths.
///
/// No real network is used and no credentials are stored.
class FakeRideApiClient implements RideApiClient {
  FakeRideApiClient({
    this.baseUrl = 'https://api.safarride.test/v1',
    this.networkFailure,
    this.serverFailure,
    Iterable<Ride>? rides,
  }) : _rides = <String, Ride>{},
       _versions = <String, int>{} {
    for (final ride in rides ?? const <Ride>[]) {
      _rides[ride.id] = ride;
      _versions[ride.id] = ride.version;
    }
  }

  @override
  final String baseUrl;

  final Map<String, Ride> _rides;
  final Map<String, Ride> _idempotency = <String, Ride>{};
  final Map<String, int> _versions;
  final Exception? networkFailure;
  final Exception? serverFailure;

  /// Schedule [failure] to be thrown on the next [count] client calls,
  /// after which calls succeed normally. Useful for exercising retries.
  void failNext(Exception failure, {int count = 1}) {
    for (var i = 0; i < count; i++) {
      _scheduledFailures.add(failure);
    }
  }

  final List<Exception> _scheduledFailures = <Exception>[];

  int _callCount = 0;

  /// Total number of client calls made (useful for retry assertions).
  int get callCount => _callCount;

  /// Unmodifiable view of every ride currently stored (test assertions).
  Iterable<Ride> get rides => List.unmodifiable(_rides.values);

  void _consumeFailure() {
    if (_scheduledFailures.isNotEmpty) {
      throw _scheduledFailures.removeAt(0);
    }
    if (networkFailure != null) throw networkFailure!;
    if (serverFailure != null) throw serverFailure!;
  }

  @override
  Future<Ride> getRide({
    required String rideId,
    String? ifNoneMatch,
  }) async {
    _callCount++;
    _consumeFailure();
    final ride = _rides[rideId];
    if (ride == null) {
      throw ClientException(
        message: 'Ride $rideId not found',
        statusCode: 404,
      );
    }
    if (ifNoneMatch == ride.etag) {
      throw ClientException(
        message: 'Ride $rideId not modified',
        statusCode: 304,
      );
    }
    return ride;
  }

  @override
  Future<Ride> createRide({
    required CreateRideRequest request,
    required String idempotencyKey,
  }) async {
    _callCount++;
    _consumeFailure();

    // Idempotency: the same key creates at most one ride.
    final existing = _idempotency[idempotencyKey];
    if (existing != null) return existing;

    final version = 1;
    final ride = Ride(
      id: 'ride_${_rides.length + 1}',
      riderId: request.riderId,
      status: RideStatus.requested,
      version: version,
      etag: 'v$version',
      createdAt: DateTime.now(),
    );
    _rides[ride.id] = ride;
    _versions[ride.id] = version;
    _idempotency[idempotencyKey] = ride;
    return ride;
  }

  @override
  Future<Ride> updateRide({
    required String rideId,
    required UpdateRideRequest request,
    required String idempotencyKey,
    String? ifMatch,
  }) async {
    _callCount++;
    _consumeFailure();

    final current = _rides[rideId];
    if (current == null) {
      throw ClientException(
        message: 'Ride $rideId not found',
        statusCode: 404,
      );
    }

    // Idempotent replay: an already-applied update for this ride returns the
    // current ride without conflict.
    final existing = _idempotency[idempotencyKey];
    if (existing != null && existing.id == rideId) return existing;

    // Optimistic-concurrency guard.
    if (ifMatch != null && ifMatch != current.etag) {
      throw VersionConflictException(
        message:
            'Ride $rideId has been modified (current etag ${current.etag}, expected $ifMatch)',
        statusCode: 409,
        etag: current.etag,
        currentVersion: current.version,
      );
    }

    final nextVersion = current.version + 1;
    final updated = current.copyWith(
      status: request.status ?? current.status,
      driverId: request.driverId ?? current.driverId,
      fareMinor: request.fareMinor ?? current.fareMinor,
      currency: request.currency ?? current.currency,
      version: nextVersion,
      etag: 'v$nextVersion',
      updatedAt: DateTime.now(),
    );
    _rides[rideId] = updated;
    _versions[rideId] = nextVersion;
    _idempotency[idempotencyKey] = updated;
    return updated;
  }

  @override
  Future<void> deleteRide({
    required String rideId,
    String? ifMatch,
  }) async {
    _callCount++;
    _consumeFailure();

    final current = _rides[rideId];
    if (current == null) {
      throw ClientException(
        message: 'Ride $rideId not found',
        statusCode: 404,
      );
    }
    if (ifMatch != null && ifMatch != current.etag) {
      throw VersionConflictException(
        message: 'Ride $rideId has been modified',
        statusCode: 409,
        etag: current.etag,
        currentVersion: current.version,
      );
    }
    _rides.remove(rideId);
    _idempotency.removeWhere((_, ride) => ride.id == rideId);
  }
}
