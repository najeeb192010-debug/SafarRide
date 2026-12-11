class User {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String photo;
  final String referralCode;
  final int referralCount;
  final double totalReferralEarning;
  final double averageRating;
  final String status;
  final int totalRides;
  final bool isWomenOnly;
  final DateTime createdAt;

  User({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    this.photo = '',
    this.referralCode = '',
    this.referralCount = 0,
    this.totalReferralEarning = 0.0,
    this.averageRating = 5.0,
    this.status = 'Active',
    this.totalRides = 0,
    this.isWomenOnly = false,
    required this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      phone: json['phone'] ?? '',
      email: json['email'] ?? '',
      photo: json['photo'] ?? '',
      referralCode: json['referralCode'] ?? '',
      referralCount: json['referralCount'] ?? 0,
      totalReferralEarning: (json['totalReferralEarning'] ?? 0).toDouble(),
      averageRating: (json['averageRating'] ?? 5.0).toDouble(),
      status: json['status'] ?? 'Active',
      totalRides: json['totalRides'] ?? 0,
      isWomenOnly: json['isWomenOnly'] ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'photo': photo,
      'referralCode': referralCode,
      'referralCount': referralCount,
      'totalReferralEarning': totalReferralEarning,
      'averageRating': averageRating,
      'status': status,
      'totalRides': totalRides,
      'isWomenOnly': isWomenOnly,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  User copyWith({
    String? id,
    String? name,
    String? phone,
    String? email,
    String? photo,
    String? referralCode,
    int? referralCount,
    double? totalReferralEarning,
    double? averageRating,
    String? status,
    int? totalRides,
    bool? isWomenOnly,
    DateTime? createdAt,
  }) {
    return User(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      photo: photo ?? this.photo,
      referralCode: referralCode ?? this.referralCode,
      referralCount: referralCount ?? this.referralCount,
      totalReferralEarning: totalReferralEarning ?? this.totalReferralEarning,
      averageRating: averageRating ?? this.averageRating,
      status: status ?? this.status,
      totalRides: totalRides ?? this.totalRides,
      isWomenOnly: isWomenOnly ?? this.isWomenOnly,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is User &&
        other.id == id &&
        other.name == name &&
        other.phone == phone &&
        other.email == email &&
        other.photo == photo &&
        other.referralCode == referralCode &&
        other.referralCount == referralCount &&
        other.totalReferralEarning == totalReferralEarning &&
        other.averageRating == averageRating &&
        other.status == status &&
        other.totalRides == totalRides &&
        other.isWomenOnly == isWomenOnly &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        name.hashCode ^
        phone.hashCode ^
        email.hashCode ^
        photo.hashCode ^
        referralCode.hashCode ^
        referralCount.hashCode ^
        totalReferralEarning.hashCode ^
        averageRating.hashCode ^
        status.hashCode ^
        totalRides.hashCode ^
        isWomenOnly.hashCode ^
        createdAt.hashCode;
  }
}
