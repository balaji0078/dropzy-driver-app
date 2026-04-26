class DriverUser {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String vehiclePlate;
  final String licenseNo;
  final bool isVerified;
  final bool isAvailable;
  final double rating;
  final String? profileImageUrl;
  final String? vehicleType;
  final int totalDeliveries;
  final int onTimeDeliveries;

  DriverUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.vehiclePlate,
    required this.licenseNo,
    required this.isVerified,
    required this.isAvailable,
    required this.rating,
    this.profileImageUrl,
    this.vehicleType,
    required this.totalDeliveries,
    required this.onTimeDeliveries,
  });

  factory DriverUser.fromJson(Map<String, dynamic> json) {
    return DriverUser(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      phone: json['phone'] ?? '',
      vehiclePlate: json['vehiclePlate'] ?? '',
      licenseNo: json['licenseNo'] ?? '',
      isVerified: json['isVerified'] ?? false,
      isAvailable: json['isAvailable'] ?? false,
      rating: (json['rating'] ?? 0.0).toDouble(),
      profileImageUrl: json['profileImageUrl'],
      vehicleType: json['vehicleType'],
      totalDeliveries: json['totalDeliveries'] ?? 0,
      onTimeDeliveries: json['onTimeDeliveries'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'vehiclePlate': vehiclePlate,
      'licenseNo': licenseNo,
      'isVerified': isVerified,
      'isAvailable': isAvailable,
      'rating': rating,
      'profileImageUrl': profileImageUrl,
      'vehicleType': vehicleType,
      'totalDeliveries': totalDeliveries,
      'onTimeDeliveries': onTimeDeliveries,
    };
  }

  DriverUser copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? vehiclePlate,
    String? licenseNo,
    bool? isVerified,
    bool? isAvailable,
    double? rating,
    String? profileImageUrl,
    String? vehicleType,
    int? totalDeliveries,
    int? onTimeDeliveries,
  }) {
    return DriverUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      vehiclePlate: vehiclePlate ?? this.vehiclePlate,
      licenseNo: licenseNo ?? this.licenseNo,
      isVerified: isVerified ?? this.isVerified,
      isAvailable: isAvailable ?? this.isAvailable,
      rating: rating ?? this.rating,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      vehicleType: vehicleType ?? this.vehicleType,
      totalDeliveries: totalDeliveries ?? this.totalDeliveries,
      onTimeDeliveries: onTimeDeliveries ?? this.onTimeDeliveries,
    );
  }
}
