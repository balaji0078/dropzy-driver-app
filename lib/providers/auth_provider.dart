import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/constants.dart';
import '../models/user.dart';
import '../services/api_service.dart';

class AuthProvider extends ChangeNotifier {
  final ApiService _apiService = ApiService();

  DriverUser? _currentUser;
  String? _token;
  bool _isLoading = false;
  bool _isAvailable = false;
  String? _lastLocation;
  String? _errorMessage;

  // Getters
  DriverUser? get currentUser => _currentUser;
  String? get token => _token;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _token != null;
  bool get isAvailable => _isAvailable;
  String? get lastLocation => _lastLocation;
  String? get errorMessage => _errorMessage;

  // Initialize from saved preferences
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(AppConstants.spTokenKey);
    _isAvailable = prefs.getBool(AppConstants.spIsAvailableKey) ?? false;
    _lastLocation = prefs.getString(AppConstants.spLastLocationKey);

    if (_token != null) {
      await _loadProfile();
    }
    notifyListeners();
  }

  // Login
  Future<bool> login(String employeeId, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiService.login(employeeId, password);
      _token = response['token'];
      _currentUser = DriverUser.fromJson(response['user']);
      _isAvailable = _currentUser?.isAvailable ?? false;

      // Save to preferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConstants.spTokenKey, _token!);
      await prefs.setBool(AppConstants.spIsAvailableKey, _isAvailable);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Login failed: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // Load profile
  Future<void> _loadProfile() async {
    try {
      if (_token == null) return;
      _currentUser = await _apiService.getProfile(_token!);
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Failed to load profile: $e';
      notifyListeners();
    }
  }

  // Toggle availability
  Future<void> toggleAvailability(bool isAvailable) async {
    try {
      if (_token == null) return;

      final success = await _apiService.toggleAvailability(_token!, isAvailable);
      if (success) {
        _isAvailable = isAvailable;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(AppConstants.spIsAvailableKey, _isAvailable);
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = 'Failed to toggle availability: $e';
      notifyListeners();
    }
  }

  // Update location
  Future<void> updateLocation(double latitude, double longitude) async {
    try {
      if (_token == null) return;

      final locationStr = '$latitude,$longitude';
      final success = await _apiService.updateLocation(_token!, latitude, longitude);
      if (success) {
        _lastLocation = locationStr;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(AppConstants.spLastLocationKey, locationStr);
        notifyListeners();
      }
    } catch (e) {
      _errorMessage = 'Failed to update location: $e';
      notifyListeners();
    }
  }

  // Logout
  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConstants.spTokenKey);
      await prefs.remove(AppConstants.spIsAvailableKey);
      await prefs.remove(AppConstants.spLastLocationKey);

      _token = null;
      _currentUser = null;
      _isAvailable = false;
      _lastLocation = null;
      _errorMessage = null;

      notifyListeners();
    } catch (e) {
      _errorMessage = 'Logout failed: $e';
      notifyListeners();
    }
  }

  // Clear error
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
