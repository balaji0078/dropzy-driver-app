class Parcel {
  final String id;
  final String trackingId;
  final String senderId;
  final String senderName;
  final String senderPhone;
  final String senderCity;
  final String senderAddress;
  final String receiverId;
  final String receiverName;
  final String receiverPhone;
  final String receiverCity;
  final String receiverAddress;
  final String parcelType;
  final double weight;
  final String? dimensions;
  final String status;
  final DateTime createdAt;
  final DateTime? deliveredAt;
  final double amount;
  final String? senderSignature;
  final String? receiverSignature;
  final String? driverNotes;
  final List<String>? images;
  final String? rfidTag;
  final String? barcodeId;
  final bool isFragile;
  final bool isPerishable;
  final bool isOversized;
  final bool isLiquid;
  final bool isHazardous;
  final String? eWayBillNo;

  Parcel({
    required this.id,
    required this.trackingId,
    required this.senderId,
    required this.senderName,
    required this.senderPhone,
    required this.senderCity,
    required this.senderAddress,
    required this.receiverId,
    required this.receiverName,
    required this.receiverPhone,
    required this.receiverCity,
    required this.receiverAddress,
    required this.parcelType,
    required this.weight,
    this.dimensions,
    required this.status,
    required this.createdAt,
    this.deliveredAt,
    required this.amount,
    this.senderSignature,
    this.receiverSignature,
    this.driverNotes,
    this.images,
    this.rfidTag,
    this.barcodeId,
    required this.isFragile,
    required this.isPerishable,
    required this.isOversized,
    this.isLiquid = false,
    this.isHazardous = false,
    this.eWayBillNo,
  });

  factory Parcel.fromJson(Map<String, dynamic> json) {
    return Parcel(
      id: json['id'] ?? '',
      trackingId: json['trackingId'] ?? '',
      senderId: json['senderId'] ?? '',
      senderName: json['senderName'] ?? '',
      senderPhone: json['senderPhone'] ?? '',
      senderCity: json['senderCity'] ?? '',
      senderAddress: json['senderAddress'] ?? '',
      receiverId: json['receiverId'] ?? '',
      receiverName: json['receiverName'] ?? '',
      receiverPhone: json['receiverPhone'] ?? '',
      receiverCity: json['receiverCity'] ?? '',
      receiverAddress: json['receiverAddress'] ?? '',
      parcelType: json['parcelType'] ?? '',
      weight: (json['weight'] ?? 0).toDouble(),
      dimensions: json['dimensions'],
      status: json['status'] ?? '',
      createdAt: DateTime.parse(json['createdAt'] ?? DateTime.now().toIso8601String()),
      deliveredAt: json['deliveredAt'] != null ? DateTime.parse(json['deliveredAt']) : null,
      amount: (json['amount'] ?? 0).toDouble(),
      senderSignature: json['senderSignature'],
      receiverSignature: json['receiverSignature'],
      driverNotes: json['driverNotes'],
      images: List<String>.from(json['images'] ?? []),
      rfidTag: json['rfidTag'],
      barcodeId: json['barcodeId'],
      isFragile: json['isFragile'] ?? false,
      isPerishable: json['isPerishable'] ?? false,
      isOversized: json['isOversized'] ?? false,
      isLiquid: json['isLiquid'] ?? false,
      isHazardous: json['isHazardous'] ?? false,
      eWayBillNo: json['eWayBillNo'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'trackingId': trackingId,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhone': senderPhone,
      'senderCity': senderCity,
      'senderAddress': senderAddress,
      'receiverId': receiverId,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'receiverCity': receiverCity,
      'receiverAddress': receiverAddress,
      'parcelType': parcelType,
      'weight': weight,
      'dimensions': dimensions,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
      'deliveredAt': deliveredAt?.toIso8601String(),
      'amount': amount,
      'senderSignature': senderSignature,
      'receiverSignature': receiverSignature,
      'driverNotes': driverNotes,
      'images': images,
      'rfidTag': rfidTag,
      'barcodeId': barcodeId,
      'isFragile': isFragile,
      'isPerishable': isPerishable,
      'isOversized': isOversized,
      'isLiquid': isLiquid,
      'isHazardous': isHazardous,
      'eWayBillNo': eWayBillNo,
    };
  }

  Parcel copyWith({
    String? id,
    String? trackingId,
    String? senderId,
    String? senderName,
    String? senderPhone,
    String? senderCity,
    String? senderAddress,
    String? receiverId,
    String? receiverName,
    String? receiverPhone,
    String? receiverCity,
    String? receiverAddress,
    String? parcelType,
    double? weight,
    String? dimensions,
    String? status,
    DateTime? createdAt,
    DateTime? deliveredAt,
    double? amount,
    String? senderSignature,
    String? receiverSignature,
    String? driverNotes,
    List<String>? images,
    String? rfidTag,
    String? barcodeId,
    bool? isFragile,
    bool? isPerishable,
    bool? isOversized,
    bool? isLiquid,
    bool? isHazardous,
    String? eWayBillNo,
  }) {
    return Parcel(
      id: id ?? this.id,
      trackingId: trackingId ?? this.trackingId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderPhone: senderPhone ?? this.senderPhone,
      senderCity: senderCity ?? this.senderCity,
      senderAddress: senderAddress ?? this.senderAddress,
      receiverId: receiverId ?? this.receiverId,
      receiverName: receiverName ?? this.receiverName,
      receiverPhone: receiverPhone ?? this.receiverPhone,
      receiverCity: receiverCity ?? this.receiverCity,
      receiverAddress: receiverAddress ?? this.receiverAddress,
      parcelType: parcelType ?? this.parcelType,
      weight: weight ?? this.weight,
      dimensions: dimensions ?? this.dimensions,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      amount: amount ?? this.amount,
      senderSignature: senderSignature ?? this.senderSignature,
      receiverSignature: receiverSignature ?? this.receiverSignature,
      driverNotes: driverNotes ?? this.driverNotes,
      images: images ?? this.images,
      rfidTag: rfidTag ?? this.rfidTag,
      barcodeId: barcodeId ?? this.barcodeId,
      isFragile: isFragile ?? this.isFragile,
      isPerishable: isPerishable ?? this.isPerishable,
      isOversized: isOversized ?? this.isOversized,
      isLiquid: isLiquid ?? this.isLiquid,
      isHazardous: isHazardous ?? this.isHazardous,
      eWayBillNo: eWayBillNo ?? this.eWayBillNo,
    );
  }
}
