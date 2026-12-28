/// Real [RideApiClient] implementation over an injected HTTP transport.
///
/// Adapts the domain [RideApiClient] contract to an HTTP backend without
/// hardcoding any endpoint, credential, or secret:
///
///   * the base URL and the HTTP transport are injected;
///   * the access token comes from the injected [TokenProvider] and is sent
///     as `Authorization: Bearer <token>`;
///   * idempotency keys are sent as `X-Idempotency-Key`;
///   * optimistic-concurrency guards are sent as `If-Match` /
///     `If-None-Match`;
///   * a `401` triggers a single-flight token refresh (via
///     [TokenProvider.forceRefresh]) and exactly one replay of the failing
///     request; a refresh failure or a still-unauthorized replay surfaces a
///     session-expiry [ClientException];
///   * HTTP status codes are mapped to domain errors: `409` →
///     [VersionConflictException], `429`/`5xx` → [ServerException],
///     transport failures → [NetworkException], other `4xx` →
///     [ClientException].
///
/// No API keys, endpoints, or `google-services.json` material is embedded
/// here; transport configuration is supplied at construction.
library;

import 'dart:async';
import 'dart:convert';

import 'package:safarride/data/auth/token_provider.dart';
import 'ride_api_client.dart';

// ============================================================================
// HTTP transport abstraction (injected)
// ============================================================================

/// Minimal HTTP client abstraction injected into [HttpRideApiClient].
///
/// Implementations may wrap `package:http`, Dio, or a test stub. The domain
/// layer depends only on this abstraction, never on a concrete transport or
/// on platform plugins.
abstract class RideHttpClient {
  /// Sends [request] and returns the server's [RideHttpResponse].
  Future<RideHttpResponse> send(RideHttpRequest request);
}

/// An outbound HTTP request.
class RideHttpRequest {
  const RideHttpRequest({
    required this.method,
    required this.url,
    this.headers = const {},
    this.body,
  });

  /// HTTP method, e.g. `GET`, `POST`, `PATCH`, `DELETE`.
  final String method;

  /// Absolute request URL.
  final Uri url;

  /// Request headers (transport implementations may add or override).
  final Map<String, String> headers;

  /// Request body, JSON-encoded by the transport when it is a map or string.
  final Object? body;

  @override
  String toString() => '$method $url${headers.isNotEmpty ? ' $headers' : ''}';
}

/// An HTTP response received from the transport.
class RideHttpResponse {
  const RideHttpResponse({
    required this.statusCode,
    this.headers = const {},
    this.body,
  });

  /// HTTP status code.
  final int statusCode;

  /// Response headers (lower-cased names are recommended).
  final Map<String, String> headers;

  /// Response body as a string when the transport provides one.
  final String? body;

  @override
  String toString() => 'HTTP $statusCode${body == null ? '' : ': $body'}';
}

// ============================================================================
// Concrete implementation
// ============================================================================

/// Real [RideApiClient] over [RideHttpClient] with auth, idempotency and
/// precondition support.
class HttpRideApiClient implements RideApiClient {
  HttpRideApiClient({
    required this.baseUrl,
    required this.httpClient,
    required this.tokenProvider,
  }) : _baseNoTrailingSlash = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  /// Base URL for all requests (injected; never hardcoded).
  @override
  final String baseUrl;

  /// Transport used to send requests.
  final RideHttpClient httpClient;

  /// Source of the access token sent on every request.
  final TokenProvider tokenProvider;

  /// Base URL with any trailing slash stripped, so paths are appended
  /// predictably (avoids `Uri.resolve` replacing the whole path).
  final String _baseNoTrailingSlash;

  @override
  Future<Ride> getRide({
    required String rideId,
    String? ifNoneMatch,
  }) async {
    return _request<Ride>(
      method: 'GET',
      url: _rideUrl(rideId),
      headers: <String, String>{
        if (ifNoneMatch != null) 'If-None-Match': ifNoneMatch,
      },
      decode: (body) {
        if (body == null || body is! Map) {
          throw ClientException(
            message: 'GET rides/$rideId returned an invalid response body',
            statusCode: 200,
          );
        }
        return Ride.fromJson(body as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Ride> createRide({
    required CreateRideRequest request,
    required String idempotencyKey,
  }) async {
    return _request<Ride>(
      method: 'POST',
      url: _ridesUrl,
      headers: <String, String>{
        'X-Idempotency-Key': idempotencyKey,
      },
      body: _encodeCreateRide(request),
      decode: (body) {
        if (body == null || body is! Map) {
          throw ClientException(
            message: 'POST rides returned an invalid response body',
            statusCode: 201,
          );
        }
        return Ride.fromJson(body as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<Ride> updateRide({
    required String rideId,
    required UpdateRideRequest request,
    required String idempotencyKey,
    String? ifMatch,
  }) async {
    return _request<Ride>(
      method: 'PATCH',
      url: _rideUrl(rideId),
      headers: <String, String>{
        'X-Idempotency-Key': idempotencyKey,
        if (ifMatch != null) 'If-Match': ifMatch,
      },
      body: _encodeUpdateRide(request),
      decode: (body) {
        if (body == null || body is! Map) {
          throw ClientException(
            message: 'PATCH rides/$rideId returned an invalid response body',
            statusCode: 200,
          );
        }
        return Ride.fromJson(body as Map<String, dynamic>);
      },
    );
  }

  @override
  Future<void> deleteRide({
    required String rideId,
    String? ifMatch,
  }) async {
    await _request<Object?>(
      method: 'DELETE',
      url: _rideUrl(rideId),
      headers: <String, String>{
        if (ifMatch != null) 'If-Match': ifMatch,
      },
      decode: (_) => null,
    );
  }

  // -----------------------------------------------------------------------
  // Request pipeline
  // -----------------------------------------------------------------------

  Uri get _ridesUrl => Uri.parse('$_baseNoTrailingSlash/rides');

  Uri _rideUrl(String rideId) =>
      Uri.parse('$_baseNoTrailingSlash/rides/${Uri.encodeComponent(rideId)}');

  /// Sends one request, attaching `Authorization: Bearer <token>`, mapping
  /// HTTP errors, and replaying once after a single-flight refresh on `401`.
  Future<T> _request<T>({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    Object? body,
    required T Function(Object? body) decode,
  }) async {
    final baseHeaders = <String, String>{}
      ..addAll(headers)
      ..addAll(<String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      });

    final request = RideHttpRequest(
      method: method,
      url: url,
      headers: baseHeaders,
      body: body == null ? null : _encodeBody(body),
    );

    // First attempt with the current valid access token.
    final token = await tokenProvider.accessToken();
    final response =
        await _send(request.withBearerToken(token.accessToken));

    if (response.statusCode == 401) {
      // Single-flight refresh (shared by concurrent 401s) and one replay.
      final refreshed = await _refreshOnce();
      final replay = await _send(
        request.withBearerToken(refreshed.accessToken),
      );
      return _decode(replay, decode);
    }

    return _decode(response, decode);
  }

  /// Refreshes the access token single-flight, or throws a session-expiry
  /// [ClientException] when refresh fails.
  ///
  /// [TokenProvider.forceRefresh] already shares one in-flight refresh
  /// between concurrent callers and clears its flight on failure, so a
  /// subsequent request retries instead of staying stuck on a failed
  /// completer.
  Future<AuthToken> _refreshOnce() async {
    try {
      return await tokenProvider.forceRefresh();
    } on TokenRefreshException catch (error) {
      throw ClientException(
        message:
            'Session expired: token refresh failed${error.message == null ? '' : ': ${error.message}'}',
        statusCode: 401,
      );
    } on RideApiException {
      rethrow;
    } catch (error) {
      throw ClientException(
        message: 'Session expired: token refresh failed ($error)',
        statusCode: 401,
      );
    }
  }

  /// Sends a transport request, wrapping transport failures (DNS, socket,
  /// timeout, ...) in a retryable [NetworkException].
  Future<RideHttpResponse> _send(RideHttpRequest request) async {
    try {
      return await httpClient.send(request);
    } on Exception catch (error, stackTrace) {
      throw NetworkException(
        message:
            'Transport failure sending ${request.method} ${request.url}: $error',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Encodes a request body map as JSON.
  static String _encodeBody(Object body) {
    if (body is String) return body;
    return jsonEncode(body);
  }

  /// Decodes a successful response, mapping non-success status codes to
  /// domain errors. A `204` with no body decodes to `null`.
  T _decode<T>(RideHttpResponse response, T Function(Map<String, dynamic>?) decode) {
    final statusCode = response.statusCode;

    switch (statusCode) {
      case 304:
        throw ClientException(
          message: 'Resource not modified',
          statusCode: 304,
        );
      case 409:
        final body = _asMap(_decodeJson(response.body));
        throw VersionConflictException(
          message: 'Version conflict (HTTP 409)',
          statusCode: 409,
          etag: body?['etag'] as String?,
          currentVersion: body?['version'] as int?,
        );
      case 429:
      case >= 500:
        throw ServerException(
          message: 'Server error (HTTP $statusCode)${_bodySnippet(response.body)}',
          statusCode: statusCode,
        );
      case >= 400:
        throw ClientException(
          message: 'Client error (HTTP $statusCode)${_bodySnippet(response.body)}',
          statusCode: statusCode,
        );
    }

    if (statusCode < 200 || statusCode >= 300) {
      throw ClientException(
        message: 'Unexpected HTTP $statusCode${_bodySnippet(response.body)}',
        statusCode: statusCode,
      );
    }

    return decode(_decodeJson(response.body));
  }

  static String? _bodySnippet(String? body) {
    if (body == null || body.isEmpty) return '';
    return body.length > 120 ? ' body=${body.substring(0, 120)}...' : ' body=$body';
  }

  dynamic _decodeJson(String? body) {
    if (body == null || body.isEmpty) return null;
    return jsonDecode(body);
  }

  static Map<String, dynamic>? _asMap(dynamic value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  static Map<String, dynamic> _encodeCreateRide(CreateRideRequest request) =>
      <String, dynamic>{
        'riderId': request.riderId,
        'vehicleTier': request.vehicleTier,
        'pickupLatitude': request.pickupLatitude,
        'pickupLongitude': request.pickupLongitude,
        if (request.destinationLatitude != null)
          'destinationLatitude': request.destinationLatitude,
        if (request.destinationLongitude != null)
          'destinationLongitude': request.destinationLongitude,
        if (request.metadata != null) 'metadata': request.metadata,
      };

  static Map<String, dynamic> _encodeUpdateRide(UpdateRideRequest request) =>
      <String, dynamic>{}
        ..addAll(<String, dynamic>{
          if (request.status != null) 'status': request.status?.name,
          if (request.driverId != null) 'driverId': request.driverId,
          if (request.fareMinor != null) 'fareMinor': request.fareMinor,
          if (request.currency != null) 'currency': request.currency,
        });
}

/// Extension carrying the bearer token into a request without mutating it.
extension _BearerToken on RideHttpRequest {
  RideHttpRequest withBearerToken(String accessToken) => RideHttpRequest(
        method: method,
        url: url,
        headers: <String, String>{...headers, 'Authorization': 'Bearer $accessToken'},
        body: body,
      );
}
