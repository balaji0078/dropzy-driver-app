class RouteModel {
  final String id;
  final String name;
  final String origin;
  final String destination;
  final List<RouteStop> stops;
  final double distance;
  final Duration estimatedDuration;
  final String busId;
  final int currentStopIndex;
  final double progressPercentage;

  RouteModel({
    required this.id,
    required this.name,
    required this.origin,
    required this.destination,
    required this.stops,
    required this.distance,
    required this.estimatedDuration,
    required this.busId,
    required this.currentStopIndex,
    required this.progressPercentage,
  });

  factory RouteModel.fromJson(Map<String, dynamic> json) {
    final stops = (json['stops'] as List<dynamic>?)?.map((e) => RouteStop.fromJson(e)).toList() ?? [];
    final estimatedMinutes = json['estimatedDurationMinutes'] ?? 0;

    return RouteModel(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      origin: json['origin'] ?? '',
      destination: json['destination'] ?? '',
      stops: stops,
      distance: (json['distance'] ?? 0).toDouble(),
      estimatedDuration: Duration(minutes: estimatedMinutes),
      busId: json['busId'] ?? '',
      currentStopIndex: json['currentStopIndex'] ?? 0,
      progressPercentage: (json['progressPercentage'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'origin': origin,
      'destination': destination,
      'stops': stops.map((e) => e.toJson()).toList(),
      'distance': distance,
      'estimatedDurationMinutes': estimatedDuration.inMinutes,
      'busId': busId,
      'currentStopIndex': currentStopIndex,
      'progressPercentage': progressPercentage,
    };
  }

  String get nextStopName {
    if (currentStopIndex < stops.length) {
      return stops[currentStopIndex].name;
    }
    return destination;
  }

  String get progressText {
    return 'Stop ${currentStopIndex + 1} of ${stops.length}';
  }
}

class RouteStop {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final int parcelCount;
  final bool isCompleted;
  final DateTime estimatedArrival;

  RouteStop({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.parcelCount,
    required this.isCompleted,
    required this.estimatedArrival,
  });

  factory RouteStop.fromJson(Map<String, dynamic> json) {
    return RouteStop(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      address: json['address'] ?? '',
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      parcelCount: json['parcelCount'] ?? 0,
      isCompleted: json['isCompleted'] ?? false,
      estimatedArrival: DateTime.parse(json['estimatedArrival'] ?? DateTime.now().toIso8601String()),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'parcelCount': parcelCount,
      'isCompleted': isCompleted,
      'estimatedArrival': estimatedArrival.toIso8601String(),
    };
  }
}
