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
  final TextEditingController _emailController = TextEditingController();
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
    _loadRememberedEmail();
    _checkBiometricAvailability(auth);
  }

  void _checkBiometricAvailability(AuthProvider auth) {
    if (auth.isBiometricEnabled && auth.canCheckBiometrics) {
      setState(() => _biometricAvailable = true);
    }
  }

  Future<void> _loadRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final rememberedEmail = prefs.getString('remembered_email');
    if (rememberedEmail != null && rememberedEmail.isNotEmpty) {
      _emailController.text = rememberedEmail;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final auth = context.read<AuthProvider>();
    await auth.signInWithEmailPassword(
      context,
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );

    final prefs = await SharedPreferences.getInstance();
    if (_rememberMe) {
      await prefs.setString('remembered_email', _emailController.text.trim());
    } else {
      await prefs.remove('remembered_email');
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (auth.error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } else if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final auth = context.read<AuthProvider>();
    await auth.signInWithGoogle(context);

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (auth.error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } else if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    }
  }

  Future<void> _handleGoogleSignUp() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final auth = context.read<AuthProvider>();
    await auth.signUpWithGoogle(context);

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (auth.error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } else if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.home);
    }
  }

  Future<void> _handleBiometricLogin() async {
    if (_isBiometricSubmitting) return;

    final auth = context.read<AuthProvider>();
    if (!auth.isBiometricEnabled || !auth.canCheckBiometrics) return;

    setState(() => _isBiometricSubmitting = true);

    try {
      await auth.loginWithBiometrics(context);
    } finally {
      if (mounted) {
        setState(() => _isBiometricSubmitting = false);
      }
    }

    if (!mounted) return;
    if (auth.error != null) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  Future<void> _showForgotPasswordSheet() async {
    final emailCtrl = TextEditingController(text: _emailController.text.trim());
    final smsPhoneCtrl = TextEditingController();
    final whatsappPhoneCtrl = TextEditingController();

    final auth = context.read<AuthProvider>();
    int selectedTabIndex = 0;
    bool isResetting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> handleReset() async {
              final email = emailCtrl.text.trim();
              final smsPhone = smsPhoneCtrl.text.trim();
              final whatsappPhone = whatsappPhoneCtrl.text.trim();

              setDialogState(() => isResetting = true);

              if (selectedTabIndex == 0) {
                if (email.isEmpty || !email.contains('@')) {
                  setDialogState(() {
                    isResetting = false;
                  });
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid email address.'),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  return;
                }
                await auth.resetPasswordEmail(email);
                if (!dialogContext.mounted) return;
                setDialogState(() => isResetting = false);
                if (auth.error != null) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(auth.error!),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Password reset email sent. Check your inbox.',
                      ),
                      backgroundColor: AppTheme.successGreen,
                    ),
                  );
                  Navigator.of(dialogContext).pop();
                }
              } else if (selectedTabIndex == 1) {
                if (!_smsOtpEnabled(auth)) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'SMS OTP is not configured. Use email reset instead.',
                      ),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  setDialogState(() => isResetting = false);
                  return;
                }
                if (smsPhone.length < 10) {
                  setDialogState(() {
                    isResetting = false;
                  });
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid phone number.'),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  return;
                }
                await auth.sendSmsOtp('+92 $smsPhone');
                if (!dialogContext.mounted) return;
                setDialogState(() => isResetting = false);
                if (auth.error != null) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(auth.error!),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                }
              } else {
                if (!_whatsappOtpEnabled(auth)) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'WhatsApp OTP is not configured. Use email reset instead.',
                      ),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  setDialogState(() => isResetting = false);
                  return;
                }
                if (whatsappPhone.length < 10) {
                  setDialogState(() {
                    isResetting = false;
                  });
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid phone number.'),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                  return;
                }
                await auth.sendWhatsAppOtp('+92 $whatsappPhone');
                if (!dialogContext.mounted) return;
                setDialogState(() => isResetting = false);
                if (auth.error != null) {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(auth.error!),
                      backgroundColor: AppTheme.errorRed,
                    ),
                  );
                }
              }
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.65,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Forgot Password',
                          style: AppTheme.lightTheme.textTheme.headlineSmall
                              ?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Choose how to reset your password',
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        SegmentedButton<int>(
                          selected: {selectedTabIndex},
                          onSelectionChanged: isResetting
                              ? null
                              : (Set<int> tabs) {
                                  setDialogState(
                                      () => selectedTabIndex = tabs.first);
                                },
                          segments: const [
                            ButtonSegment<int>(
                              value: 0,
                              label: Text('Email'),
                              icon: Icon(Icons.email, size: 18),
                            ),
                            ButtonSegment<int>(
                              value: 1,
                              label: Text('SMS'),
                              icon: Icon(Icons.sms, size: 18),
                            ),
                            ButtonSegment<int>(
                              value: 2,
                              label: Text('WhatsApp'),
                              icon: Icon(Icons.message, size: 18),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (selectedTabIndex == 0) ...[
                          TextField(
                            controller: emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            enabled: !isResetting,
                            decoration: const InputDecoration(
                              labelText: 'Email Address',
                              hintText: 'you@example.com',
                              prefixIcon: Icon(Icons.email),
                            ),
                          ),
                        ] else if (selectedTabIndex == 1) ...[
                          Text(
                            'SMS OTP reset',
                            style: AppTheme.lightTheme.textTheme.titleMedium
                                ?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (!_smsOtpEnabled(auth))
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorRed.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    color: AppTheme.errorRed,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'SMS OTP is not configured by the admin. '
                                      'Please use email reset or contact support.',
                                      style: AppTheme
                                          .lightTheme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: AppTheme.errorRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            TextField(
                              controller: smsPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              enabled: !isResetting,
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                                hintText: '300 1234567',
                                prefixText: '+92 ',
                                prefixIcon: Icon(Icons.phone),
                              ),
                            ),
                          ],
                        ] else ...[
                          Text(
                            'WhatsApp OTP reset',
                            style: AppTheme.lightTheme.textTheme.titleMedium
                                ?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (!_whatsappOtpEnabled(auth))
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorRed.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    color: AppTheme.errorRed,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'WhatsApp OTP is not configured by the '
                                      'admin. Please use email reset or contact '
                                      'support.',
                                      style: AppTheme
                                          .lightTheme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: AppTheme.errorRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            TextField(
                              controller: whatsappPhoneCtrl,
                              keyboardType: TextInputType.phone,
                              enabled: !isResetting,
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                                hintText: '300 1234567',
                                prefixText: '+92 ',
                                prefixIcon: Icon(Icons.message),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isResetting ? null : handleReset,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isResetting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text(
                                    'Send Reset',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    emailCtrl.dispose();
    smsPhoneCtrl.dispose();
    whatsappPhoneCtrl.dispose();
  }

  bool _smsOtpEnabled(AuthProvider auth) => auth.smsOtpEnabled;
  bool _whatsappOtpEnabled(AuthProvider auth) => auth.whatsappOtpEnabled;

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
                        style: AppTheme.lightTheme.textTheme.displaySmall
                            ?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Login to continue your ride',
                        style:
                            AppTheme.lightTheme.textTheme.bodyLarge?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email Address',
                          hintText: 'you@example.com',
                          prefixIcon: const Icon(Icons.email),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your email';
                          }
                          if (!value.contains('@') || !value.contains('.')) {
                            return 'Enter a valid email';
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
                          onPressed: (auth.isLoading || _isSubmitting)
                              ? null
                              : _showForgotPasswordSheet,
                          child: Text(
                            'Forgot Password?',
                            style: AppTheme.lightTheme.textTheme.bodyMedium
                                ?.copyWith(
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
                            style: AppTheme.lightTheme.textTheme.bodyMedium
                                ?.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      if (auth.error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          auth.error!,
                          style: AppTheme.lightTheme.textTheme.bodyMedium
                              ?.copyWith(
                            color: AppTheme.errorRed,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: (auth.isLoading || _isSubmitting)
                              ? null
                              : _handleGoogleSignIn,
                          icon: const Icon(Icons.login, size: 20),
                          label: const Text('Sign In with Google'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: (auth.isLoading || _isSubmitting)
                              ? null
                              : _handleGoogleSignUp,
                          icon: const Icon(
                            Icons.person_add,
                            size: 20,
                          ),
                          label: const Text('Create Account with Google'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryGreen,
                            side: BorderSide(color: AppTheme.primaryGreen),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Or sign in with email',
                        style:
                            AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: (auth.isLoading || _isSubmitting)
                              ? null
                              : _handleLogin,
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
                                  style: AppTheme
                                      .lightTheme.textTheme.labelLarge
                                      ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                      if (_biometricAvailable) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: (auth.isLoading ||
                                    _isSubmitting ||
                                    _isBiometricSubmitting)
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
                              _isBiometricSubmitting
                                  ? 'Authenticating...'
                                  : 'Login with Fingerprint',
                              style: AppTheme.lightTheme.textTheme.labelLarge
                                  ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  AppTheme.primaryGreen.withOpacity(0.85),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.register),
                        child: Text(
                          "Don't have an account? Register",
                          style: AppTheme.lightTheme.textTheme.labelLarge
                              ?.copyWith(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(
                            context, AppRoutes.phoneVerification),
                        child: Text(
                          'Login with OTP',
                          style: AppTheme.lightTheme.textTheme.labelLarge
                              ?.copyWith(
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
