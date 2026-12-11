import 'package:flutter/material.dart';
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

  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  String? get error => _error;
  User? get currentUser => _currentUser;
  User? get user => _currentUser;
  String? get token => _token;

  AuthProvider() {
    _checkAuthStatus();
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
    notifyListeners();
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void setError(String? value) {
    _error = value;
    notifyListeners();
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
        Navigator.pushReplacementNamed(context, AppRoutes.home);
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
        Navigator.pushReplacementNamed(context, AppRoutes.home);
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
        Navigator.pushReplacementNamed(context, AppRoutes.home);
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
      await prefs.clear();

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
}
