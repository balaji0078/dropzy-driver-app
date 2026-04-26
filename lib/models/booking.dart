class WalkInBooking {
  final String? id;
  final String senderName;
  final String senderPhone;
  final String senderCity;
  final String senderAddress;
  final String receiverName;
  final String receiverPhone;
  final String receiverCity;
  final String receiverAddress;
  final String parcelType;
  final double weight;
  final String? dimensions;
  final bool isFragile;
  final bool isPerishable;
  final bool isOversized;
  final bool isLiquid;
  final bool isHazardous;
  final double calculatedPrice;
  final double? adjustedPrice;
  final String? priceAdjustmentReason;
  final String? parcelImageUrl;
  final String? bookingCode;
  final String? eWayBillNo;
  final DateTime createdAt;

  WalkInBooking({
    this.id,
    required this.senderName,
    required this.senderPhone,
    required this.senderCity,
    required this.senderAddress,
    required this.receiverName,
    required this.receiverPhone,
    required this.receiverCity,
    required this.receiverAddress,
    required this.parcelType,
    required this.weight,
    this.dimensions,
    required this.isFragile,
    required this.isPerishable,
    required this.isOversized,
    this.isLiquid = false,
    this.isHazardous = false,
    required this.calculatedPrice,
    this.adjustedPrice,
    this.priceAdjustmentReason,
    this.parcelImageUrl,
    this.bookingCode,
    this.eWayBillNo,
    required this.createdAt,
  });

  factory WalkInBooking.fromJson(Map<String, dynamic> json) {
    return WalkInBooking(
      id: json['id'],
      senderName: json['senderName'] ?? '',
      senderPhone: json['senderPhone'] ?? '',
      senderCity: json['senderCity'] ?? '',
      senderAddress: json['senderAddress'] ?? '',
      receiverName: json['receiverName'] ?? '',
      receiverPhone: json['receiverPhone'] ?? '',
      receiverCity: json['receiverCity'] ?? '',
      receiverAddress: json['receiverAddress'] ?? '',
      parcelType: json['parcelType'] ?? '',
      weight: (json['weight'] ?? 0).toDouble(),
      dimensions: json['dimensions'],
      isFragile: json['isFragile'] ?? false,
      isPerishable: json['isPerishable'] ?? false,
      isOversized: json['isOversized'] ?? false,
      isLiquid: json['isLiquid'] ?? false,
      isHazardous: json['isHazardous'] ?? false,
      calculatedPrice: (json['calculatedPrice'] ?? 0).toDouble(),
      adjustedPrice: json['adjustedPrice'] != null ? (json['adjustedPrice']).toDouble() : null,
      priceAdjustmentReason: json['priceAdjustmentReason'],
      parcelImageUrl: json['parcelImageUrl'],
      bookingCode: json['bookingCode'],
      eWayBillNo: json['eWayBillNo'],
      createdAt: DateTime.parse(json['createdAt'] ?? DateTime.now().toIso8601String()),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'senderName': senderName,
      'senderPhone': senderPhone,
      'senderCity': senderCity,
      'senderAddress': senderAddress,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'receiverCity': receiverCity,
      'receiverAddress': receiverAddress,
      'parcelType': parcelType,
      'weight': weight,
      'dimensions': dimensions,
      'isFragile': isFragile,
      'isPerishable': isPerishable,
      'isOversized': isOversized,
      'isLiquid': isLiquid,
      'isHazardous': isHazardous,
      'calculatedPrice': calculatedPrice,
      'adjustedPrice': adjustedPrice,
      'priceAdjustmentReason': priceAdjustmentReason,
      'parcelImageUrl': parcelImageUrl,
      'bookingCode': bookingCode,
      'eWayBillNo': eWayBillNo,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  WalkInBooking copyWith({
    String? id,
    String? senderName,
    String? senderPhone,
    String? senderCity,
    String? senderAddress,
    String? receiverName,
    String? receiverPhone,
    String? receiverCity,
    String? receiverAddress,
    String? parcelType,
    double? weight,
    String? dimensions,
    bool? isFragile,
    bool? isPerishable,
    bool? isOversized,
    bool? isLiquid,
    bool? isHazardous,
    double? calculatedPrice,
    double? adjustedPrice,
    String? priceAdjustmentReason,
    String? parcelImageUrl,
    String? bookingCode,
    String? eWayBillNo,
    DateTime? createdAt,
  }) {
    return WalkInBooking(
      id: id ?? this.id,
      senderName: senderName ?? this.senderName,
      senderPhone: senderPhone ?? this.senderPhone,
      senderCity: senderCity ?? this.senderCity,
      senderAddress: senderAddress ?? this.senderAddress,
      receiverName: receiverName ?? this.receiverName,
      receiverPhone: receiverPhone ?? this.receiverPhone,
      receiverCity: receiverCity ?? this.receiverCity,
      receiverAddress: receiverAddress ?? this.receiverAddress,
      parcelType: parcelType ?? this.parcelType,
      weight: weight ?? this.weight,
      dimensions: dimensions ?? this.dimensions,
      isFragile: isFragile ?? this.isFragile,
      isPerishable: isPerishable ?? this.isPerishable,
      isOversized: isOversized ?? this.isOversized,
      isLiquid: isLiquid ?? this.isLiquid,
      isHazardous: isHazardous ?? this.isHazardous,
      calculatedPrice: calculatedPrice ?? this.calculatedPrice,
      adjustedPrice: adjustedPrice ?? this.adjustedPrice,
      priceAdjustmentReason: priceAdjustmentReason ?? this.priceAdjustmentReason,
      parcelImageUrl: parcelImageUrl ?? this.parcelImageUrl,
      bookingCode: bookingCode ?? this.bookingCode,
      eWayBillNo: eWayBillNo ?? this.eWayBillNo,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
