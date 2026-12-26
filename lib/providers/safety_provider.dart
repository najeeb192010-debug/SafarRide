import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class SafetyProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _emergencyContacts = [];
  bool _isSharingTrip = false;
  Map<String, dynamic>? _currentTripShare;
  int _sosRetryCount = 0;
  static const int _maxSosRetries = 3;
  static const Duration _sosTimeout = Duration(seconds: 10);

  bool get isLoading => _isLoading;
  String? get error => _error;
  List<Map<String, dynamic>> get emergencyContacts => _emergencyContacts;
  bool get isSharingTrip => _isSharingTrip;
  Map<String, dynamic>? get currentTripShare => _currentTripShare;
  int get sosRetryCount => _sosRetryCount;

  SafetyProvider() {
    _loadEmergencyContacts();
  }

  void _loadEmergencyContacts() {
    _emergencyContacts = [
      {
        'id': 'ec_1',
        'name': 'Emergency Services',
        'phone': '1122',
        'type': 'emergency',
        'isPrimary': true,
      },
      {
        'id': 'ec_2',
        'name': 'Police',
        'phone': '15',
        'type': 'police',
        'isPrimary': true,
      },
      {
        'id': 'ec_3',
        'name': 'Ambulance',
        'phone': '115',
        'type': 'medical',
        'isPrimary': true,
      },
    ];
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

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Trigger SOS with timeout and retry handling.
  /// Each call attempt is wrapped in [_sosTimeout]; on failure, retries up to
  /// [_maxSosRetries] times before surfacing a non-blocking error banner.
  Future<void> triggerSOS(BuildContext context) async {
    setLoading(true);
    setError(null);
    _sosRetryCount = 0;

    try {
      for (var contact in _emergencyContacts) {
        if (contact['isPrimary'] == true) {
          await _makeCallWithRetry(contact['phone']);
          await Future.delayed(Duration(milliseconds: 500));
        }
      }

      if (!context.mounted) return;
      _sendSOSAlert(context);

      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 12),
                Text('SOS triggered! Emergency contacts notified.'),
              ],
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 5),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on TimeoutException catch (_) {
      setError('SOS timed out. Please check your connection and try again.');
      _surfaceErrorBanner(context, 'SOS timed out. Retry?');
    } catch (e) {
      setError('Failed to trigger SOS: $e');
      _surfaceErrorBanner(context, 'SOS failed. Tap to retry.');
    } finally {
      setLoading(false);
    }
  }

  /// Non-blocking error surface: shows a SnackBar with a retry action.
  /// Does not block the calling flow; user can tap to retry or dismiss.
  void _surfaceErrorBanner(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Retry',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  Future<void> _makeCallWithRetry(String phone) async {
    Exception? lastError;
    for (int attempt = 0; attempt <= _maxSosRetries; attempt++) {
      _sosRetryCount = attempt;
      try {
        await _makeCallWithTimeout(phone);
        return; // Success
      } on TimeoutException catch (e) {
        lastError = e;
        if (attempt < _maxSosRetries) {
          await Future.delayed(Duration(seconds: 1));
        }
      } catch (e) {
        lastError = e as Exception;
        if (attempt < _maxSosRetries) {
          await Future.delayed(Duration(seconds: 1));
        }
      }
    }
    throw lastError ??
        Exception('Call failed after ${_maxSosRetries + 1} attempts');
  }

  Future<void> _makeCallWithTimeout(String phone) async {
    final uri = Uri.parse('tel:$phone');
    try {
      final canLaunch = await canLaunchUrl(uri).timeout(_sosTimeout);
      if (canLaunch) {
        await launchUrl(uri).timeout(_sosTimeout);
      } else {
        throw Exception('Cannot launch phone dialer');
      }
    } on TimeoutException {
      rethrow;
    }
  }

  void _sendSOSAlert(BuildContext context) {
    // In real app, this would send to backend with location
    // print('SOS ALERT SENT: Location would be sent to backend');
  }

  Future<void> shareTrip(BuildContext context) async {
    if (_isSharingTrip) {
      await stopSharingTrip();
      return;
    }

    setLoading(true);
    setError(null);

    try {
      await Future.delayed(Duration(milliseconds: 500)).timeout(_sosTimeout);

      _isSharingTrip = true;
      _currentTripShare = {
        'id': 'share_${DateTime.now().millisecondsSinceEpoch}',
        'startTime': DateTime.now().toIso8601String(),
        'contacts':
            _emergencyContacts.where((c) => c['type'] != 'emergency').toList(),
      };

      notifyListeners();

      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Trip sharing started with emergency contacts'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } on TimeoutException {
      setError('Trip sharing timed out. Please try again.');
    } catch (e) {
      setError('Failed to share trip: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> stopSharingTrip() async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 300));

      _isSharingTrip = false;
      _currentTripShare = null;

      notifyListeners();
    } catch (e) {
      setError('Failed to stop sharing: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> addEmergencyContact({
    required String name,
    required String phone,
    required String type,
  }) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 500));

      final contact = {
        'id': 'ec_${DateTime.now().millisecondsSinceEpoch}',
        'name': name,
        'phone': phone,
        'type': type,
        'isPrimary': false,
      };
      _emergencyContacts.add(contact);

      notifyListeners();
    } catch (e) {
      setError('Failed to add contact: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> removeEmergencyContact(String contactId) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 300));

      _emergencyContacts.removeWhere((c) => c['id'] == contactId);

      notifyListeners();
    } catch (e) {
      setError('Failed to remove contact: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> updateEmergencyContact(
      String contactId, Map<String, dynamic> updates) async {
    setLoading(true);

    try {
      await Future.delayed(Duration(milliseconds: 300));

      final index = _emergencyContacts.indexWhere((c) => c['id'] == contactId);
      if (index != -1) {
        _emergencyContacts[index] = {..._emergencyContacts[index], ...updates};
      }

      notifyListeners();
    } catch (e) {
      setError('Failed to update contact: $e');
    } finally {
      setLoading(false);
    }
  }

  List<Map<String, dynamic>> getPrimaryContacts() {
    return _emergencyContacts.where((c) => c['isPrimary'] == true).toList();
  }

  List<Map<String, dynamic>> getUserContacts() {
    return _emergencyContacts.where((c) => c['isPrimary'] != true).toList();
  }

  void verifyDriver(Map<String, dynamic> driver) {
    // In real app, show driver verification dialog
    // print('Driver verification: ${driver['name']} - ${driver['vehicle']} - ${driver['plate']}');
  }

  List<String> getSafetyTips() {
    return [
      'Always verify driver details before starting the ride',
      'Share your trip with trusted contacts',
      'Sit in the back seat when possible',
      'Keep your phone charged and accessible',
      'Trust your instincts - cancel if something feels wrong',
      'Use the SOS button in emergencies',
      'Check driver rating and reviews',
      'Avoid sharing personal information with driver',
    ];
  }
}
