import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_theme.dart';
import '../models/user_model.dart';
import '../routes.dart';

class AuthProvider extends ChangeNotifier {
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _error;
  User? _currentUser;
  String? _token;
  String _selectedRole = 'passenger';
  bool _hasSeenOnboarding = false;
  bool _isBiometricEnabled = false;
  bool _isInitialized = false;
  late final Future<void> _initializationFuture;

  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  String? get error => _error;
  User? get currentUser => _currentUser;
  User? get user => _currentUser;
  String? get token => _token;
  String get selectedRole => _selectedRole;
  bool get isDriverMode => _selectedRole == 'driver';
  bool get hasSeenOnboarding => _hasSeenOnboarding;
  bool get isBiometricEnabled => _isBiometricEnabled;
  bool get isInitialized => _isInitialized;
  Future<void> get initializationComplete => _initializationFuture;

  AuthProvider() {
    _initializationFuture = _initialize();
  }

  Future<void> _initialize() async {
    await Future.wait([
      _checkAuthStatus(),
      _loadRoleAndOnboarding(),
    ]);
    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _loadRoleAndOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final storedRole = prefs.getString('selected_role');
    if (storedRole != null && (storedRole == 'passenger' || storedRole == 'driver')) {
      _selectedRole = storedRole;
    } else {
      _selectedRole = 'passenger';
    }
    _hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
    _isBiometricEnabled = prefs.getBool('biometric_enabled') ?? false;
  }

  Future<void> _checkAuthStatus() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    _isLoggedIn = _token != null;

    if (_isLoggedIn) {
      _currentUser = User(
        id: prefs.getString('user_id') ?? '',
        name: prefs.getString('user_name') ?? '',
        email: prefs.getString('user_email') ?? '',
        phone: prefs.getString('user_phone') ?? '',
        createdAt: DateTime.now(),
      );
    }
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void setError(String? value) {
    _error = value;
    notifyListeners();
  }

  Future<void> setSelectedRole(String role) async {
    final normalizedRole = (role == 'driver') ? 'driver' : 'passenger';
    if (_selectedRole != normalizedRole) {
      _selectedRole = normalizedRole;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_role', _selectedRole);
      notifyListeners();
    }
  }

  Future<void> markOnboardingCompleted() async {
    if (!_hasSeenOnboarding) {
      _hasSeenOnboarding = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_seen_onboarding', true);
      notifyListeners();
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    if (_isBiometricEnabled != enabled) {
      _isBiometricEnabled = enabled;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('biometric_enabled', _isBiometricEnabled);
      notifyListeners();
    }
  }

  String getPostLoginRoute() {
    if (!_hasSeenOnboarding) {
      return AppRoutes.onboarding;
    }
    return _selectedRole == 'driver' ? AppRoutes.driverDashboard : AppRoutes.home;
  }

  Future<void> login(BuildContext context,
      {String? phone, String? password}) async {
    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 1));

      final prefs = await SharedPreferences.getInstance();
      _token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
      final name = 'John Doe';
      final cleanName = name.replaceAll(' ', '');
      final referralCode =
          '${cleanName.substring(0, cleanName.length > 4 ? 4 : cleanName.length).toUpperCase()}123';
      _currentUser = User(
        id: 'user_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        email: 'john@example.com',
        phone: phone ?? '+92 300 1234567',
        referralCode: referralCode,
        referralCount: 0,
        totalReferralEarning: 0.0,
        averageRating: 5.0,
        status: 'Active',
        createdAt: DateTime.now(),
      );
      _isLoggedIn = true;

      await prefs.setString('auth_token', _token!);
      await prefs.setString('user_id', _currentUser!.id);
      await prefs.setString('user_name', _currentUser!.name);
      await prefs.setString('user_email', _currentUser!.email);
      await prefs.setString('user_phone', _currentUser!.phone);

      notifyListeners();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } catch (e) {
      setError('Login failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> register(BuildContext context,
      {required String name,
      required String phone,
      required String email,
      required String password}) async {
    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 1));

      final prefs = await SharedPreferences.getInstance();
      _token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
      final cleanName = name.replaceAll(' ', '');
      final referralCode =
          '${cleanName.substring(0, cleanName.length > 4 ? 4 : cleanName.length).toUpperCase()}123';
      _currentUser = User(
        id: 'user_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        email: email,
        phone: phone,
        referralCode: referralCode,
        referralCount: 0,
        totalReferralEarning: 0.0,
        averageRating: 5.0,
        status: 'Active',
        createdAt: DateTime.now(),
      );
      _isLoggedIn = true;

      await prefs.setString('auth_token', _token!);
      await prefs.setString('user_id', _currentUser!.id);
      await prefs.setString('user_name', _currentUser!.name);
      await prefs.setString('user_email', _currentUser!.email);
      await prefs.setString('user_phone', _currentUser!.phone);

      notifyListeners();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } catch (e) {
      setError('Registration failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> verifyPhone(BuildContext context, String otp) async {
    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 1));

      if (otp == '1234') {
        final prefs = await SharedPreferences.getInstance();
        _token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
        _isLoggedIn = true;
        await prefs.setString('auth_token', _token!);
        notifyListeners();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
      } else {
        setError('Invalid OTP');
      }
    } catch (e) {
      setError('Verification failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> logout(BuildContext context) async {
    setLoading(true);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('auth_token');
      await prefs.remove('user_id');
      await prefs.remove('user_name');
      await prefs.remove('user_email');
      await prefs.remove('user_phone');

      _token = null;
      _currentUser = null;
      _isLoggedIn = false;
      notifyListeners();

      if (context.mounted) {
        Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
      }
    } catch (e) {
      setError('Logout failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> updateProfile(Map<String, dynamic> data) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(
          name: data['name'] ?? _currentUser!.name,
          email: data['email'] ?? _currentUser!.email,
          phone: data['phone'] ?? _currentUser!.phone,
        );
      }

      final prefs = await SharedPreferences.getInstance();
      if (data['name'] != null) {
        await prefs.setString('user_name', data['name']);
      }
      if (data['email'] != null) {
        await prefs.setString('user_email', data['email']);
      }
      if (data['phone'] != null) {
        await prefs.setString('user_phone', data['phone']);
      }

      notifyListeners();
    } catch (e) {
      setError('Profile update failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> resetPassword(BuildContext context,
      {required String phone, required String newPassword}) async {
    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(seconds: 1));

      final prefs = await SharedPreferences.getInstance();
      _token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
      _isLoggedIn = true;

      await prefs.setString('auth_token', _token!);
      await prefs.setString('user_phone', phone);

      notifyListeners();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Password reset successful! Please login with your new password.'),
            backgroundColor: AppTheme.successGreen,
          ),
        );
        Navigator.pushReplacementNamed(context, AppRoutes.login);
      }
    } catch (e) {
      setError('Password reset failed: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> loginWithBiometrics(BuildContext context) async {
    setLoading(true);
    setError(null);

    try {
      if (!_isBiometricEnabled) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Biometric login is not enabled. Please enable it in Settings.',
                style: AppTheme.lightTheme.textTheme.bodyMedium,
              ),
              backgroundColor: AppTheme.errorRed,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        setError('Biometric login not enabled');
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final savedPhone = prefs.getString('user_phone');
      final hasToken = prefs.getString('auth_token') != null;

      if (savedPhone == null || !hasToken) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'No saved credentials found. Please login with phone first.',
                style: AppTheme.lightTheme.textTheme.bodyMedium,
              ),
              backgroundColor: AppTheme.errorRed,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        setError('No saved credentials for biometric login');
        return;
      }

      if (!context.mounted) return;

      try {
        bool authenticated = false;
        String? biometricError;

        try {
          final result = await _authenticateWithBiometrics(
            localizedReason: 'Sign in to SafarRide with biometrics',
          );
          authenticated = result.success;
          biometricError = result.error;
        } catch (e) {
          biometricError = 'Biometric authentication unavailable: $e';
        }

        if (biometricError != null) {
          setError(biometricError);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  biometricError,
                  style: AppTheme.lightTheme.textTheme.bodyMedium,
                ),
                backgroundColor: AppTheme.errorRed,
                duration: const Duration(seconds: 3),
              ),
            );
          }
          return;
        }

        if (!authenticated) {
          setError('Biometric authentication cancelled or failed');
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Biometric authentication cancelled.',
                  style: AppTheme.lightTheme.textTheme.bodyMedium,
                ),
                backgroundColor: AppTheme.errorRed,
                duration: const Duration(seconds: 2),
              ),
            );
          }
          return;
        }

        _token = 'mock_token_${DateTime.now().millisecondsSinceEpoch}';
        _currentUser = User(
          id: prefs.getString('user_id') ?? 'user_${DateTime.now().millisecondsSinceEpoch}',
          name: prefs.getString('user_name') ?? 'User',
          email: prefs.getString('user_email') ?? '',
          phone: savedPhone,
          createdAt: DateTime.now(),
        );
        _isLoggedIn = true;

        await prefs.setString('auth_token', _token!);

        notifyListeners();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Welcome back!',
                style: AppTheme.lightTheme.textTheme.bodyMedium,
              ),
              backgroundColor: AppTheme.successGreen,
              duration: const Duration(seconds: 2),
            ),
          );
          Navigator.pushReplacementNamed(context, getPostLoginRoute());
        }
      } catch (e) {
        setError('Biometric login failed: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Biometric login failed. Please try again.',
                style: AppTheme.lightTheme.textTheme.bodyMedium,
              ),
              backgroundColor: AppTheme.errorRed,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      setError('Biometric login failed: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Biometric login failed. Please try again.',
              style: AppTheme.lightTheme.textTheme.bodyMedium,
            ),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      setLoading(false);
    }
  }

  Future<_BiometricAuthResult> _authenticateWithBiometrics({
    required String localizedReason,
  }) async {
    const MethodChannel channel = MethodChannel('safarride/biometric');
    try {
      final bool isAvailable = await channel.invokeMethod<bool>('canCheckBiometrics') ?? false;
      final bool isDeviceSupported = await channel.invokeMethod<bool>('isDeviceSupported') ?? false;

      if (!isDeviceSupported || !isAvailable) {
        return _BiometricAuthResult(
          success: false,
          error: 'Biometric authentication not available on this device.',
        );
      }

      final Map<String, dynamic> args = <String, dynamic>{
        'localizedReason': localizedReason,
        'biometricOnly': true,
        'stickyAuth': true,
      };

      final bool authenticated = await channel.invokeMethod<bool>('authenticate', args) ?? false;

      return _BiometricAuthResult(success: authenticated);
    } on PlatformException catch (e) {
      String message = 'Biometric authentication failed';
      if (e.code == 'NotAvailable') {
        message = 'Biometric not available on this device';
      } else if (e.code == 'NotEnrolled') {
        message = 'No biometrics enrolled. Set up in device settings.';
      } else if (e.code == 'LockedOut' || e.code == 'PermanentlyLockedOut') {
        message = 'Biometric locked out. Use PIN/Pattern instead.';
      }
      return _BiometricAuthResult(success: false, error: message);
    }
  }
}

class _BiometricAuthResult {
  final bool success;
  final String? error;

  _BiometricAuthResult({required this.success, this.error});
}