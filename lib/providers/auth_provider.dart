import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../routes.dart';

class AuthProvider extends ChangeNotifier {
  static firebase_auth.FirebaseAuth? _tryInitFirebaseAuth() {
    try {
      return firebase_auth.FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  final firebase_auth.FirebaseAuth? _firebaseAuth =
      _tryInitFirebaseAuth();
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>['email', 'profile'],
  );
  final LocalAuthentication _localAuth = LocalAuthentication();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  bool _smsOtpEnabled = false;
  bool _whatsappOtpEnabled = false;

  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _error;
  User? _appUser;
  String? _token;
  String _selectedRole = 'passenger';
  bool _hasSeenOnboarding = false;
  bool _isBiometricEnabled = false;
  bool _isInitialized = false;
  bool _canCheckBiometrics = false;
  late final Future<void> _initializationFuture;

  AuthProvider() {
    _initializationFuture = _initialize();
  }

  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;
  String? get error => _error;
  User? get currentUser => _appUser;
  User? get user => _appUser;
  String? get token => _token;
  String get selectedRole => _selectedRole;
  bool get isDriverMode => _selectedRole == 'driver';
  bool get hasSeenOnboarding => _hasSeenOnboarding;
  bool get isBiometricEnabled => _isBiometricEnabled;
  bool get isInitialized => _isInitialized;
  bool get smsOtpEnabled => _smsOtpEnabled;
  bool get whatsappOtpEnabled => _whatsappOtpEnabled;
  bool get canCheckBiometrics => _canCheckBiometrics;
  Future<void> get initializationComplete => _initializationFuture;

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? value) {
    _error = value;
    notifyListeners();
  }

  Future<void> _initialize() async {
    await Future.wait([
      _loadAppUserFromSecureStorage(),
      _loadRoleAndOnboarding(),
      _checkBiometricCapability(),
    ]);
    _isInitialized = true;
    notifyListeners();
  }

  Future<void> _loadAppUserFromSecureStorage() async {
    try {
      final token = await _secureStorage.read(key: 'auth_token');
      if (token != null && token.isNotEmpty) {
        _token = token;
        _isLoggedIn = true;
        if (_firebaseAuth != null) {
          final firebaseUser = _firebaseAuth!.currentUser;
          if (firebaseUser != null) {
            _appUser = User(
              id: firebaseUser.uid,
              name: firebaseUser.displayName ?? '',
              email: firebaseUser.email ?? '',
              phone: firebaseUser.phoneNumber ?? '',
              createdAt: DateTime.now(),
            );
          } else {
            final savedName = await _secureStorage.read(key: 'user_name');
            final savedEmail = await _secureStorage.read(key: 'user_email');
            final savedPhone = await _secureStorage.read(key: 'user_phone');
            _appUser = User(
              id: _token!,
              name: savedName ?? 'User',
              email: savedEmail ?? '',
              phone: savedPhone ?? '',
              createdAt: DateTime.now(),
            );
          }
        } else {
          final savedName = await _secureStorage.read(key: 'user_name');
          final savedEmail = await _secureStorage.read(key: 'user_email');
          final savedPhone = await _secureStorage.read(key: 'user_phone');
          _appUser = User(
            id: _token!,
            name: savedName ?? 'User',
            email: savedEmail ?? '',
            phone: savedPhone ?? '',
            createdAt: DateTime.now(),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _loadRoleAndOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final storedRole = prefs.getString('selected_role');
    if (storedRole != null &&
        (storedRole == 'passenger' || storedRole == 'driver')) {
      _selectedRole = storedRole;
    } else {
      _selectedRole = 'passenger';
    }
    _hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;
    _isBiometricEnabled = prefs.getBool('biometric_enabled') ?? false;
    _smsOtpEnabled = prefs.getBool('sms_otp_enabled') ?? false;
    _whatsappOtpEnabled = prefs.getBool('whatsapp_otp_enabled') ?? false;
  }

  Future<void> _checkBiometricCapability() async {
    try {
      _canCheckBiometrics = await _localAuth.canCheckBiometrics;
    } catch (_) {
      _canCheckBiometrics = false;
    }
  }

  String _biometricErrorMessage(String code) {
    switch (code) {
      case 'NotAvailable':
        return 'Biometric authentication is not available on this device.';
      case 'NotEnrolled':
        return 'No biometrics enrolled. Set up in device settings.';
      case 'LockedOut':
      case 'PermanentlyLockedOut':
        return 'Biometric locked out. Use PIN/Pattern instead.';
      default:
        return 'Biometric authentication failed.';
    }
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

  Future<void> setSmsOtpEnabled(bool enabled) async {
    if (_smsOtpEnabled != enabled) {
      _smsOtpEnabled = enabled;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sms_otp_enabled', enabled);
      notifyListeners();
    }
  }

  Future<void> setWhatsAppOtpEnabled(bool enabled) async {
    if (_whatsappOtpEnabled != enabled) {
      _whatsappOtpEnabled = enabled;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('whatsapp_otp_enabled', enabled);
      notifyListeners();
    }
  }

  String getPostLoginRoute() {
    if (!_hasSeenOnboarding) {
      return AppRoutes.onboarding;
    }
    return _selectedRole == 'driver'
        ? AppRoutes.driverDashboard
        : AppRoutes.home;
  }

  User _mapFirebaseUserToAppUser(firebase_auth.User firebaseUser) {
    return User(
      id: firebaseUser.uid,
      name: firebaseUser.displayName ?? '',
      email: firebaseUser.email ?? '',
      phone: firebaseUser.phoneNumber ?? '',
      createdAt: DateTime.now(),
    );
  }

  Future<void> _persistAppUser(User appUser, String token) async {
    _token = token;
    _appUser = appUser;
    _isLoggedIn = true;
    await _secureStorage.write(key: 'auth_token', value: token);
    await _secureStorage.write(key: 'user_id', value: appUser.id);
    await _secureStorage.write(key: 'user_name', value: appUser.name);
    await _secureStorage.write(key: 'user_email', value: appUser.email);
    await _secureStorage.write(key: 'user_phone', value: appUser.phone);
    notifyListeners();
  }

  Future<void> signInWithGoogle(BuildContext context) async {
    if (_firebaseAuth == null) {
      _setError('Authentication service is not available.');
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        _setLoading(false);
        return;
      }
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final firebase_auth.OAuthCredential credential =
          firebase_auth.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      try {
        final firebase_auth.UserCredential userCredential =
            await _firebaseAuth!.signInWithCredential(credential);
        final firebase_auth.User? firebaseUser = userCredential.user;
        if (firebaseUser == null) {
          throw Exception('No user returned from Google sign-in.');
        }
        final isNewUser =
            userCredential.additionalUserInfo?.isNewUser ?? false;
        final appUser = _mapFirebaseUserToAppUser(firebaseUser);
        await _persistAppUser(appUser, firebaseUser.uid);
        if (context.mounted) {
          if (isNewUser) {
            await markOnboardingCompleted();
          }
          // ignore: use_build_context_synchronously
          Navigator.pushReplacementNamed(context, getPostLoginRoute());
        }
      } on firebase_auth.FirebaseAuthException catch (e) {
        if (e.code == 'account-exists-with-different-credential') {
          _setError(
            'An account already exists with this email. Please sign in with email and password instead.',
          );
        } else {
          _setError(e.message ?? 'Google sign-in failed.');
        }
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signUpWithGoogle(BuildContext context) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        _setLoading(false);
        return;
      }
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final firebase_auth.OAuthCredential credential =
          firebase_auth.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      try {
        final firebase_auth.UserCredential userCredential =
            await _firebaseAuth!.signInWithCredential(credential);
        final firebase_auth.User? firebaseUser = userCredential.user;
        if (firebaseUser == null) {
          throw Exception('No user returned from Google sign-up.');
        }
        final isNewUser =
            userCredential.additionalUserInfo?.isNewUser ?? false;
        if (!isNewUser) {
          await _googleSignIn.signOut();
          _setError(
            'An account already exists with this email. Please sign in instead.',
          );
          _setLoading(false);
          return;
        }
        final appUser = _mapFirebaseUserToAppUser(firebaseUser);
        await _persistAppUser(appUser, firebaseUser.uid);
        await markOnboardingCompleted();
        if (context.mounted) {
          Navigator.pushReplacementNamed(context, getPostLoginRoute());
        }
      } on firebase_auth.FirebaseAuthException catch (e) {
        if (e.code == 'account-exists-with-different-credential') {
          _setError(
            'An account already exists with this email. Please sign in instead.',
          );
        } else {
          _setError(e.message ?? 'Google sign-up failed.');
        }
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signInWithEmailPassword(
    BuildContext context, {
    required String email,
    required String password,
  }) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      final firebase_auth.UserCredential userCredential =
          await _firebaseAuth!.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebase_auth.User? firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw Exception('No user returned from sign-in.');
      }
      final appUser = _mapFirebaseUserToAppUser(firebaseUser);
      await _persistAppUser(appUser, firebaseUser.uid);
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          _setError('No account found for this email.');
        case 'wrong-password':
          _setError('Incorrect password. Please try again.');
        case 'invalid-email':
          _setError('Invalid email address.');
        case 'user-disabled':
          _setError('This account has been disabled.');
        default:
          _setError(e.message ?? 'Sign-in failed.');
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> registerWithEmailPassword(
    BuildContext context, {
    required String name,
    required String email,
    required String password,
    required String phone,
  }) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      final firebase_auth.UserCredential userCredential =
          await _firebaseAuth!.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebase_auth.User? firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw Exception('No user returned from registration.');
      }
      await firebaseUser.updateDisplayName(name.trim());
      await firebaseUser.reload();
      final refreshed = _firebaseAuth!.currentUser;
      if (refreshed == null) {
        throw Exception('Failed to refresh user profile.');
      }
      final appUser = User(
        id: refreshed.uid,
        name: name.trim(),
        email: refreshed.email ?? email.trim(),
        phone: phone.trim(),
        createdAt: DateTime.now(),
      );
      await _persistAppUser(appUser, refreshed.uid);
      await markOnboardingCompleted();
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          _setError('An account already exists with this email.');
        case 'invalid-email':
          _setError('Invalid email address.');
        case 'operation-not-allowed':
          _setError('Email/password accounts are not enabled.');
        case 'weak-password':
          _setError('Password is too weak. Please use a stronger password.');
        default:
          _setError(e.message ?? 'Registration failed.');
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> resetPasswordEmail(String email) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      await _firebaseAuth!.sendPasswordResetEmail(email: email.trim());
    } on firebase_auth.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          _setError('No account found for this email.');
        case 'invalid-email':
          _setError('Invalid email address.');
        default:
          _setError(e.message ?? 'Password reset failed.');
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> sendSmsOtp(String phone) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    if (!_smsOtpEnabled) {
      _setError(
        'SMS OTP is not configured. Please use email reset or sign in with Google.',
      );
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      await _firebaseAuth!.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (firebase_auth.PhoneAuthCredential credential) async {
          await _firebaseAuth!.signInWithCredential(credential);
        },
        verificationFailed: (firebase_auth.FirebaseAuthException e) {
          _setError(e.message ?? 'SMS verification failed.');
        },
        codeSent: (String verificationId, int? resendToken) {
          _setLoading(false);
        },
        codeAutoRetrievalTimeout: (String verificationId) {},
      );
    } catch (e) {
      _setError(e.toString());
      _setLoading(false);
    }
  }

  Future<void> sendWhatsAppOtp(String phone) async {
    if (_firebaseAuth == null) {
      _setError('Authentication service is not available.');
      return;
    }
    if (!_whatsappOtpEnabled) {
      _setError(
        'WhatsApp OTP is not configured. Please use email reset or sign in with Google.',
      );
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      _setError(
        'WhatsApp OTP provider is not configured. Please contact support.',
      );
      _setLoading(false);
    } catch (e) {
      _setError(e.toString());
      _setLoading(false);
    }
  }

  Future<void> verifySmsOtp(
    BuildContext context, {
    required String verificationId,
    required String smsCode,
  }) async {
    if (_firebaseAuth == null) {
      _setError('Authentication service is not available.');
      return;
    }
    if (!_smsOtpEnabled) {
      _setError('SMS OTP is not configured.');
      return;
    }
    _setLoading(true);
    _setError(null);
    try {
      final credential = firebase_auth.PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      await _firebaseAuth!.signInWithCredential(credential);
      final firebase_auth.User? firebaseUser = _firebaseAuth!.currentUser;
      if (firebaseUser == null) {
        throw Exception('No user returned from OTP verification.');
      }
      final appUser = _mapFirebaseUserToAppUser(firebaseUser);
      await _persistAppUser(appUser, firebaseUser.uid);
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } on firebase_auth.FirebaseAuthException catch (e) {
      _setError(e.message ?? 'OTP verification failed.');
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loginWithBiometrics(BuildContext context) async {
    _setLoading(true);
    _setError(null);
    try {
      if (!_isBiometricEnabled) {
        _setError('Biometric login is not enabled.');
        return;
      }
      if (!_canCheckBiometrics) {
        _setError(
          'Biometric authentication is not available on this device.',
        );
        return;
      }
      final bool authenticated = await _localAuth.authenticate(
        localizedReason: 'Sign in to SafarRide with biometrics',
      );
      if (!authenticated) {
        _setError('Biometric authentication was cancelled or failed.');
        return;
      }
      final token = await _secureStorage.read(key: 'auth_token');
      if (token == null || token.isEmpty) {
        _setError(
          'No saved credentials found. Please login with email/password first.',
        );
        return;
      }
      _token = token;
      _isLoggedIn = true;
      final savedName = await _secureStorage.read(key: 'user_name');
      final savedEmail = await _secureStorage.read(key: 'user_email');
      final savedPhone = await _secureStorage.read(key: 'user_phone');
      _appUser = User(
        id: _token!,
        name: savedName ?? 'User',
        email: savedEmail ?? '',
        phone: savedPhone ?? '',
        createdAt: DateTime.now(),
      );
      notifyListeners();
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, getPostLoginRoute());
      }
    } on PlatformException catch (e) {
      _setError(_biometricErrorMessage(e.code));
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> logout(BuildContext context) async {
    if (_firebaseAuth == null) {
      _setError('Auth error [' + e.code + ']: ' + (e.message ?? 'Authentication service is not available.'));
      return;
    }
    _setLoading(true);
    try {
      await _firebaseAuth!.signOut();
      await _googleSignIn.signOut();
      await _secureStorage.deleteAll();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('auth_token');
      await prefs.remove('user_id');
      await prefs.remove('user_name');
      await prefs.remove('user_email');
      await prefs.remove('user_phone');
      _token = null;
      _appUser = null;
      _isLoggedIn = false;
      notifyListeners();
      if (context.mounted) {
        Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
      }
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> register(BuildContext context,
      {required String name,
      required String phone,
      required String email,
      required String password}) async {
    await registerWithEmailPassword(
      context,
      name: name,
      email: email,
      password: password,
      phone: phone,
    );
  }

  Future<void> verifyPhone(BuildContext context, String otp) async {
    _setLoading(true);
    _setError(null);
    try {
      if (!_smsOtpEnabled) {
        _setError(
          'SMS OTP is not configured. Please use email reset or sign in with Google.',
        );
        return;
      }
      _setError(
        'SMS OTP verification requires a valid verification ID. '
        'Please request a new SMS OTP.',
      );
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> updateProfile(Map<String, dynamic> data) async {
    _setLoading(true);
    try {
      if (_appUser != null) {
        _appUser = User(
          id: _appUser!.id,
          name: data['name'] ?? _appUser!.name,
          email: data['email'] ?? _appUser!.email,
          phone: data['phone'] ?? _appUser!.phone,
          createdAt: _appUser!.createdAt,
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

      await _secureStorage.write(key: 'user_name', value: data['name'] ?? _appUser!.name);
      await _secureStorage.write(key: 'user_email', value: data['email'] ?? _appUser!.email);
      await _secureStorage.write(key: 'user_phone', value: data['phone'] ?? _appUser!.phone);

      notifyListeners();
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }
}
