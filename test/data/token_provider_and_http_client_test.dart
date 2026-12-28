import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/data/api/http_ride_api_client.dart';
import 'package:safarride/data/api/ride_api_client.dart';
import 'package:safarride/data/auth/token_provider.dart';

// ============================================================================
// Integration tests for TokenProvider + HttpRideApiClient.
//
// No real network and no credentials: the transport, token store and token
// refresher are all injected fakes.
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

Ride expectedRide({String id = 'ride_1'}) => Ride(
      id: id,
      riderId: 'rider_1',
      driverId: null,
      status: RideStatus.requested,
      version: 1,
      etag: 'v1',
      fareMinor: 1500,
      currency: 'PKR',
      createdAt: DateTime(2026, 1, 1, 10, 0),
      updatedAt: DateTime(2026, 1, 1, 10, 5),
    );

final _kValidToken = AuthToken(
  accessToken: 'token_v1',
  expiresAt: DateTime(2099),
);

final _kRefreshedToken = AuthToken(
  accessToken: 'token_v2',
  expiresAt: DateTime(2099),
);

/// Persisted token store fake.
class FakeTokenStore implements TokenStore {
  FakeTokenStore([this.token]);

  AuthToken? token;
  AuthToken? lastWritten;
  int clearCount = 0;

  @override
  Future<AuthToken?> readToken() async => token;

  @override
  Future<void> writeToken(AuthToken token) async {
    lastWritten = token;
    this.token = token;
  }

  @override
  Future<void> clearToken() async => clearCount++;
}

/// Token refresher fake.
class FakeTokenRefresher implements TokenRefresher {
  FakeTokenRefresher({this.refreshedToken, this.error});

  int callCount = 0;
  AuthToken? lastInput;
  final AuthToken? refreshedToken;
  final Exception? error;

  @override
  Future<AuthToken> refresh(AuthToken? current) async {
    callCount++;
    lastInput = current;
    if (error != null) throw error!;
    return refreshedToken ?? _kRefreshedToken;
  }
}

/// HTTP transport fake: queues canned responses per '$method $url' and
/// records every request sent (headers and body included).
class FakeHttpClient implements RideHttpClient {
  FakeHttpClient({this.routes = const {}, this.failWith});

  final Map<String, List<RideHttpResponse>> routes;
  final Exception? failWith;
  final List<RideHttpRequest> sent = <RideHttpRequest>[];

  @override
  Future<RideHttpResponse> send(RideHttpRequest request) async {
    sent.add(request);
    if (failWith != null) throw failWith!;
    final key = '${request.method} ${request.url}';
    final queue = routes[key];
    if (queue != null && queue.isNotEmpty) return queue.removeAt(0);
    return const RideHttpResponse(statusCode: 200, body: '{}');
  }
}

HttpRideApiClient httpClient({
  required FakeHttpClient http,
  required FakeTokenStore store,
  required FakeTokenRefresher refresher,
  String baseUrl = 'https://api.safarride.test/v1',
}) {
  return HttpRideApiClient(
    baseUrl: baseUrl,
    httpClient: http,
    tokenProvider: TokenProvider(store: store, refresher: refresher),
  );
}

void main() {
  group('TokenProvider + HttpRideApiClient integration', () {
    test(
      'concurrent 401s share one single-flight refresh and replay once',
      () async {
        final http = FakeHttpClient(routes: {
          'GET https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 401),
            const RideHttpResponse(statusCode: 401),
            const RideHttpResponse(statusCode: 401),
            RideHttpResponse(
              statusCode: 200,
              body: jsonEncode(expectedRide().toJson()),
            ),
            RideHttpResponse(
              statusCode: 200,
              body: jsonEncode(expectedRide().toJson()),
            ),
            RideHttpResponse(
              statusCode: 200,
              body: jsonEncode(expectedRide().toJson()),
            ),
          ],
        });
        final store = FakeTokenStore(_kValidToken);
        final refresher = FakeTokenRefresher(refreshedToken: _kRefreshedToken);
        final client = httpClient(
          http: http,
          store: store,
          refresher: refresher,
        );

        final results = await Future.wait(<Future<Ride>>[
          client.getRide(rideId: 'ride_1'),
          client.getRide(rideId: 'ride_1'),
          client.getRide(rideId: 'ride_1'),
        ]);

        for (final ride in results) {
          expect(ride, expectedRide());
        }

        // One refresh shared by all concurrent callers.
        expect(refresher.callCount, 1);
        expect(refresher.lastInput, _kValidToken);

        // Three initial attempts plus exactly one replay each.
        expect(http.sent, hasLength(6));

        // Authorization on every request: v1 on first attempts, v2 on replays.
        expect(
          http.sent.where((r) => r.headers['Authorization'] == 'Bearer token_v1'),
          hasLength(3),
        );
        expect(
          http.sent.where((r) => r.headers['Authorization'] == 'Bearer token_v2'),
          hasLength(3),
        );
        expect(
          http.sent.every((r) => r.headers.containsKey('Authorization')),
          isTrue,
        );
      },
    );

    test(
      'refresh failure surfaces session expiry and clears the flight',
      () async {
        final http = FakeHttpClient(routes: {
          'GET https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 401),
            const RideHttpResponse(statusCode: 401),
          ],
        });
        final store = FakeTokenStore(_kValidToken);
        final refresher = FakeTokenRefresher(
          error: TokenRefreshException('refresh failed'),
        );
        final client = httpClient(
          http: http,
          store: store,
          refresher: refresher,
        );

        // First attempt: 401 -> forced refresh fails -> session-expiry error.
        try {
          await client.getRide(rideId: 'ride_1');
          fail('expected ClientException');
        } on ClientException catch (error) {
          expect(error.statusCode, 401);
          expect(error.isRetryable, isFalse);
          expect(error.message, contains('Session expired'));
        }

        // The flight was cleared: the next request retries the refresh
        // instead of being stuck on the failed completer.
        try {
          await client.getRide(rideId: 'ride_1');
          fail('expected ClientException');
        } on ClientException catch (error) {
          expect(error.statusCode, 401);
          expect(error.message, contains('Session expired'));
        }

        // Refresh was attempted once per request; no token was persisted.
        expect(refresher.callCount, 2);
        expect(store.lastWritten, isNull);
      },
    );

    test(
      '409 conflict, 429/5xx server errors, 404 and network errors map correctly',
      () async {
        final store = FakeTokenStore(_kValidToken);
        final refresher = FakeTokenRefresher();
        final conflictBody = jsonEncode(<String, dynamic>{
          'etag': 'v2',
          'version': 2,
        });

        // 409 -> VersionConflictException carrying the server's etag/version.
        var http = FakeHttpClient(routes: {
          'PATCH https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            RideHttpResponse(statusCode: 409, body: conflictBody),
          ],
        });
        var client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.updateRide(
            rideId: 'ride_1',
            request: const UpdateRideRequest(status: RideStatus.completed),
            idempotencyKey: 'upd_conflict',
            ifMatch: 'v1',
          );
          fail('expected VersionConflictException');
        } on VersionConflictException catch (error) {
          expect(error.statusCode, 409);
          expect(error.isRetryable, isFalse);
          expect(error.etag, 'v2');
          expect(error.currentVersion, 2);
        }

        // 429 -> ServerException, retryable.
        http = FakeHttpClient(routes: {
          'POST https://api.safarride.test/v1/rides': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 429, body: 'too many requests'),
          ],
        });
        client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.createRide(
            request: rideRequest(),
            idempotencyKey: 'idem_429',
          );
          fail('expected ServerException');
        } on ServerException catch (error) {
          expect(error.statusCode, 429);
          expect(error.isRetryable, isTrue);
        }

        // 500 -> ServerException, retryable.
        http = FakeHttpClient(routes: {
          'GET https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 500, body: 'boom'),
          ],
        });
        client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.getRide(rideId: 'ride_1');
          fail('expected ServerException');
        } on ServerException catch (error) {
          expect(error.statusCode, 500);
          expect(error.isRetryable, isTrue);
        }

        // 404 -> ClientException, not retryable.
        http = FakeHttpClient(routes: {
          'GET https://api.safarride.test/v1/rides/ride_missing': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 404, body: 'not found'),
          ],
        });
        client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.getRide(rideId: 'ride_missing');
          fail('expected ClientException');
        } on ClientException catch (error) {
          expect(error.statusCode, 404);
          expect(error.isRetryable, isFalse);
        }

        // Transport failure -> NetworkException, retryable.
        http = FakeHttpClient(failWith: Exception('socket failure'));
        client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.getRide(rideId: 'ride_1');
          fail('expected NetworkException');
        } on NetworkException catch (error) {
          expect(error.isRetryable, isTrue);
          expect(error.cause, isNotNull);
        }
      },
    );

    test(
      '304 on conditional GET maps to ClientException',
      () async {
        final store = FakeTokenStore(_kValidToken);
        final refresher = FakeTokenRefresher();
        final http = FakeHttpClient(routes: {
          'GET https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 304),
          ],
        });
        final client = httpClient(http: http, store: store, refresher: refresher);
        try {
          await client.getRide(rideId: 'ride_1', ifNoneMatch: 'v1');
          fail('expected ClientException');
        } on ClientException catch (error) {
          expect(error.statusCode, 304);
        }
      },
    );

    test(
      'Authorization, X-Idempotency-Key, If-Match and If-None-Match headers are forwarded',
      () async {
        final created = expectedRide(id: 'ride_7');
        final http = FakeHttpClient(routes: {
          'POST https://api.safarride.test/v1/rides': <RideHttpResponse>[
            RideHttpResponse(statusCode: 201, body: jsonEncode(created.toJson())),
          ],
          'GET https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 200, body: '{}'),
          ],
          'PATCH https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 200, body: '{}'),
          ],
          'DELETE https://api.safarride.test/v1/rides/ride_1': <RideHttpResponse>[
            const RideHttpResponse(statusCode: 204, body: ''),
          ],
        });
        final store = FakeTokenStore(_kValidToken);
        final refresher = FakeTokenRefresher();
        final client = httpClient(http: http, store: store, refresher: refresher);

        // createRide forwards idempotency key and auth.
        await client.createRide(
          request: rideRequest(),
          idempotencyKey: 'idem_create_1',
        );
        final createReq = http.sent.firstWhere((r) => r.method == 'POST');
        expect(createReq.headers['Authorization'], 'Bearer token_v1');
        expect(createReq.headers['X-Idempotency-Key'], 'idem_create_1');
        expect(createReq.headers['Content-Type'], 'application/json');
        expect(jsonDecode(createReq.body as String)['riderId'], 'rider_1');

        // Conditional GET forwards If-None-Match.
        await client.getRide(rideId: 'ride_1', ifNoneMatch: 'v1');
        final getReq = http.sent.firstWhere((r) => r.method == 'GET');
        expect(getReq.headers['If-None-Match'], 'v1');
        expect(getReq.headers['Authorization'], 'Bearer token_v1');

        // Optimistic update forwards idempotency key and If-Match.
        await client.updateRide(
          rideId: 'ride_1',
          request: const UpdateRideRequest(status: RideStatus.arrived),
          idempotencyKey: 'idem_upd_1',
          ifMatch: 'v1',
        );
        final updReq = http.sent.firstWhere((r) => r.method == 'PATCH');
        expect(updReq.headers['X-Idempotency-Key'], 'idem_upd_1');
        expect(updReq.headers['If-Match'], 'v1');

        // Conditional DELETE forwards If-Match.
        await client.deleteRide(rideId: 'ride_1', ifMatch: 'v1');
        final delReq = http.sent.firstWhere((r) => r.method == 'DELETE');
        expect(delReq.headers['If-Match'], 'v1');
      },
    );
  });
}
