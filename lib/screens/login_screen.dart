import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../app_theme.dart';
import '../providers/auth_provider.dart';
import '../routes.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isSubmitting = false;
  bool _isBiometricSubmitting = false;
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _initializeAndCheckAuth();
  }

  Future<void> _initializeAndCheckAuth() async {
    final auth = context.read<AuthProvider>();
    await auth.initializationComplete;
    if (!mounted) return;
    if (auth.isLoggedIn) {
      Navigator.pushReplacementNamed(context, auth.getPostLoginRoute());
      return;
    }
    _loadRememberedPhone();
    _checkBiometricAvailability(auth);
  }

  void _checkBiometricAvailability(AuthProvider auth) {
    if (auth.isBiometricEnabled) {
      final prefs = SharedPreferences.getInstance();
      prefs.then((p) {
        final savedPhone = p.getString('user_phone');
        final hasToken = p.getString('auth_token') != null;
        if (mounted && savedPhone != null && hasToken) {
          setState(() => _biometricAvailable = true);
        }
      });
    }
  }

  Future<void> _loadRememberedPhone() async {
    final prefs = await SharedPreferences.getInstance();
    final rememberedPhone = prefs.getString('remembered_phone');
    if (rememberedPhone != null && rememberedPhone.isNotEmpty) {
      _phoneController.text = rememberedPhone;
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final auth = context.read<AuthProvider>();
    await auth.login(
      context,
      phone: _phoneController.text.trim(),
      password: _passwordController.text,
    );

    final prefs = await SharedPreferences.getInstance();
    if (_rememberMe) {
      await prefs.setString('remembered_phone', _phoneController.text.trim());
    } else {
      await prefs.remove('remembered_phone');
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (auth.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error!)),
      );
    }
  }

  Future<void> _handleBiometricLogin() async {
    if (_isBiometricSubmitting) return;

    final auth = context.read<AuthProvider>();
    if (!auth.isBiometricEnabled) return;

    setState(() => _isBiometricSubmitting = true);

    try {
      await auth.loginWithBiometrics(context);
    } finally {
      if (mounted) {
        setState(() => _isBiometricSubmitting = false);
      }
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final phoneCtrl = TextEditingController(text: _phoneController.text.trim());
    final otpCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();

    String? errorText;
    bool otpVerified = false;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> handleVerifyOrReset() async {
              final phone = phoneCtrl.text.trim();
              final otp = otpCtrl.text.trim();

              if (phone.length < 10) {
                setDialogState(() => errorText = 'Enter valid phone number');
                return;
              }
              if (!otpVerified) {
                if (otp != '1234') {
                  setDialogState(() => errorText = 'Invalid OTP. Use 1234');
                  return;
                }
                setDialogState(() {
                  errorText = null;
                  otpVerified = true;
                });
                return;
              }
              final newPass = newPassCtrl.text;
              final confirmPass = confirmPassCtrl.text;
              if (newPass.length < 6) {
                setDialogState(() => errorText = 'Password must be at least 6 characters');
                return;
              }
              if (newPass != confirmPass) {
                setDialogState(() => errorText = 'Passwords do not match');
                return;
              }
              setDialogState(() {
                errorText = null;
                isSubmitting = true;
              });
              await context.read<AuthProvider>().resetPassword(
                    context,
                    phone: phone,
                    newPassword: newPass,
                  );
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
            }

            return AlertDialog(
              title: const Text('Forgot Password'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      enabled: !otpVerified && !isSubmitting,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number',
                        prefixText: '+92 ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: otpCtrl,
                      keyboardType: TextInputType.number,
                      enabled: !otpVerified && !isSubmitting,
                      decoration: const InputDecoration(
                        labelText: 'OTP Code',
                        hintText: '1234',
                      ),
                    ),
                    if (otpVerified) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: newPassCtrl,
                        obscureText: true,
                        enabled: !isSubmitting,
                        decoration: const InputDecoration(labelText: 'New Password'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: confirmPassCtrl,
                        obscureText: true,
                        enabled: !isSubmitting,
                        decoration: const InputDecoration(labelText: 'Confirm Password'),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(errorText!, style: TextStyle(color: AppTheme.errorRed)),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting ? null : handleVerifyOrReset,
                  child: Text(otpVerified ? 'Reset Password' : 'Verify OTP'),
                ),
              ],
            );
          },
        );
      },
    );

    phoneCtrl.dispose();
    otpCtrl.dispose();
    newPassCtrl.dispose();
    confirmPassCtrl.dispose();
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Consumer<AuthProvider>(
          builder: (context, auth, child) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),
                      Text(
                        'Welcome Back',
                        style: AppTheme.lightTheme.textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Login to continue your ride',
                        style: AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Phone Number',
                          hintText: '300 1234567',
                          prefixText: '+92 ',
                          prefixStyle: AppTheme.lightTheme.textTheme.bodyLarge,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter phone number';
                          }
                          if (value.trim().length < 10) {
                            return 'Enter valid phone number';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          hintText: 'Password',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Please enter password';
                          }
                          if (value.length < 6) {
                            return 'Password must be at least 6 characters';
                          }
                          return null;
                        },
                       ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: auth.isLoading ? null : _showForgotPasswordDialog,
                    child: Text(
                      'Forgot Password?',
                      style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.primaryGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                       const SizedBox(height: 12),
                       Row(
                         children: [
                           Checkbox(
                             value: _rememberMe,
                             onChanged: (value) {
                               setState(() {
                                 _rememberMe = value ?? true;
                               });
                             },
                             activeColor: AppTheme.primaryGreen,
                           ),
                           Text(
                             'Remember Me',
                             style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                               color: AppTheme.textSecondary,
                             ),
                           ),
                         ],
                       ),
                       if (auth.error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          auth.error!,
                          style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.errorRed,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: (auth.isLoading || _isSubmitting) ? null : _handleLogin,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: (auth.isLoading || _isSubmitting)
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                'Login',
                                style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                       ),
                       if (_biometricAvailable) ...[
                         const SizedBox(height: 16),
                         ElevatedButton.icon(
                           onPressed: (auth.isLoading || _isSubmitting || _isBiometricSubmitting)
                               ? null
                               : _handleBiometricLogin,
                           icon: _isBiometricSubmitting
                               ? const SizedBox(
                                   height: 20,
                                   width: 20,
                                   child: CircularProgressIndicator(
                                     color: Colors.white,
                                     strokeWidth: 2,
                                   ),
                                 )
                               : const Icon(Icons.fingerprint, size: 20),
                           label: Text(
                             _isBiometricSubmitting ? 'Authenticating...' : 'Login with Biometrics',
                             style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                               color: Colors.white,
                               fontWeight: FontWeight.w600,
                             ),
                           ),
                           style: ElevatedButton.styleFrom(
                             backgroundColor: AppTheme.primaryGreen.withOpacity(0.85),
                             foregroundColor: Colors.white,
                             padding: const EdgeInsets.symmetric(vertical: 16),
                             shape: RoundedRectangleBorder(
                               borderRadius: BorderRadius.circular(12),
                             ),
                           ),
                         ),
                       ],
                       const SizedBox(height: 16),
                       TextButton(
                        onPressed: () => Navigator.pushNamed(context, AppRoutes.register),
                        child: Text(
                          "Don't have an account? Register",
                          style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(context, AppRoutes.phoneVerification),
                        child: Text(
                          'Login with OTP (OTP: 1234)',
                          style: AppTheme.lightTheme.textTheme.labelLarge?.copyWith(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
