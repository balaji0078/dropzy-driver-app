class AppConstants {
  // App Info
  static const String appName = 'Dropzy Driver';
  static const String appVersion = '1.0.0';

  // API Configuration
  static const String apiBaseUrl = 'http://18.60.129.43:8080/api/v1';
  static const String loginEndpoint = '/drivers/login';
  static const String profileEndpoint = '/drivers/profile';
  static const String updateLocationEndpoint = '/drivers/location';
  static const String toggleAvailabilityEndpoint = '/drivers/availability';
  static const String assignedParcelsEndpoint = '/drivers/parcels/assigned';
  static const String updateParcelStatusEndpoint = '/drivers/parcels/status';
  static const String uploadParcelImageEndpoint = '/parcels/images';
  static const String walkInBookingEndpoint = '/bookings/walk-in';
  static const String generateEWayBillEndpoint = '/bookings/eway-bill';
  static const String routeEndpoint = '/drivers/route';
  static const String earningsEndpoint = '/drivers/earnings';

  // Parcel Status
  static const String statusPending = 'Pending';
  static const String statusPickedUp = 'Picked Up';
  static const String statusInTransit = 'In Transit';
  static const String statusDelivered = 'Delivered';
  static const String statusFailed = 'Delivery Failed';
  static const String statusReturned = 'Returned';

  // Parcel Types
  static const String typeDocument = 'Document';
  static const String typeParcel = 'Parcel';
  static const String typeMedicine = 'Medicine';
  static const String typeFood = 'Food';
  static const String typeElectronics = 'Electronics';
  static const String typeClothes = 'Clothes';
  static const String typeExcessBaggage = 'Excess Baggage';

  // Shared Preferences Keys
  static const String spTokenKey = 'auth_token';
  static const String spUserKey = 'user_data';
  static const String spIsLoggedInKey = 'is_logged_in';
  static const String spIsAvailableKey = 'is_available';
  static const String spLastLocationKey = 'last_location';

  // UI Configuration
  static const int defaultAnimationDuration = 300;
  static const int loadingTimeout = 30000;
}
