/// Environment configuration for SafarRide.
///
/// Centralizes the parsed `APP_ENV` / `API_BASE_URL` resolution and timeout
/// defaults so the release build can be wired deterministically through
/// `--dart-define=APP_ENV=...` and `--dart-define=API_BASE_URL=...` without
/// any hardcoded endpoints, secrets, or credentials.
///
/// No API keys, signing material, or Firebase configuration is stored here;
/// those are injected at CI/build time only (see `docs/pro-release-wiring.md`).
library;

import 'dart:core';

/// The environment the app is running in.
enum AppEnvironment {
  dev,
  staging,
  prod,
}

/// Default timeouts used when none are supplied.
const Duration _kDefaultConnectTimeout = Duration(seconds: 10);
const Duration _kDefaultReceiveTimeout = Duration(seconds: 15);

/// Parses the raw `APP_ENV` value strictly.
///
/// Returns `AppEnvironment.dev` when the value is empty/absent (the default),
/// and throws an [ArgumentError] with an explicit message for any unknown
/// value. Case-insensitive; surrounding whitespace is trimmed.
AppEnvironment _parseEnvironment(String raw) {
  final value = raw.trim().toLowerCase();
  switch (value) {
    case '':
      return AppEnvironment.dev;
    case 'dev':
      return AppEnvironment.dev;
    case 'staging':
      return AppEnvironment.staging;
    case 'prod':
      return AppEnvironment.prod;
    default:
      throw ArgumentError.value(
        raw,
        'APP_ENV',
        'Unknown environment "$raw". Expected one of: dev, staging, prod.',
      );
  }
}

/// Returns `true` when [host] is a loopback host that is only permitted over
/// plain HTTP in the `dev` environment.
bool _isLoopbackHost(String host) => host == 'localhost' || host == '127.0.0.1';

/// Immutable environment configuration resolved at build time.
///
/// Instances are created through [AppEnv.fromDartDefines] (CI/release builds)
/// or [AppEnv.parse] (deterministic unit tests).
class AppEnv {
  /// The environment (`dev`, `staging`, or `prod`).
  final AppEnvironment environment;

  /// The absolute base URL for all API requests.
  final Uri apiBaseUrl;

  /// Connect timeout for outbound HTTP requests (default 10s).
  final Duration connectTimeout;

  /// Receive timeout for outbound HTTP requests (default 15s).
  final Duration receiveTimeout;

  const AppEnv._({
    required this.environment,
    required this.apiBaseUrl,
    required this.connectTimeout,
    required this.receiveTimeout,
  });

  /// Builds configuration from `--dart-define` values passed to the Flutter
  /// tool: `APP_ENV` (defaults to `dev`) and `API_BASE_URL` (required).
  ///
  /// Throws an [ArgumentError] when `APP_ENV` is unknown or `API_BASE_URL` is
  /// empty / malformed / disallowed for the environment. This is the fail-fast
  /// entry point used by release builds.
  factory AppEnv.fromDartDefines() {
    final rawEnv = const String.fromEnvironment('APP_ENV');
    final rawApi = const String.fromEnvironment('API_BASE_URL');
    return AppEnv.parse(
      rawEnv: rawEnv.isEmpty ? 'dev' : rawEnv,
      rawApiBaseUrl: rawApi,
    );
  }

  /// Parses configuration from raw strings for deterministic unit testing.
  ///
  /// * `rawEnv` — the `APP_ENV` value; empty defaults to `dev`; unknown values
  ///   fail fast with an explicit [ArgumentError].
  /// * `rawApiBaseUrl` — the `API_BASE_URL` value; must be a non-empty,
  ///   well-formed absolute URI allowed for [environment].
  /// * `connectTimeout` / `receiveTimeout` — optional positive timeouts
  ///   (defaults 10s / 15s). Zero or negative values throw.
  ///
  /// Environment rules:
  /// - `prod`: `https` scheme and a non-empty host are required; `http://`,
  ///   missing host, malformed URIs, and empty URLs are rejected.
  /// - `dev`: `http://localhost` and `http://127.0.0.1` are allowed only when
  ///   explicitly provided; otherwise a valid absolute URI (scheme + host) is
  ///   required.
  /// - `staging`: a valid absolute URI (scheme + host) is required.
  factory AppEnv.parse({
    required String rawEnv,
    required String rawApiBaseUrl,
    Duration? connectTimeout,
    Duration? receiveTimeout,
  }) {
    final environment = _parseEnvironment(rawEnv);
    final apiBaseUrl = _parseApiBaseUrl(rawApiBaseUrl, environment);

    return AppEnv._(
      environment: environment,
      apiBaseUrl: apiBaseUrl,
      connectTimeout: _validateTimeout(
        connectTimeout,
        _kDefaultConnectTimeout,
        'connectTimeout',
      ),
      receiveTimeout: _validateTimeout(
        receiveTimeout,
        _kDefaultReceiveTimeout,
        'receiveTimeout',
      ),
    );
  }

  /// Parses and validates `rawApiBaseUrl` against the rules for [environment].
  static Uri _parseApiBaseUrl(String raw, AppEnvironment environment) {
    final url = raw.trim();

    if (url.isEmpty) {
      throw ArgumentError('API_BASE_URL must not be empty.');
    }

    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.isAbsolute ||
        uri.scheme.isEmpty ||
        uri.host.isEmpty) {
      throw ArgumentError(
        'API_BASE_URL must be an absolute URI with a scheme and host: $url',
      );
    }

    final isLoopbackHttp =
        _isLoopbackHost(uri.host) && uri.scheme == 'http';

    // Plain-HTTP loopback is only allowed in dev, and only when explicitly
    // provided.
    if (isLoopbackHttp && environment != AppEnvironment.dev) {
      throw ArgumentError(
        'http://localhost / http://127.0.0.1 is only allowed in the dev '
        'environment: $url',
      );
    }

    // Production requires https.
    if (environment == AppEnvironment.prod && uri.scheme != 'https') {
      throw ArgumentError(
        'API_BASE_URL must use the https scheme in production: $url',
      );
    }

    return uri;
  }

  /// Returns [value] when positive, otherwise throws [ArgumentError].
  static Duration _validateTimeout(
    Duration? value,
    Duration defaultValue,
    String name,
  ) {
    final timeout = value ?? defaultValue;
    if (timeout.isNegative || timeout.inMilliseconds <= 0) {
      throw ArgumentError(
        '$name must be a positive duration, got ${timeout.inMilliseconds}ms.',
      );
    }
    return timeout;
  }

  @override
  String toString() =>
      'AppEnv(environment: ${environment.name}, apiBaseUrl: $apiBaseUrl, '
      'connectTimeout: ${connectTimeout.inMilliseconds}ms, '
      'receiveTimeout: ${receiveTimeout.inMilliseconds}ms)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppEnv &&
          runtimeType == other.runtimeType &&
          environment == other.environment &&
          apiBaseUrl == other.apiBaseUrl &&
          connectTimeout == other.connectTimeout &&
          receiveTimeout == other.receiveTimeout;

  @override
  int get hashCode =>
      Object.hash(
        environment,
        apiBaseUrl,
        connectTimeout,
        receiveTimeout,
      );
}
