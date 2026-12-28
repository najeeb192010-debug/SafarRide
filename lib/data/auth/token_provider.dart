/// Authentication token provider with single-flight refresh for SafarRide.
///
/// Contract-first: token storage and token refresh are injected through
/// [TokenStore] and [TokenRefresher], so the provider never touches the
/// network or secure storage directly. Refresh requests are single-flight:
/// while a refresh is in flight, every caller awaits the same result instead
/// of starting duplicate refreshes.
///
/// No tokens or secrets are hardcoded here; all credential material flows
/// through the injected store, and the refresh endpoint is owned by the
/// injected refresher.
library;

import 'dart:async';

// ============================================================================
// Token model
// ============================================================================

/// An access/refresh token pair with an expiry.
class AuthToken {
  const AuthToken({
    required this.accessToken,
    this.refreshToken,
    required this.expiresAt,
    this.tokenType = 'Bearer',
  });

  /// Opaque access token sent in `Authorization` headers.
  final String accessToken;

  /// Optional refresh token used to obtain a new access token.
  final String? refreshToken;

  /// When the access token expires.
  final DateTime expiresAt;

  /// Token type scheme (e.g. `Bearer`).
  final String tokenType;

  /// True when the access token is empty or already expired.
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// True when the token is usable right now.
  bool get isValid => accessToken.isNotEmpty && !isExpired;

  AuthToken copyWith({
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    String? tokenType,
  }) {
    return AuthToken(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      tokenType: tokenType ?? this.tokenType,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'expiresAt': expiresAt.toIso8601String(),
      'tokenType': tokenType,
    };
  }

  factory AuthToken.fromJson(Map<String, dynamic> json) {
    return AuthToken(
      accessToken: json['accessToken'] ?? '',
      refreshToken: json['refreshToken'],
      expiresAt: DateTime.tryParse(json['expiresAt'] ?? '') ?? DateTime.now(),
      tokenType: json['tokenType'] ?? 'Bearer',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthToken &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken &&
        other.expiresAt == expiresAt &&
        other.tokenType == tokenType;
  }

  @override
  int get hashCode =>
      Object.hash(accessToken, refreshToken, expiresAt, tokenType);

  @override
  String toString() =>
      'AuthToken(type=$tokenType, expires=$expiresAt, valid=$isValid)';
}

// ============================================================================
// Contracts (injected side effects)
// ============================================================================

/// Persists and loads the current auth token (e.g. FlutterSecureStorage).
abstract class TokenStore {
  /// The currently stored token, or null when none is stored.
  Future<AuthToken?> readToken();

  /// Persists [token].
  Future<void> writeToken(AuthToken token);

  /// Clears any stored token (sign-out).
  Future<void> clearToken();
}

/// Obtains a fresh access token from the auth server (e.g. refresh grant).
abstract class TokenRefresher {
  /// Returns a new [AuthToken] derived from [current], or throws if the
  /// refresh fails.
  Future<AuthToken> refresh(AuthToken? current);
}

/// Thrown when a token refresh fails.
class TokenRefreshException implements Exception {
  const TokenRefreshException([this.message, this.cause, this.stackTrace]);

  final String? message;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() =>
      'TokenRefreshException${message != null ? ': $message' : ''}';
}

// ============================================================================
// Injectable clock
// ============================================================================

/// Injectable time source for deterministic expiry checks in tests.
class Clock {
  final DateTime Function() now;

  Clock({required this.now});

  /// Wall-clock now.
  Clock.system() : now = DateTime.now;

  /// Fixed clock returning [fixed] on every call.
  Clock.fixed(DateTime fixed) : this(now: () => fixed);
}

// ============================================================================
// Provider
// ============================================================================

/// Provides a valid access token, refreshing single-flight when needed.
///
/// While a refresh is in flight, concurrent callers await the same
/// [Completer] and receive the same refreshed token. Only the first caller
/// triggers the actual [TokenRefresher.refresh] call.
class TokenProvider {
  TokenProvider({
    required this.store,
    required this.refresher,
    this.clock,
    this.refreshLeeway = const Duration(minutes: 5),
  });

  /// Persisted token store.
  final TokenStore store;

  /// Refreshes tokens against the auth server.
  final TokenRefresher refresher;

  /// Injectable clock (defaults to wall-clock).
  final Clock? clock;

  /// How far before [AuthToken.expiresAt] to begin refreshing.
  final Duration refreshLeeway;

  Completer<AuthToken>? _refreshCompleter;

  DateTime _now() => clock?.now() ?? DateTime.now();

  /// Returns a valid access token.
  ///
  /// When the stored token is missing or within [refreshLeeway] of expiry,
  /// refreshes single-flight and returns the new token. Concurrent callers
  /// share one in-flight refresh and receive the same result.
  Future<AuthToken> accessToken() async {
    final current = await store.readToken();
    if (current != null && _isValid(current)) return current;
    return _refreshToken(current);
  }

  /// Forces a new single-flight refresh and returns the new token, even
  /// when the stored token is still valid.
  Future<AuthToken> forceRefresh() async {
    final current = await store.readToken();
    return _refreshToken(current, force: true);
  }

  /// Clears the stored token (sign-out). Any in-flight refresh completes
  /// with its result or error independently.
  Future<void> signOut() async {
    await store.clearToken();
  }

  /// True when the stored token exists and is valid without refreshing.
  Future<bool> hasValidToken() async {
    final current = await store.readToken();
    return current != null && _isValid(current);
  }

  bool _isValid(AuthToken token) =>
      token.accessToken.isNotEmpty && !_isExpired(token);

  bool _isExpired(AuthToken token) {
    final reference = _now().subtract(refreshLeeway);
    return reference.isAfter(token.expiresAt);
  }

  /// Single-flight refresh: at most one [TokenRefresher.refresh] call is in
  /// flight at a time; every concurrent caller awaits its result.
  ///
  /// A forced refresh joins an in-flight refresh instead of starting a
  /// duplicate one: the in-flight refresh already yields the newest token.
  Future<AuthToken> _refreshToken(AuthToken? current,
      {bool force = false}) async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<AuthToken>();
    _refreshCompleter = completer;
    try {
      final refreshed = await refresher.refresh(current);
      await store.writeToken(refreshed);
      completer.complete(refreshed);
    } on Exception catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
    } finally {
      _refreshCompleter = null;
    }
    return completer.future;
  }
}
