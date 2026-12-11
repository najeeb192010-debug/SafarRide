class Stop {
  final String id;
  final double lat;
  final double lng;
  final String address;
  final int order;
  final bool isPickup;
  final bool isDrop;
  final String stopName;

  Stop({
    required this.id,
    required this.lat,
    required this.lng,
    required this.address,
    required this.order,
    this.isPickup = false,
    this.isDrop = false,
    this.stopName = '',
  });

  factory Stop.fromJson(Map<String, dynamic> json) {
    return Stop(
      id: json['id'] ?? '',
      lat: (json['lat'] ?? 0).toDouble(),
      lng: (json['lng'] ?? 0).toDouble(),
      address: json['address'] ?? '',
      order: json['order'] ?? 0,
      isPickup: json['isPickup'] ?? false,
      isDrop: json['isDrop'] ?? false,
      stopName: json['stopName'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'lat': lat,
      'lng': lng,
      'address': address,
      'order': order,
      'isPickup': isPickup,
      'isDrop': isDrop,
      'stopName': stopName,
    };
  }

  Stop copyWith({
    String? id,
    double? lat,
    double? lng,
    String? address,
    int? order,
    bool? isPickup,
    bool? isDrop,
    String? stopName,
  }) {
    return Stop(
      id: id ?? this.id,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      address: address ?? this.address,
      order: order ?? this.order,
      isPickup: isPickup ?? this.isPickup,
      isDrop: isDrop ?? this.isDrop,
      stopName: stopName ?? this.stopName,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Stop &&
        other.id == id &&
        other.lat == lat &&
        other.lng == lng &&
        other.address == address &&
        other.order == order &&
        other.isPickup == isPickup &&
        other.isDrop == isDrop &&
        other.stopName == stopName;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        lat.hashCode ^
        lng.hashCode ^
        address.hashCode ^
        order.hashCode ^
        isPickup.hashCode ^
        isDrop.hashCode ^
        stopName.hashCode;
  }
}
