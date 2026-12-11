import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class SafetyProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _emergencyContacts = [];
  bool _isSharingTrip = false;
  Map<String, dynamic>? _currentTripShare;

  bool get isLoading => _isLoading;
  String? get error => _error;
  List<Map<String, dynamic>> get emergencyContacts => _emergencyContacts;
  bool get isSharingTrip => _isSharingTrip;
  Map<String, dynamic>? get currentTripShare => _currentTripShare;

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

  Future<void> triggerSOS(BuildContext context) async {
    setLoading(true);
    setError(null);

    try {
      for (var contact in _emergencyContacts) {
        if (contact['isPrimary'] == true) {
          await _makeCall(contact['phone']);
          await Future.delayed(Duration(milliseconds: 500));
        }
      }

      if (!context.mounted) return;
      _sendSOSAlert(context);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('SOS triggered! Emergency contacts notified.'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      setError('Failed to trigger SOS: $e');
    } finally {
      setLoading(false);
    }
  }

  Future<void> _makeCall(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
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

    try {
      await Future.delayed(Duration(milliseconds: 500));

      _isSharingTrip = true;
      _currentTripShare = {
        'id': 'share_${DateTime.now().millisecondsSinceEpoch}',
        'startTime': DateTime.now().toIso8601String(),
        'contacts':
            _emergencyContacts.where((c) => c['type'] != 'emergency').toList(),
      };

      notifyListeners();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Trip sharing started with emergency contacts'),
            backgroundColor: Colors.green,
          ),
        );
      }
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
