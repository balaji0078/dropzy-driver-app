import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';

class Helpers {
  // Format currency to Indian Rupee format
  static String formatCurrency(double amount) {
    final formatter = NumberFormat('#,##,##0.00', 'en_IN');
    return '₹${formatter.format(amount)}';
  }

  // Format date as DD MMM YYYY
  static String formatDate(DateTime date) {
    return DateFormat('dd MMM yyyy').format(date);
  }

  // Format date time as DD MMM YYYY, HH:mm
  static String formatDateTime(DateTime dateTime) {
    return DateFormat('dd MMM yyyy, HH:mm').format(dateTime);
  }

  // Format time as HH:mm
  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm').format(dateTime);
  }

  // Get status color
  static Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return AppTheme.statusPending;
      case 'picked up':
        return AppTheme.warningColor;
      case 'in transit':
        return AppTheme.statusInTransit;
      case 'delivered':
        return AppTheme.statusDelivered;
      case 'delivery failed':
      case 'failed':
        return AppTheme.statusFailed;
      case 'returned':
        return AppTheme.warningColor;
      default:
        return AppTheme.textSecondary;
    }
  }

  // Get status icon
  static IconData getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.schedule;
      case 'picked up':
        return Icons.local_shipping;
      case 'in transit':
        return Icons.directions_car;
      case 'delivered':
        return Icons.check_circle;
      case 'delivery failed':
      case 'failed':
        return Icons.cancel;
      case 'returned':
        return Icons.undo;
      default:
        return Icons.info;
    }
  }

  // Validate email
  static bool isValidEmail(String email) {
    final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+');
    return emailRegex.hasMatch(email);
  }

  // Validate phone
  static bool isValidPhone(String phone) {
    final phoneRegex = RegExp(r'^[\+]?[(]?[0-9]{3}[)]?[-\s\.]?[0-9]{3}[-\s\.]?[0-9]{4,6}$');
    return phoneRegex.hasMatch(phone.replaceAll(RegExp(r'\s'), ''));
  }

  // Calculate distance string
  static String formatDistance(double km) {
    if (km < 1) {
      return '${(km * 1000).toStringAsFixed(0)}m';
    }
    return '${km.toStringAsFixed(1)}km';
  }

  // Format duration
  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;

    if (hours == 0) {
      return '${minutes}m';
    } else if (minutes == 0) {
      return '${hours}h';
    } else {
      return '${hours}h ${minutes}m';
    }
  }

  // Format weight
  static String formatWeight(double weight) {
    if (weight < 1) {
      return '${(weight * 1000).toStringAsFixed(0)}g';
    }
    return '${weight.toStringAsFixed(2)}kg';
  }

  // Get condition badge text
  static List<String> getConditionBadges(bool isFragile, bool isPerishable, bool isOversized, bool isLiquid, bool isHazardous) {
    final badges = <String>[];
    if (isFragile) badges.add('Fragile');
    if (isPerishable) badges.add('Perishable');
    if (isOversized) badges.add('Oversized');
    if (isLiquid) badges.add('Liquid');
    if (isHazardous) badges.add('Hazardous');
    return badges;
  }

  // Generate random tracking ID format
  static String generateTrackingId() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    return 'DPZ${DateTime.now().year}${(timestamp % 1000000).toString().padLeft(6, '0')}';
  }

  // Calculate age of parcel
  static String calculateAge(DateTime createdAt) {
    final now = DateTime.now();
    final difference = now.difference(createdAt);

    if (difference.inSeconds < 60) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  // Get initial letter avatar text
  static String getInitials(String name) {
    final parts = name.split(' ');
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  // Calculate price based on weight and type
  static double calculatePrice(double weight, String parcelType) {
    double basePrice = 100.0;
    double weightMultiplier = weight * 20;

    switch (parcelType.toLowerCase()) {
      case 'document':
        basePrice = 50.0;
        break;
      case 'medicine':
        basePrice = 150.0;
        break;
      case 'food':
        basePrice = 100.0;
        break;
      case 'electronics':
        basePrice = 200.0;
        break;
      case 'clothes':
        basePrice = 80.0;
        break;
      case 'excess baggage':
        basePrice = 300.0;
        break;
      default:
        basePrice = 100.0;
    }

    return basePrice + weightMultiplier;
  }

  // Format rating
  static String formatRating(double rating) {
    return rating.toStringAsFixed(1);
  }

  // Get rating color
  static Color getRatingColor(double rating) {
    if (rating >= 4.5) {
      return AppTheme.successColor;
    } else if (rating >= 3.5) {
      return AppTheme.warningColor;
    } else {
      return AppTheme.errorColor;
    }
  }
}
