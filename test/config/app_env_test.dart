import 'package:flutter_test/flutter_test.dart';
import 'package:safarride/config/app_env.dart';

// ============================================================================
// Track E — AppEnv configuration tests.
//
// Deterministic: every case is exercised through AppEnv.parse with explicit
// raw strings, so no real --dart-define, environment variable, or secret is
// required. Zero secrets or credentials are asserted or hardcoded here.
// ============================================================================

void main() {
  group('AppEnvironment parsing', () {
    test('defaults to dev when APP_ENV is empty', () {
      final env = AppEnv.parse(
        rawEnv: '',
        rawApiBaseUrl: 'https://api.safarride.example',
      );
      expect(env.environment, AppEnvironment.dev);
    });

    test('parses dev case-insensitively with surrounding whitespace', () {
      for (final raw in const <String>['dev', ' Dev ', 'DEV', 'dEv']) {
        final env = AppEnv.parse(
          rawEnv: raw,
          rawApiBaseUrl: 'https://api.safarride.example',
        );
        expect(env.environment, AppEnvironment.dev, reason: 'raw: $raw');
      }
    });

    test('parses staging case-insensitively', () {
      final env = AppEnv.parse(
        rawEnv: 'STAGING',
        rawApiBaseUrl: 'https://api.staging.safarride.example',
      );
      expect(env.environment, AppEnvironment.staging);
    });

    test('parses prod case-insensitively', () {
      final env = AppEnv.parse(
        rawEnv: 'prod',
        rawApiBaseUrl: 'https://api.safarride.example',
      );
      expect(env.environment, AppEnvironment.prod);
    });

    test('rejects unknown environment values with an explicit error', () {
      for (final raw in const <String>['production', 'development', 'test', 'unknown']) {
        expect(
          () => AppEnv.parse(rawEnv: raw, rawApiBaseUrl: 'https://api.example'),
          throwsA(
            isA<ArgumentError>()
                .having((e) => e.message, 'message', contains('Unknown environment')),
          ),
        );
      }
    });
  });

  group('API_BASE_URL validation', () {
    test('accepts a valid https URL in prod', () {
      final env = AppEnv.parse(
        rawEnv: 'prod',
        rawApiBaseUrl: 'https://api.safarride.example/v1',
      );
      expect(env.apiBaseUrl, Uri.parse('https://api.safarride.example/v1'));
    });

    test('accepts http and https URLs in staging', () {
      final http = AppEnv.parse(
        rawEnv: 'staging',
        rawApiBaseUrl: 'http://api.staging.safarride.example',
      );
      expect(http.apiBaseUrl.scheme, 'http');

      final https = AppEnv.parse(
        rawEnv: 'staging',
        rawApiBaseUrl: 'https://api.staging.safarride.example',
      );
      expect(https.apiBaseUrl.scheme, 'https');
    });

    test('rejects http:// in prod', () {
      expect(
        () => AppEnv.parse(
          rawEnv: 'prod',
          rawApiBaseUrl: 'http://api.safarride.example',
        ),
        throwsA(
          isA<ArgumentError>()
              .having((e) => e.message, 'message', contains('https scheme in production')),
        ),
      );
    });

    test('rejects empty API_BASE_URL in every environment', () {
      for (final rawEnv in const <String>['dev', 'staging', 'prod']) {
        expect(
          () => AppEnv.parse(rawEnv: rawEnv, rawApiBaseUrl: ''),
          throwsA(isA<ArgumentError>().having((e) => e.message, 'message', contains('must not be empty'))),
        );
      }
    });

    test('rejects whitespace-only API_BASE_URL', () {
      expect(
        () => AppEnv.parse(rawEnv: 'dev', rawApiBaseUrl: '   '),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects malformed URIs', () {
      for (final bad in const <String>['not-a-url', '://missing-scheme', 'ht t p://bad', '']) {
        expect(
          () => AppEnv.parse(rawEnv: 'dev', rawApiBaseUrl: bad),
          throwsA(isA<ArgumentError>()),
        );
      }
    });

    test('rejects URIs without a host', () {
      expect(
        () => AppEnv.parse(
          rawEnv: 'dev',
          rawApiBaseUrl: 'https://',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects URIs without a scheme', () {
      expect(
        () => AppEnv.parse(
          rawEnv: 'dev',
          rawApiBaseUrl: 'api.safarride.example',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('allows http://localhost in dev when explicitly provided', () {
      final env = AppEnv.parse(
        rawEnv: 'dev',
        rawApiBaseUrl: 'http://localhost:8080',
      );
      expect(env.apiBaseUrl, Uri.parse('http://localhost:8080'));
    });

    test('allows http://127.0.0.1 in dev when explicitly provided', () {
      final env = AppEnv.parse(
        rawEnv: 'dev',
        rawApiBaseUrl: 'http://127.0.0.1:8080',
      );
      expect(env.apiBaseUrl, Uri.parse('http://127.0.0.1:8080'));
    });

    test('rejects http://localhost in staging and prod', () {
      for (final rawEnv in const <String>['staging', 'prod']) {
        expect(
          () => AppEnv.parse(
            rawEnv: rawEnv,
            rawApiBaseUrl: 'http://localhost:8080',
          ),
          throwsA(
            isA<ArgumentError>()
                .having((e) => e.message, 'message', contains('only allowed in the dev')),
          ),
        );
      }
    });

    test('allows https://localhost in prod (https + non-empty host)', () {
      final env = AppEnv.parse(
        rawEnv: 'prod',
        rawApiBaseUrl: 'https://localhost:8443',
      );
      expect(env.apiBaseUrl.scheme, 'https');
      expect(env.apiBaseUrl.host, 'localhost');
    });
  });

  group('timeout validation and defaults', () {
    test('uses connect 10s and receive 15s defaults', () {
      final env = AppEnv.parse(
        rawEnv: 'dev',
        rawApiBaseUrl: 'https://api.safarride.example',
      );
      expect(env.connectTimeout, const Duration(seconds: 10));
      expect(env.receiveTimeout, const Duration(seconds: 15));
    });

    test('accepts explicitly supplied positive timeouts', () {
      final env = AppEnv.parse(
        rawEnv: 'prod',
        rawApiBaseUrl: 'https://api.safarride.example',
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 20),
      );
      expect(env.connectTimeout, const Duration(seconds: 5));
      expect(env.receiveTimeout, const Duration(seconds: 20));
    });

    test('rejects zero connect timeout', () {
      expect(
        () => AppEnv.parse(
          rawEnv: 'dev',
          rawApiBaseUrl: 'https://api.safarride.example',
          connectTimeout: Duration.zero,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects negative receive timeout', () {
      expect(
        () => AppEnv.parse(
          rawEnv: 'dev',
          rawApiBaseUrl: 'https://api.safarride.example',
          receiveTimeout: const Duration(seconds: -1),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('no-secret defaults and immutability', () {
    test('contains no hardcoded credentials or API keys', () {
      final env = AppEnv.parse(
        rawEnv: 'prod',
        rawApiBaseUrl: 'https://api.safarride.example',
      );
      expect(env.environment, AppEnvironment.prod);
      expect(env.apiBaseUrl.scheme, 'https');
      // No token / key / password material is ever present in AppEnv.
      expect(env.toString(), isNot(contains('password')));
      expect(env.toString(), isNot(contains('token')));
      expect(env.toString(), isNot(contains('apiKey')));
    });

    test('supports equality and hashCode', () {
      final a = AppEnv.parse(
        rawEnv: 'dev',
        rawApiBaseUrl: 'https://api.safarride.example',
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      );
      final b = AppEnv.parse(
        rawEnv: 'dev',
        rawApiBaseUrl: 'https://api.safarride.example',
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      );
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });
  });
}
