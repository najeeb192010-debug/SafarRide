import 'dart:math' as math;

class Driver {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String profileImageUrl;
  final String licenseNumber;
  final String vehicleType;
  final Vehicle vehicle;
  final DriverDocuments documents;
  final DriverRating rating;
  final DriverStatus status;
  final Location currentLocation;
  final double earningsToday;
  final double earningsTotal;
  final int totalRides;
  final DateTime joinedAt;
  final bool isOnline;
  final String fcmToken;

  Driver({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    this.profileImageUrl = '',
    required this.licenseNumber,
    required this.vehicleType,
    required this.vehicle,
    required this.documents,
    required this.rating,
    this.status = DriverStatus.offline,
    required this.currentLocation,
    this.earningsToday = 0.0,
    this.earningsTotal = 0.0,
    this.totalRides = 0,
    required this.joinedAt,
    this.isOnline = false,
    this.fcmToken = '',
  });

  factory Driver.fromJson(Map<String, dynamic> json) {
    return Driver(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      phone: json['phone'] ?? '',
      email: json['email'] ?? '',
      profileImageUrl: json['profileImageUrl'] ?? '',
      licenseNumber: json['licenseNumber'] ?? '',
      vehicleType: json['vehicleType'] ?? 'bike',
      vehicle: Vehicle.fromJson(json['vehicle'] ?? {}),
      documents: DriverDocuments.fromJson(json['documents'] ?? {}),
      rating: DriverRating.fromJson(json['rating'] ?? {}),
      status: DriverStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => DriverStatus.offline,
      ),
      currentLocation: Location.fromJson(json['currentLocation'] ?? {}),
      earningsToday: (json['earningsToday'] ?? 0).toDouble(),
      earningsTotal: (json['earningsTotal'] ?? 0).toDouble(),
      totalRides: json['totalRides'] ?? 0,
      joinedAt: DateTime.tryParse(json['joinedAt'] ?? '') ?? DateTime.now(),
      isOnline: json['isOnline'] ?? false,
      fcmToken: json['fcmToken'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'profileImageUrl': profileImageUrl,
      'licenseNumber': licenseNumber,
      'vehicleType': vehicleType,
      'vehicle': vehicle.toJson(),
      'documents': documents.toJson(),
      'rating': rating.toJson(),
      'status': status.name,
      'currentLocation': currentLocation.toJson(),
      'earningsToday': earningsToday,
      'earningsTotal': earningsTotal,
      'totalRides': totalRides,
      'joinedAt': joinedAt.toIso8601String(),
      'isOnline': isOnline,
      'fcmToken': fcmToken,
    };
  }

  Driver copyWith({
    String? id,
    String? name,
    String? phone,
    String? email,
    String? profileImageUrl,
    String? licenseNumber,
    String? vehicleType,
    Vehicle? vehicle,
    DriverDocuments? documents,
    DriverRating? rating,
    DriverStatus? status,
    Location? currentLocation,
    double? earningsToday,
    double? earningsTotal,
    int? totalRides,
    DateTime? joinedAt,
    bool? isOnline,
    String? fcmToken,
  }) {
    return Driver(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicle: vehicle ?? this.vehicle,
      documents: documents ?? this.documents,
      rating: rating ?? this.rating,
      status: status ?? this.status,
      currentLocation: currentLocation ?? this.currentLocation,
      earningsToday: earningsToday ?? this.earningsToday,
      earningsTotal: earningsTotal ?? this.earningsTotal,
      totalRides: totalRides ?? this.totalRides,
      joinedAt: joinedAt ?? this.joinedAt,
      isOnline: isOnline ?? this.isOnline,
      fcmToken: fcmToken ?? this.fcmToken,
    );
  }
}

class Vehicle {
  final String id;
  final String type;
  final String make;
  final String model;
  final String year;
  final String color;
  final String plateNumber;
  final String registrationNumber;
  final bool hasAC;
  final int seatingCapacity;
  final List<String> images;

  Vehicle({
    required this.id,
    required this.type,
    required this.make,
    required this.model,
    required this.year,
    required this.color,
    required this.plateNumber,
    required this.registrationNumber,
    this.hasAC = false,
    this.seatingCapacity = 4,
    this.images = const [],
  });

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      id: json['id'] ?? '',
      type: json['type'] ?? 'bike',
      make: json['make'] ?? '',
      model: json['model'] ?? '',
      year: json['year'] ?? '',
      color: json['color'] ?? '',
      plateNumber: json['plateNumber'] ?? '',
      registrationNumber: json['registrationNumber'] ?? '',
      hasAC: json['hasAC'] ?? false,
      seatingCapacity: json['seatingCapacity'] ?? 4,
      images: List<String>.from(json['images'] ?? []),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'make': make,
      'model': model,
      'year': year,
      'color': color,
      'plateNumber': plateNumber,
      'registrationNumber': registrationNumber,
      'hasAC': hasAC,
      'seatingCapacity': seatingCapacity,
      'images': images,
    };
  }
}

class DriverDocuments {
  final String cnicFront;
  final String cnicBack;
  final String licenseFront;
  final String licenseBack;
  final String vehicleRegistration;
  final String insurance;
  final String policeVerification;
  final bool isVerified;
  final DateTime? verifiedAt;

  DriverDocuments({
    this.cnicFront = '',
    this.cnicBack = '',
    this.licenseFront = '',
    this.licenseBack = '',
    this.vehicleRegistration = '',
    this.insurance = '',
    this.policeVerification = '',
    this.isVerified = false,
    this.verifiedAt,
  });

  factory DriverDocuments.fromJson(Map<String, dynamic> json) {
    return DriverDocuments(
      cnicFront: json['cnicFront'] ?? '',
      cnicBack: json['cnicBack'] ?? '',
      licenseFront: json['licenseFront'] ?? '',
      licenseBack: json['licenseBack'] ?? '',
      vehicleRegistration: json['vehicleRegistration'] ?? '',
      insurance: json['insurance'] ?? '',
      policeVerification: json['policeVerification'] ?? '',
      isVerified: json['isVerified'] ?? false,
      verifiedAt: DateTime.tryParse(json['verifiedAt'] ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'cnicFront': cnicFront,
      'cnicBack': cnicBack,
      'licenseFront': licenseFront,
      'licenseBack': licenseBack,
      'vehicleRegistration': vehicleRegistration,
      'insurance': insurance,
      'policeVerification': policeVerification,
      'isVerified': isVerified,
      'verifiedAt': verifiedAt?.toIso8601String(),
    };
  }
}

class DriverRating {
  final double average;
  final int totalRatings;
  final Map<int, int> breakdown;

  DriverRating({
    this.average = 0.0,
    this.totalRatings = 0,
    this.breakdown = const {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
  });

  factory DriverRating.fromJson(Map<String, dynamic> json) {
    return DriverRating(
      average: (json['average'] ?? 0).toDouble(),
      totalRatings: json['totalRatings'] ?? 0,
      breakdown: Map<int, int>.from(
          json['breakdown'] ?? {5: 0, 4: 0, 3: 0, 2: 0, 1: 0}),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'average': average,
      'totalRatings': totalRatings,
      'breakdown': breakdown,
    };
  }
}

enum DriverStatus {
  offline,
  online,
  onTrip,
  onBreak,
  suspended,
}

class Location {
  final double latitude;
  final double longitude;
  final String address;
  final double? accuracy;
  final DateTime? timestamp;

  Location({
    required this.latitude,
    required this.longitude,
    this.address = '',
    this.accuracy,
    this.timestamp,
  });

  factory Location.fromJson(Map<String, dynamic> json) {
    return Location(
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      address: json['address'] ?? '',
      accuracy: (json['accuracy'] ?? 0).toDouble(),
      timestamp: DateTime.tryParse(json['timestamp'] ?? ''),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'accuracy': accuracy,
      'timestamp': timestamp?.toIso8601String(),
    };
  }

  double distanceTo(Location other) {
    const double earthRadius = 6371000;
    final double lat1 = latitude * (3.14159 / 180);
    final double lat2 = other.latitude * (3.14159 / 180);
    final double deltaLat = (other.latitude - latitude) * (3.14159 / 180);
    final double deltaLon = (other.longitude - longitude) * (3.14159 / 180);

    final double a = math.sin(deltaLat / 2) * math.sin(deltaLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(deltaLon / 2) *
            math.sin(deltaLon / 2);
    final double c = 2 * math.asin(math.sqrt(a));

    return earthRadius * c;
  }
}
