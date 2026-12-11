import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_theme.dart';
import '../providers/auth_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _selectedLanguage = 'English';
  bool _notificationsEnabled = true;
  bool _darkModeEnabled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader('Preferences'),
            const SizedBox(height: 12),
            _buildSettingsCard([
              _buildLanguageTile(),
              _buildDivider(),
              _buildNotificationTile(),
              _buildDivider(),
              _buildDarkModeTile(),
            ]),
            const SizedBox(height: 24),
            _buildSectionHeader('Information'),
            const SizedBox(height: 12),
            _buildSettingsCard([
              _buildAboutTile(),
              _buildDivider(),
              _buildPrivacyPolicyTile(),
              _buildDivider(),
              _buildTermsTile(),
            ]),
            const SizedBox(height: 24),
            _buildSectionHeader('Account'),
            const SizedBox(height: 12),
            _buildSettingsCard([
              _buildLogoutTile(),
            ]),
            const SizedBox(height: 32),
            _buildAppVersion(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: AppTheme.textSecondary,
      ),
    );
  }

  Widget _buildSettingsCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 1,
      color: Colors.grey.shade200,
      indent: 16,
      endIndent: 16,
    );
  }

  Widget _buildLanguageTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppTheme.primaryGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child:
            const Icon(Icons.language, color: AppTheme.primaryGreen, size: 22),
      ),
      title: Text(
        'Language',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        _selectedLanguage,
        style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
        ),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: _showLanguageDialog,
    );
  }

  Widget _buildNotificationTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.notifications, color: Colors.blue, size: 22),
      ),
      title: Text(
        'Notifications',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        _notificationsEnabled ? 'Enabled' : 'Disabled',
        style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
        ),
      ),
      trailing: Switch(
        value: _notificationsEnabled,
        onChanged: (value) => setState(() => _notificationsEnabled = value),
        activeColor: AppTheme.primaryGreen,
        activeTrackColor: AppTheme.primaryGreen.withValues(alpha: 0.3),
      ),
    );
  }

  Widget _buildDarkModeTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.purple.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.dark_mode, color: Colors.purple, size: 22),
      ),
      title: Text(
        'Dark Mode',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        _darkModeEnabled ? 'Enabled' : 'Disabled',
        style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
          color: AppTheme.textSecondary,
        ),
      ),
      trailing: Switch(
        value: _darkModeEnabled,
        onChanged: (value) => setState(() => _darkModeEnabled = value),
        activeColor: AppTheme.primaryGreen,
        activeTrackColor: AppTheme.primaryGreen.withValues(alpha: 0.3),
      ),
    );
  }

  Widget _buildAboutTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppTheme.accentOrange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.info, color: AppTheme.accentOrange, size: 22),
      ),
      title: Text(
        'About SafarRide',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: const Text('App information and version'),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: _showAboutDialog,
    );
  }

  Widget _buildPrivacyPolicyTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.indigo.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.privacy_tip, color: Colors.indigo, size: 22),
      ),
      title: Text(
        'Privacy Policy',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: const Text('How we handle your data'),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: () => _showPrivacyPolicy(),
    );
  }

  Widget _buildTermsTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.teal.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.description, color: Colors.teal, size: 22),
      ),
      title: Text(
        'Terms & Conditions',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: const Text('Usage terms and agreement'),
      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
      onTap: () => _showTerms(),
    );
  }

  Widget _buildLogoutTile() {
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppTheme.errorRed.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.logout, color: AppTheme.errorRed, size: 22),
      ),
      title: Text(
        'Logout',
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: AppTheme.errorRed,
        ),
      ),
      subtitle: const Text('Sign out of your account'),
      onTap: _showLogoutDialog,
    );
  }

  Widget _buildAppVersion() {
    return Center(
      child: Column(
        children: [
          Text(
            'SafarRide v1.0.0',
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Karachi',
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Karachi ki Sawari',
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              color: AppTheme.primaryGreen,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showLanguageDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Select Language'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLanguageOption('English'),
            _buildLanguageOption('Roman Urdu'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageOption(String language) {
    final isSelected = _selectedLanguage == language;
    return ListTile(
      title: Text(
        language,
        style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? AppTheme.primaryGreen : AppTheme.textPrimary,
        ),
      ),
      trailing: isSelected
          ? const Icon(Icons.check, color: AppTheme.primaryGreen)
          : null,
      onTap: () {
        setState(() => _selectedLanguage = language);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Language changed to $language'),
            backgroundColor: AppTheme.successGreen,
          ),
        );
      },
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.directions_car,
                  color: Colors.white, size: 28),
            ),
            const SizedBox(width: 12),
            const Text('About SafarRide'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SafarRide v1.0.0',
              style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Karachi ki Sawari - Your trusted ride-hailing service in Karachi.',
              style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            _buildInfoRow('Version', '1.0.0'),
            _buildInfoRow('City', 'Karachi'),
            _buildInfoRow('Platform', 'Flutter / Dart'),
            _buildInfoRow('Support', 'support@safarride.com'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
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
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Privacy Policy',
                      style:
                          AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Last updated: December 2024',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildPolicySection(
                      '1. Information We Collect',
                      'We collect information you provide directly to us, such as when you create an account, request a ride, or contact support. This includes your name, phone number, email, location data, and payment information.',
                    ),
                    _buildPolicySection(
                      '2. How We Use Your Information',
                      'We use your information to provide, maintain, and improve our services, process transactions, send notifications, and ensure safety. We may share data with drivers for ride fulfillment and with authorities when legally required.',
                    ),
                    _buildPolicySection(
                      '3. Data Security',
                      'We implement appropriate technical and organizational measures to protect your personal information against unauthorized access, alteration, disclosure, or destruction.',
                    ),
                    _buildPolicySection(
                      '4. Your Rights',
                      'You have the right to access, update, or delete your personal information. Contact us at privacy@safarride.com to exercise these rights.',
                    ),
                    _buildPolicySection(
                      '5. Changes to This Policy',
                      'We may update this policy from time to time. We will notify you of any changes by posting the new policy on this page.',
                    ),
                    _buildPolicySection(
                      '6. Contact Us',
                      'If you have questions about this Privacy Policy, please contact us at privacy@safarride.com or call our support line.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTerms() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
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
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Terms & Conditions',
                      style:
                          AppTheme.lightTheme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Last updated: December 2024',
                      style: AppTheme.lightTheme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildPolicySection(
                      '1. Acceptance of Terms',
                      'By using SafarRide, you agree to these Terms. If you do not agree, please do not use our services.',
                    ),
                    _buildPolicySection(
                      '2. Service Description',
                      'SafarRide provides a platform connecting passengers with drivers for transportation services. We are not a transportation carrier.',
                    ),
                    _buildPolicySection(
                      '3. User Responsibilities',
                      'You must provide accurate information, maintain account security, comply with laws, and treat drivers with respect. You are responsible for all activity on your account.',
                    ),
                    _buildPolicySection(
                      '4. Payments',
                      'Fares are calculated based on distance, time, and vehicle type. Payment is due upon ride completion. Promo codes are subject to terms.',
                    ),
                    _buildPolicySection(
                      '5. Cancellations',
                      'You may cancel a ride before driver arrival. Cancellation fees may apply after driver acceptance.',
                    ),
                    _buildPolicySection(
                      '6. Safety',
                      'We provide safety features including SOS, trip sharing, and driver verification. You agree to follow safety guidelines.',
                    ),
                    _buildPolicySection(
                      '7. Limitation of Liability',
                      'SafarRide is not liable for indirect, incidental, or consequential damages arising from use of our services.',
                    ),
                    _buildPolicySection(
                      '8. Contact Us',
                      'For questions about these Terms, contact us at legal@safarride.com.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPolicySection(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTheme.lightTheme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: AppTheme.lightTheme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Logout?'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<AuthProvider>().logout(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorRed),
            child: const Text('Yes, Logout'),
          ),
        ],
      ),
    );
  }
}
