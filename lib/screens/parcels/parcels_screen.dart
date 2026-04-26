import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/parcel.dart';
import '../../services/api_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/parcel_card.dart';

class ParcelsScreen extends StatefulWidget {
  @override
  State<ParcelsScreen> createState() => _ParcelsScreenState();
}

class _ParcelsScreenState extends State<ParcelsScreen> {
  final ApiService _apiService = ApiService();
  late Future<List<Parcel>> _parcelsFuture;
  String _selectedTab = 'All';

  @override
  void initState() {
    super.initState();
    _parcelsFuture = _apiService.getAssignedParcels('mock_token');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Parcels'),
        elevation: 0,
      ),
      body: Column(
        children: [
          // Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  _buildTabButton('All'),
                  _buildTabButton('Pending Pickup'),
                  _buildTabButton('In Transit'),
                  _buildTabButton('To Deliver'),
                ],
              ),
            ),
          ),

          // Parcel list
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                setState(() {
                  _parcelsFuture = _apiService.getAssignedParcels('mock_token');
                });
              },
              child: FutureBuilder<List<Parcel>>(
                future: _parcelsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(child: CircularProgressIndicator());
                  }

                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(child: Text('No parcels found'));
                  }

                  final parcels = _filterParcels(snapshot.data!);

                  if (parcels.isEmpty) {
                    return Center(child: Text('No parcels in this category'));
                  }

                  return ListView.builder(
                    itemCount: parcels.length,
                    itemBuilder: (context, index) {
                      final parcel = parcels[index];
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
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String label) {
    final isSelected = _selectedTab == label;
    return Padding(
      padding: EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _selectedTab = label);
        },
        selectedColor: AppTheme.primaryColor,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : AppTheme.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  List<Parcel> _filterParcels(List<Parcel> parcels) {
    switch (_selectedTab) {
      case 'Pending Pickup':
        return parcels.where((p) => p.status.toLowerCase() == 'pending').toList();
      case 'In Transit':
        return parcels.where((p) => p.status.toLowerCase() == 'in transit').toList();
      case 'To Deliver':
        return parcels.where((p) => p.status.toLowerCase() == 'to deliver').toList();
      default:
        return parcels;
    }
  }
}
