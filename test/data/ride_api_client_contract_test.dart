import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/data/api/ride_api_client.dart';

// ============================================================================
// Contract test for RideApiClient (run against the in-memory fake).
//
// These tests pin the adapter contract: idempotency keys, optimistic
// version-conflict errors, and retryable vs non-retryable error mapping.
// No real network and no credentials are used.
// ============================================================================

CreateRideRequest rideRequest({
  String riderId = 'rider_1',
  String vehicleTier = 'Bike',
}) =>
    CreateRideRequest(
      riderId: riderId,
      vehicleTier: vehicleTier,
      pickupLatitude: 24.8607,
      pickupLongitude: 67.0011,
    );

/// Retries [call] while the error is retryable, up to [maxAttempts].
/// Non-retryable errors are rethrown immediately without retrying.
Future<T> retryWhenRetryable<T>({
  required Future<T> Function() call,
  int maxAttempts = 3,
}) async {
  Object? lastError;
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      return await call();
    } on RideApiException catch (error) {
      lastError = error;
      if (!isRetryableError(error)) rethrow;
    }
  }
  throw lastError as Object;
}

void main() {
  group('RideApiClient contract (fake)', () {
    test('createRide is idempotent: the same key creates at most one ride', () async {
      final client = FakeRideApiClient();

      final first = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'create_1',
      );
      expect(first.id, isNotEmpty);
      expect(first.status, RideStatus.requested);
      expect(first.version, 1);
      expect(first.etag, 'v1');

      // Same idempotency key, even with different request details, replays
      // the previously created ride instead of duplicating it.
      final replay = await client.createRide(
        request: rideRequest(riderId: 'rider_9'),
        idempotencyKey: 'create_1',
      );
      expect(replay, first);
      expect(replay.riderId, 'rider_1');

      // A different key creates a second ride.
      final second = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'create_2',
      );
      expect(second, isNot(first));
      expect(second.id, isNot(first.id));

      expect(client.rides, hasLength(2));
      expect(client.callCount, 3);
    });

    test('getRide returns 404 for unknown rides and 304 on etag match', () async {
      final client = FakeRideApiClient();
      final ride = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'get_1',
      );

      // Unknown ride.
      try {
        await client.getRide(rideId: 'ride_unknown');
        fail('expected ClientException');
      } on ClientException catch (error) {
        expect(error.statusCode, 404);
        expect(error.isRetryable, isFalse);
      }

      // Conditional GET: matching etag is "not modified".
      try {
        await client.getRide(rideId: ride.id, ifNoneMatch: ride.etag);
        fail('expected ClientException');
      } on ClientException catch (error) {
        expect(error.statusCode, 304);
      }

      // Non-matching etag returns the ride.
      final fetched = await client.getRide(rideId: ride.id);
      expect(fetched, ride);
    });

    test('updateRide conflicts on stale version and advances on match', () async {
      final client = FakeRideApiClient();
      final ride = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'conflict_1',
      ); // version 1, etag v1

      // Optimistic update with the current etag succeeds and bumps the version.
      final updated = await client.updateRide(
        rideId: ride.id,
        request: const UpdateRideRequest(status: RideStatus.claimed),
        idempotencyKey: 'upd_1',
        ifMatch: ride.etag,
      );
      expect(updated.status, RideStatus.claimed);
      expect(updated.version, 2);
      expect(updated.etag, 'v2');
      expect(updated.id, ride.id);

      // Stale etag is rejected: no write occurs, version conflict error
      // carries the server's current version and etag.
      late final VersionConflictException conflict;
      try {
        await client.updateRide(
          rideId: ride.id,
          request: const UpdateRideRequest(status: RideStatus.completed),
          idempotencyKey: 'upd_stale',
          ifMatch: 'v1',
        );
        fail('expected VersionConflictException');
      } on VersionConflictException catch (error) {
        conflict = error;
      }
      expect(conflict.statusCode, 409);
      expect(conflict.isRetryable, isFalse);
      expect(conflict.currentVersion, 2);
      expect(conflict.etag, 'v2');

      // The ride is unchanged by the failed conflict.
      final current = await client.getRide(rideId: ride.id);
      expect(current.version, 2);
      expect(current.status, RideStatus.claimed);
    });

    test('updateRide idempotency replays an already-applied update', () async {
      final client = FakeRideApiClient();
      final ride = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'idem_create_1',
      );

      final first = await client.updateRide(
        rideId: ride.id,
        request: const UpdateRideRequest(status: RideStatus.arrived),
        idempotencyKey: 'idem_upd_1',
        ifMatch: ride.etag,
      );
      expect(first.status, RideStatus.arrived);
      expect(first.version, 2);

      // Replaying the same idempotency key returns the current ride without
      // another conflict check or version bump.
      final replay = await client.updateRide(
        rideId: ride.id,
        request: const UpdateRideRequest(status: RideStatus.completed),
        idempotencyKey: 'idem_upd_1',
        ifMatch: 'v1',
      );
      expect(replay, first);
      expect(replay.version, 2);
      expect(client.callCount, 3);
    });

    test('deleteRide conflicts on stale version and removes on match', () async {
      final client = FakeRideApiClient();
      final ride = await client.createRide(
        request: rideRequest(),
        idempotencyKey: 'del_1',
      );

      try {
        await client.deleteRide(rideId: ride.id, ifMatch: 'v0');
        fail('expected VersionConflictException');
      } on VersionConflictException catch (error) {
        expect(error.statusCode, 409);
        expect(error.currentVersion, 1);
        expect(error.isRetryable, isFalse);
      }

      await client.deleteRide(rideId: ride.id, ifMatch: ride.etag);
      try {
        await client.getRide(rideId: ride.id);
        fail('expected ClientException');
      } on ClientException catch (error) {
        expect(error.statusCode, 404);
      }
    });

    test('deleteRide unknown ride returns 404', () async {
      final client = FakeRideApiClient();
      try {
        await client.deleteRide(rideId: 'ride_missing');
        fail('expected ClientException');
      } on ClientException catch (error) {
        expect(error.statusCode, 404);
      }
    });

    test('injected transport and server failures propagate', () async {
      final client = FakeRideApiClient(
        networkFailure: NetworkException(message: 'dns failure'),
      );
      try {
        await client.createRide(request: rideRequest(), idempotencyKey: 'net_1');
        fail('expected NetworkException');
      } on NetworkException catch (error) {
        expect(error.isRetryable, isTrue);
      }

      final serverClient = FakeRideApiClient(
        serverFailure: ServerException(message: 'overloaded', statusCode: 503),
      );
      try {
        await serverClient.createRide(
          request: rideRequest(),
          idempotencyKey: 'srv_1',
        );
        fail('expected ServerException');
      } on ServerException catch (error) {
        expect(error.statusCode, 503);
        expect(error.isRetryable, isTrue);
      }
    });

    test('retryable vs non-retryable error mapping', () async {
      expect(isRetryableError(NetworkException(message: 'down')), isTrue);
      expect(isRetryableError(ServerException(message: 'x', statusCode: 503)),
          isTrue);
      expect(isRetryableError(ServerException(message: 'x', statusCode: 429)),
          isTrue);
      expect(isRetryableError(ClientException(message: 'x', statusCode: 400)),
          isFalse);
      expect(isRetryableError(ClientException(message: 'x', statusCode: 401)),
          isFalse);
      expect(isRetryableError(ClientException(message: 'x', statusCode: 403)),
          isFalse);
      expect(isRetryableError(ClientException(message: 'x', statusCode: 404)),
          isFalse);
      expect(
          isRetryableError(VersionConflictException(
                message: 'x',
                statusCode: 409,
                currentVersion: 1,
              )),
          isFalse);
      expect(isRetryableError(Exception('unknown')), isFalse);
    });

    test('retry policy retries only retryable errors', () async {
      final client = FakeRideApiClient();

      // Transient failure twice, then success: exactly 3 attempts.
      client.failNext(NetworkException(message: 'down'), count: 2);
      final ride = await retryWhenRetryable(
        call: () => client.createRide(
          request: rideRequest(),
          idempotencyKey: 'retry_1',
        ),
      );
      expect(ride.id, isNotEmpty);
      expect(client.callCount, 3);

      // Non-retryable error is rethrown immediately, no retry.
      final conflictClient = FakeRideApiClient();
      conflictClient.failNext(
        VersionConflictException(
          message: 'conflict',
          statusCode: 409,
          currentVersion: 2,
        ),
      );
      Object? error;
      try {
        await retryWhenRetryable(
          call: () => conflictClient.updateRide(
            rideId: 'ride_x',
            request: const UpdateRideRequest(status: RideStatus.completed),
            idempotencyKey: 'upd_x',
            ifMatch: 'v1',
          ),
        );
        fail('expected VersionConflictException');
      } on VersionConflictException catch (caught) {
        error = caught;
      }
      expect(error, isA<VersionConflictException>());
      expect(conflictClient.callCount, 1);

      // Retryable error that never recovers throws after maxAttempts.
      final flaky = FakeRideApiClient();
      flaky.failNext(NetworkException(message: 'down'), count: 10);
      error = null;
      try {
        await retryWhenRetryable(
          call: () => flaky.createRide(
            request: rideRequest(),
            idempotencyKey: 'retry_fail',
          ),
          maxAttempts: 3,
        );
        fail('expected NetworkException');
      } on NetworkException catch (caught) {
        error = caught;
      }
      expect(error, isA<NetworkException>());
      expect(flaky.callCount, 3);
    });
  });
}
