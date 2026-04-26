import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme.dart';
import '../../models/parcel.dart';
import '../../utils/helpers.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/status_timeline.dart';

class ParcelDetailScreen extends StatefulWidget {
  final Parcel parcel;

  const ParcelDetailScreen({required this.parcel});

  @override
  State<ParcelDetailScreen> createState() => _ParcelDetailScreenState();
}

class _ParcelDetailScreenState extends State<ParcelDetailScreen> {
  late Parcel _parcel;
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _parcel = widget.parcel;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _launchPhone(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _launchSMS(String phone) async {
    final uri = Uri(scheme: 'sms', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _updateParcelStatus(String newStatus) {
    setState(() {
      _parcel = _parcel.copyWith(status: newStatus);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Status updated to $newStatus'),
        backgroundColor: AppTheme.successColor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_parcel.trackingId),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            // Status card
            _buildStatusCard(),
            SizedBox(height: 16),

            // Parcel info
            _buildParcelInfoCard(),
            SizedBox(height: 16),

            // Sender card
            _buildContactCard(
              'Sender',
              _parcel.senderName,
              _parcel.senderPhone,
              _parcel.senderCity,
              _parcel.senderAddress,
            ),
            SizedBox(height: 16),

            // Receiver card
            _buildContactCard(
              'Receiver',
              _parcel.receiverName,
              _parcel.receiverPhone,
              _parcel.receiverCity,
              _parcel.receiverAddress,
            ),
            SizedBox(height: 16),

            // Timeline
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status Timeline',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 12),
                  StatusTimeline(
                    events: _buildTimelineEvents(),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16),

            // Action buttons
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: _buildActionButtons(),
            ),
            SizedBox(height: 16),

            // Notes section
            _buildNotesSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Helpers.getStatusColor(_parcel.status).withOpacity(0.1),
        border: Border.all(
          color: Helpers.getStatusColor(_parcel.status).withOpacity(0.3),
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
                'Current Status',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              SizedBox(height: 8),
              Text(
                _parcel.status,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Helpers.getStatusColor(_parcel.status),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          StatusBadge(status: _parcel.status, isLarge: true),
        ],
      ),
    );
  }

  Widget _buildParcelInfoCard() {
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
                'Package Details',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.accentColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _parcel.parcelType,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppTheme.accentColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          _buildDetailRow('Type', _parcel.parcelType),
          _buildDetailRow('Weight', Helpers.formatWeight(_parcel.weight)),
          if (_parcel.dimensions != null)
            _buildDetailRow('Dimensions', _parcel.dimensions!),
          _buildDetailRow('Amount', Helpers.formatCurrency(_parcel.amount)),
          if (_parcel.isFragile || _parcel.isPerishable || _parcel.isOversized)
            Padding(
              padding: EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 6,
                children: Helpers.getConditionBadges(
                  _parcel.isFragile,
                  _parcel.isPerishable,
                  _parcel.isOversized,
                  _parcel.isLiquid,
                  _parcel.isHazardous,
                )
                  .map((badge) => Chip(
                    label: Text(badge, style: TextStyle(fontSize: 11)),
                    backgroundColor: AppTheme.warningColor.withOpacity(0.2),
                    labelStyle: TextStyle(
                      color: AppTheme.warningColor,
                      fontSize: 11,
                    ),
                  ))
                  .toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContactCard(String title, String name, String phone, String city, String address) {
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
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 12),
          Text(
            name,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4),
          Text(
            city,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          SizedBox(height: 8),
          Text(
            address,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _launchPhone(phone),
                  icon: Icon(Icons.call, size: 16),
                  label: Text('Call'),
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launchSMS(phone),
                  icon: Icon(Icons.message, size: 16),
                  label: Text('SMS'),
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary)),
          Text(value, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        if (_parcel.status.toLowerCase() == 'pending')
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              label: 'Mark Picked Up',
              onPressed: () => _updateParcelStatus('Picked Up'),
            ),
          ),
        if (_parcel.status.toLowerCase() == 'picked up')
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              label: 'Mark In Transit',
              onPressed: () => _updateParcelStatus('In Transit'),
            ),
          ),
        if (_parcel.status.toLowerCase() == 'in transit')
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              label: 'Mark Delivered',
              onPressed: () => _updateParcelStatus('Delivered'),
            ),
          ),
      ],
    );
  }

  Widget _buildNotesSection() {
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
          Text(
            'Delivery Notes',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 12),
          TextField(
            controller: _notesController,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'Add notes about this delivery',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              label: 'Save Notes',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Notes saved')),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<TimelineEvent> _buildTimelineEvents() {
    final now = DateTime.now();
    final events = [
      TimelineEvent(
        status: 'Pending',
        timestamp: now.subtract(Duration(hours: 3)),
        description: 'Parcel assigned to you',
      ),
    ];

    if (_parcel.status.toLowerCase() != 'pending') {
      events.add(TimelineEvent(
        status: 'Picked Up',
        timestamp: now.subtract(Duration(hours: 2)),
        description: 'Parcel picked up from sender',
      ));
    }

    if (_parcel.status.toLowerCase() == 'in transit' || _parcel.status.toLowerCase() == 'delivered') {
      events.add(TimelineEvent(
        status: 'In Transit',
        timestamp: now.subtract(Duration(hours: 1)),
        description: 'On the way to destination',
      ));
    }

    if (_parcel.status.toLowerCase() == 'delivered') {
      events.add(TimelineEvent(
        status: 'Delivered',
        timestamp: now,
        description: 'Delivered to receiver',
      ));
    }

    return events;
  }
}
