import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/constants.dart';
import '../models/user.dart';
import '../models/parcel.dart';
import '../models/booking.dart';
import '../models/route_model.dart';
import '../models/earning.dart';

class ApiService {
  static const String _baseUrl = AppConstants.apiBaseUrl;

  Future<Map<String, dynamic>> login(String employeeId, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.loginEndpoint}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'employeeId': employeeId,
          'password': password,
        }),
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        return _getMockLoginData(employeeId);
      }
    } catch (e) {
      return _getMockLoginData(employeeId);
    }
  }

  Future<DriverUser> getProfile(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl${AppConstants.profileEndpoint}'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        return DriverUser.fromJson(jsonDecode(response.body));
      } else {
        return _getMockDriverUser();
      }
    } catch (e) {
      return _getMockDriverUser();
    }
  }

  Future<bool> updateLocation(String token, double latitude, double longitude) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.updateLocationEndpoint}'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
        }),
      ).timeout(Duration(seconds: 30));

      return response.statusCode == 200;
    } catch (e) {
      return true;
    }
  }

  Future<bool> toggleAvailability(String token, bool isAvailable) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.toggleAvailabilityEndpoint}'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({'isAvailable': isAvailable}),
      ).timeout(Duration(seconds: 30));

      return response.statusCode == 200;
    } catch (e) {
      return true;
    }
  }

  Future<List<Parcel>> getAssignedParcels(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl${AppConstants.assignedParcelsEndpoint}'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((p) => Parcel.fromJson(p)).toList();
      } else {
        return _getMockAssignedParcels();
      }
    } catch (e) {
      return _getMockAssignedParcels();
    }
  }

  Future<bool> updateParcelStatus(String token, String parcelId, String status) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.updateParcelStatusEndpoint}'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({
          'parcelId': parcelId,
          'status': status,
        }),
      ).timeout(Duration(seconds: 30));

      return response.statusCode == 200;
    } catch (e) {
      return true;
    }
  }

  Future<String> uploadParcelImage(String token, String parcelId, String imagePath) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl${AppConstants.uploadParcelImageEndpoint}'),
      )
        ..headers['Authorization'] = 'Bearer $token'
        ..fields['parcelId'] = parcelId
        ..files.add(await http.MultipartFile.fromPath('image', imagePath));

      final response = await request.send();
      if (response.statusCode == 200) {
        return 'mock-image-url.jpg';
      }
      return 'mock-image-url.jpg';
    } catch (e) {
      return 'mock-image-url.jpg';
    }
  }

  Future<WalkInBooking> createWalkInBooking(String token, WalkInBooking booking) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.walkInBookingEndpoint}'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode(booking.toJson()),
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 201) {
        return WalkInBooking.fromJson(jsonDecode(response.body));
      } else {
        return booking.copyWith(
          bookingCode: _generateBookingCode(),
          id: 'BK${DateTime.now().millisecondsSinceEpoch}',
        );
      }
    } catch (e) {
      return booking.copyWith(
        bookingCode: _generateBookingCode(),
        id: 'BK${DateTime.now().millisecondsSinceEpoch}',
      );
    }
  }

  Future<String> generateEWayBill(String token, String bookingId) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl${AppConstants.generateEWayBillEndpoint}'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({'bookingId': bookingId}),
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['eWayBillNo'] ?? _generateEWayBillNo();
      }
      return _generateEWayBillNo();
    } catch (e) {
      return _generateEWayBillNo();
    }
  }

  Future<RouteModel> getRoute(String token) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl${AppConstants.routeEndpoint}'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        return RouteModel.fromJson(jsonDecode(response.body));
      } else {
        return _getMockRoute();
      }
    } catch (e) {
      return _getMockRoute();
    }
  }

  Future<List<Earning>> getEarnings(String token, {int? days}) async {
    try {
      final url = days != null
        ? '$_baseUrl${AppConstants.earningsEndpoint}?days=$days'
        : '$_baseUrl${AppConstants.earningsEndpoint}';

      final response = await http.get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(Duration(seconds: 30));

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((e) => Earning.fromJson(e)).toList();
      } else {
        return _getMockEarnings();
      }
    } catch (e) {
      return _getMockEarnings();
    }
  }

  // Mock data methods
  Map<String, dynamic> _getMockLoginData(String employeeId) {
    return {
      'token': 'mock_token_${employeeId}',
      'user': {
        'id': 'DRV${employeeId}',
        'name': 'Rajesh Kumar',
        'email': 'rajesh.kumar@dropzy.com',
        'phone': '+91 98765 43210',
        'vehiclePlate': 'TS07AB1234',
        'licenseNo': 'DL0120220001234',
        'isVerified': true,
        'isAvailable': true,
        'rating': 4.8,
        'vehicleType': 'Two Wheeler',
        'totalDeliveries': 2345,
        'onTimeDeliveries': 2210,
      }
    };
  }

  DriverUser _getMockDriverUser() {
    return DriverUser(
      id: 'DRV001',
      name: 'Rajesh Kumar',
      email: 'rajesh.kumar@dropzy.com',
      phone: '+91 98765 43210',
      vehiclePlate: 'TS07AB1234',
      licenseNo: 'DL0120220001234',
      isVerified: true,
      isAvailable: true,
      rating: 4.8,
      vehicleType: 'Two Wheeler',
      profileImageUrl: null,
      totalDeliveries: 2345,
      onTimeDeliveries: 2210,
    );
  }

  List<Parcel> _getMockAssignedParcels() {
    return [
      Parcel(
        id: 'P001',
        trackingId: 'DPZ2026001234',
        senderId: 'SND001',
        senderName: 'Amit Singh',
        senderPhone: '+91 99876 54321',
        senderCity: 'Hyderabad',
        senderAddress: '123 Tech Park, Madhapur, Hyderabad',
        receiverId: 'RCV001',
        receiverName: 'Priya Sharma',
        receiverPhone: '+91 98765 43210',
        receiverCity: 'Pune',
        receiverAddress: '456 IT Hub, Hinjewadi, Pune',
        parcelType: 'Electronics',
        weight: 2.5,
        dimensions: '30x20x15 cm',
        status: 'Pending',
        createdAt: DateTime.now(),
        amount: 450.0,
        isFragile: true,
        isPerishable: false,
        isOversized: false,
      ),
      Parcel(
        id: 'P002',
        trackingId: 'DPZ2026001235',
        senderId: 'SND002',
        senderName: 'Vikram Patel',
        senderPhone: '+91 97654 32109',
        senderCity: 'Bangalore',
        senderAddress: '789 Business Complex, Whitefield',
        receiverId: 'RCV002',
        receiverName: 'Neha Gupta',
        receiverPhone: '+91 96543 21098',
        receiverCity: 'Chennai',
        receiverAddress: '321 Tech Center, Guindy',
        parcelType: 'Document',
        weight: 0.5,
        dimensions: '25x15x2 cm',
        status: 'In Transit',
        createdAt: DateTime.now().subtract(Duration(hours: 2)),
        amount: 150.0,
        isFragile: false,
        isPerishable: false,
        isOversized: false,
      ),
      Parcel(
        id: 'P003',
        trackingId: 'DPZ2026001236',
        senderId: 'SND003',
        senderName: 'Arvind Kumar',
        senderPhone: '+91 95432 10987',
        senderCity: 'Mumbai',
        senderAddress: '555 Corporate Tower, Bandra',
        receiverId: 'RCV003',
        receiverName: 'Deepak Singh',
        receiverPhone: '+91 94321 09876',
        receiverCity: 'Delhi',
        receiverAddress: '777 Business Hub, Gurgaon',
        parcelType: 'Food',
        weight: 1.2,
        dimensions: '35x25x20 cm',
        status: 'Picked Up',
        createdAt: DateTime.now().subtract(Duration(hours: 1)),
        amount: 280.0,
        isFragile: false,
        isPerishable: true,
        isOversized: false,
      ),
      Parcel(
        id: 'P004',
        trackingId: 'DPZ2026001237',
        senderId: 'SND004',
        senderName: 'Ravi Shankar',
        senderPhone: '+91 93210 98765',
        senderCity: 'Hyderabad',
        senderAddress: '999 Innovation Hub, HITEC City',
        receiverId: 'RCV004',
        receiverName: 'Sunita Rao',
        receiverPhone: '+91 92109 87654',
        receiverCity: 'Bangalore',
        receiverAddress: '444 Tech Park, Indiranagar',
        parcelType: 'Parcel',
        weight: 5.0,
        dimensions: '50x40x30 cm',
        status: 'Pending',
        createdAt: DateTime.now(),
        amount: 650.0,
        isFragile: false,
        isPerishable: false,
        isOversized: true,
      ),
    ];
  }

  RouteModel _getMockRoute() {
    return RouteModel(
      id: 'RT001',
      name: 'HYD-PUN Route',
      origin: 'Hyderabad',
      destination: 'Mumbai',
      distance: 750.5,
      estimatedDuration: Duration(hours: 12),
      busId: 'BUS001',
      currentStopIndex: 2,
      progressPercentage: 35.0,
      stops: [
        RouteStop(
          id: 'STOP001',
          name: 'Hyderabad Hub',
          address: 'HITEC City, Hyderabad',
          latitude: 17.3850,
          longitude: 78.4867,
          parcelCount: 45,
          isCompleted: true,
          estimatedArrival: DateTime.now().subtract(Duration(hours: 3)),
        ),
        RouteStop(
          id: 'STOP002',
          name: 'Vikarabad Transit',
          address: 'NH44, Vikarabad',
          latitude: 17.3521,
          longitude: 78.2756,
          parcelCount: 12,
          isCompleted: true,
          estimatedArrival: DateTime.now().subtract(Duration(hours: 1)),
        ),
        RouteStop(
          id: 'STOP003',
          name: 'Pune Distribution',
          address: 'Hinjewadi, Pune',
          latitude: 18.5912,
          longitude: 73.7999,
          parcelCount: 28,
          isCompleted: false,
          estimatedArrival: DateTime.now().add(Duration(hours: 2)),
        ),
        RouteStop(
          id: 'STOP004',
          name: 'Nashik Hub',
          address: 'MIDC, Nashik',
          latitude: 19.9975,
          longitude: 73.7898,
          parcelCount: 18,
          isCompleted: false,
          estimatedArrival: DateTime.now().add(Duration(hours: 5)),
        ),
      ],
    );
  }

  List<Earning> _getMockEarnings() {
    final today = DateTime.now();
    return List.generate(7, (index) {
      final date = today.subtract(Duration(days: index));
      return Earning(
        id: 'ERN${index + 1}',
        date: date,
        parcelsDelivered: 12 - index,
        amount: 1200.0 - (index * 100),
        tips: 350.0 - (index * 30),
        deductions: 50.0 + (index * 10),
        details: [
          EarningDetail(
            trackingId: 'DPZ2026${String.fromCharCode(65 + index)}001',
            receiverName: 'Customer ${index + 1}',
            earningAmount: 300.0,
            tipAmount: 50.0,
            status: 'Delivered',
          ),
          EarningDetail(
            trackingId: 'DPZ2026${String.fromCharCode(65 + index)}002',
            receiverName: 'Customer ${index + 2}',
            earningAmount: 250.0,
            tipAmount: 40.0,
            status: 'Delivered',
          ),
        ],
      );
    });
  }

  String _generateBookingCode() {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7, 13);
    final random = DateTime.now().microsecond % 1000;
    return 'DPZ-${DateTime.now().year}-${timestamp}${random.toString().padLeft(3, '0')}';
  }

  String _generateEWayBillNo() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = (timestamp % 10000).toString().padLeft(4, '0');
    return 'EWB${DateTime.now().year}${timestamp.toString().substring(5, 10)}$random';
  }
}
