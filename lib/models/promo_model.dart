class Promo {
  final String code;
  final int discountPercent;
  final int maxDiscount;
  final int minFare;
  final DateTime expiryDate;
  final bool isActive;
  final String description;

  Promo({
    required this.code,
    required this.discountPercent,
    required this.maxDiscount,
    required this.minFare,
    required this.expiryDate,
    this.isActive = true,
    this.description = '',
  });

  factory Promo.fromJson(Map<String, dynamic> json) {
    return Promo(
      code: json['code'] ?? '',
      discountPercent: json['discountPercent'] ?? 0,
      maxDiscount: json['maxDiscount'] ?? 0,
      minFare: json['minFare'] ?? 0,
      expiryDate: DateTime.tryParse(json['expiryDate'] ?? '') ??
          DateTime.now().add(Duration(days: 365)),
      isActive: json['isActive'] ?? true,
      description: json['description'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'discountPercent': discountPercent,
      'maxDiscount': maxDiscount,
      'minFare': minFare,
      'expiryDate': expiryDate.toIso8601String(),
      'isActive': isActive,
      'description': description,
    };
  }

  Promo copyWith({
    String? code,
    int? discountPercent,
    int? maxDiscount,
    int? minFare,
    DateTime? expiryDate,
    bool? isActive,
    String? description,
  }) {
    return Promo(
      code: code ?? this.code,
      discountPercent: discountPercent ?? this.discountPercent,
      maxDiscount: maxDiscount ?? this.maxDiscount,
      minFare: minFare ?? this.minFare,
      expiryDate: expiryDate ?? this.expiryDate,
      isActive: isActive ?? this.isActive,
      description: description ?? this.description,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Promo &&
        other.code == code &&
        other.discountPercent == discountPercent &&
        other.maxDiscount == maxDiscount &&
        other.minFare == minFare &&
        other.expiryDate == expiryDate &&
        other.isActive == isActive &&
        other.description == description;
  }

  @override
  int get hashCode {
    return code.hashCode ^
        discountPercent.hashCode ^
        maxDiscount.hashCode ^
        minFare.hashCode ^
        expiryDate.hashCode ^
        isActive.hashCode ^
        description.hashCode;
  }
}

class Referral {
  final String referralCode;
  final int referralCount;
  final int totalReferralEarning;
  final DateTime createdAt;
  final bool isActive;

  Referral({
    required this.referralCode,
    this.referralCount = 0,
    this.totalReferralEarning = 0,
    required this.createdAt,
    this.isActive = true,
  });

  factory Referral.fromJson(Map<String, dynamic> json) {
    return Referral(
      referralCode: json['referralCode'] ?? '',
      referralCount: json['referralCount'] ?? 0,
      totalReferralEarning: json['totalReferralEarning'] ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      isActive: json['isActive'] ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'referralCode': referralCode,
      'referralCount': referralCount,
      'totalReferralEarning': totalReferralEarning,
      'createdAt': createdAt.toIso8601String(),
      'isActive': isActive,
    };
  }

  Referral copyWith({
    String? referralCode,
    int? referralCount,
    int? totalReferralEarning,
    DateTime? createdAt,
    bool? isActive,
  }) {
    return Referral(
      referralCode: referralCode ?? this.referralCode,
      referralCount: referralCount ?? this.referralCount,
      totalReferralEarning: totalReferralEarning ?? this.totalReferralEarning,
      createdAt: createdAt ?? this.createdAt,
      isActive: isActive ?? this.isActive,
    );
  }

  Referral addReferral() {
    return Referral(
      referralCode: referralCode,
      referralCount: referralCount + 1,
      totalReferralEarning: totalReferralEarning + 100,
      createdAt: createdAt,
      isActive: isActive,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Referral &&
        other.referralCode == referralCode &&
        other.referralCount == referralCount &&
        other.totalReferralEarning == totalReferralEarning &&
        other.createdAt == createdAt &&
        other.isActive == isActive;
  }

  @override
  int get hashCode {
    return referralCode.hashCode ^
        referralCount.hashCode ^
        totalReferralEarning.hashCode ^
        createdAt.hashCode ^
        isActive.hashCode;
  }
}

class ReferralReward {
  static const int referrerReward = 100;
  static const int newUserReward = 100;
}
