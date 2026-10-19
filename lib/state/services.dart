import '../core/api_client.dart';
import '../services/auth_service.dart';
import '../services/shipments_service.dart';

/// Container wiring driver services to one shared ApiClient.
class Services {
  Services() : api = ApiClient() {
    auth = AuthService(api);
    shipments = ShipmentsService(api);
  }

  final ApiClient api;
  late final AuthService auth;
  late final ShipmentsService shipments;
}
