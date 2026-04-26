import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/parcel.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/parcel_card.dart';

class DashboardScreen extends StatefulWidget {
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ApiService _apiService = ApiService();
  late Future<List<Parcel>> _parcelsFuture;

  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  void _refreshData() {
    final authProvider = context.read<AuthProvider>();
    if (authProvider.token != null) {
      _parcelsFuture = _apiService.getAssignedParcels(authProvider.token!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Dashboard'),
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _refreshData();
          setState(() {});
        },
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Status toggle section
              _buildStatusToggle(context),
              SizedBox(height: 24),

              // Summary cards
              _buildSummaryCards(context),
              SizedBox(height: 24),

              // Route info card
              _buildRouteCard(context),
              SizedBox(height: 24),

              // Next pickup/delivery
              _buildNextDeliveryCard(context),
              SizedBox(height: 24),

              // Quick actions
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    label: 'Walk-in Booking',
                    onPressed: () => Navigator.of(context).pushNamed('/booking-form'),
                    backgroundColor: AppTheme.accentColor,
                  ),
                ),
              ),
              SizedBox(height: 24),

              // Pending parcels
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Pending Parcels',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(height: 12),
              _buildPendingParcelsList(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusToggle(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        return Container(
          margin: EdgeInsets.symmetric(horizontal: 16),
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: authProvider.isAvailable ? AppTheme.successColor.withOpacity(0.1) : AppTheme.errorColor.withOpacity(0.1),
            border: Border.all(
              color: authProvider.isAvailable ? AppTheme.successColor : AppTheme.errorColor,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  SizedBox(height: 4),
                  Text(
                    authProvider.isAvailable ? 'Online' : 'Offline',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: authProvider.isAvailable ? AppTheme.successColor : AppTheme.errorColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Switch(
                value: authProvider.isAvailable,
                onChanged: (value) {
                  authProvider.toggleAvailability(value);
                },
                activeColor: AppTheme.successColor,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummaryCards(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Assigned',
                  '12',
                  Icons.inbox,
                  AppTheme.infoColor,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Delivered',
                  '8',
                  Icons.check_circle,
                  AppTheme.successColor,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Pending',
                  '4',
                  Icons.schedule,
                  AppTheme.warningColor,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  context,
                  'Earnings',
                  '₹1,850',
                  Icons.account_balance_wallet,
                  AppTheme.accentColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            SizedBox(height: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRouteCard(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current Route',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'HYD → MUM via Pune',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Icon(Icons.directions, color: Colors.white, size: 20),
            ],
          ),
          SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: 0.35,
              minHeight: 6,
              backgroundColor: Colors.white.withOpacity(0.3),
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Stop 3 of 7 - 35% complete',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNextDeliveryCard(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey[300]!),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Next Delivery',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Chip(
                label: Text('2.5 km', style: TextStyle(color: Colors.white)),
                backgroundColor: AppTheme.accentColor,
                padding: EdgeInsets.symmetric(horizontal: 8),
              ),
            ],
          ),
          SizedBox(height: 12),
          Text(
            'Priya Sharma',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            '456 IT Hub, Hinjewadi, Pune',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.access_time, size: 16, color: AppTheme.textSecondary),
              SizedBox(width: 6),
              Text(
                'ETA: 14:30',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Spacer(),
              ElevatedButton.icon(
                onPressed: () {},
                icon: Icon(Icons.navigation, size: 16),
                label: Text('Navigate'),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingParcelsList(BuildContext context) {
    return FutureBuilder<List<Parcel>>(
      future: _parcelsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('No parcels assigned'),
            ),
          );
        }

        final pendingParcels = snapshot.data!
          .where((p) => p.status.toLowerCase() != 'delivered')
          .toList();

        if (pendingParcels.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('No pending parcels'),
            ),
          );
        }

        return ListView.builder(
          shrinkWrap: true,
          physics: NeverScrollableScrollPhysics(),
          itemCount: pendingParcels.length,
          itemBuilder: (context, index) {
            final parcel = pendingParcels[index];
            return ParcelCard(
              parcel: parcel,
              onTap: () {
                Navigator.of(context).pushNamed(
                  '/parcel-detail',
                  arguments: parcel,
                );
              },
            );
          },
        );
      },
    );
  }
}
