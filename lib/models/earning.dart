class Earning {
  final String id;
  final DateTime date;
  final int parcelsDelivered;
  final double amount;
  final double tips;
  final double deductions;
  final List<EarningDetail> details;

  Earning({
    required this.id,
    required this.date,
    required this.parcelsDelivered,
    required this.amount,
    required this.tips,
    required this.deductions,
    required this.details,
  });

  factory Earning.fromJson(Map<String, dynamic> json) {
    return Earning(
      id: json['id'] ?? '',
      date: DateTime.parse(json['date'] ?? DateTime.now().toIso8601String()),
      parcelsDelivered: json['parcelsDelivered'] ?? 0,
      amount: (json['amount'] ?? 0).toDouble(),
      tips: (json['tips'] ?? 0).toDouble(),
      deductions: (json['deductions'] ?? 0).toDouble(),
      details: (json['details'] as List<dynamic>?)?.map((e) => EarningDetail.fromJson(e)).toList() ?? [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date.toIso8601String(),
      'parcelsDelivered': parcelsDelivered,
      'amount': amount,
      'tips': tips,
      'deductions': deductions,
      'details': details.map((e) => e.toJson()).toList(),
    };
  }

  double get totalEarnings => amount + tips - deductions;

  Earning copyWith({
    String? id,
    DateTime? date,
    int? parcelsDelivered,
    double? amount,
    double? tips,
    double? deductions,
    List<EarningDetail>? details,
  }) {
    return Earning(
      id: id ?? this.id,
      date: date ?? this.date,
      parcelsDelivered: parcelsDelivered ?? this.parcelsDelivered,
      amount: amount ?? this.amount,
      tips: tips ?? this.tips,
      deductions: deductions ?? this.deductions,
      details: details ?? this.details,
    );
  }
}

class EarningDetail {
  final String trackingId;
  final String receiverName;
  final double earningAmount;
  final double? tipAmount;
  final String status;

  EarningDetail({
    required this.trackingId,
    required this.receiverName,
    required this.earningAmount,
    this.tipAmount,
    required this.status,
  });

  factory EarningDetail.fromJson(Map<String, dynamic> json) {
    return EarningDetail(
      trackingId: json['trackingId'] ?? '',
      receiverName: json['receiverName'] ?? '',
      earningAmount: (json['earningAmount'] ?? 0).toDouble(),
      tipAmount: json['tipAmount'] != null ? (json['tipAmount']).toDouble() : null,
      status: json['status'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'trackingId': trackingId,
      'receiverName': receiverName,
      'earningAmount': earningAmount,
      'tipAmount': tipAmount,
      'status': status,
    };
  }
}
