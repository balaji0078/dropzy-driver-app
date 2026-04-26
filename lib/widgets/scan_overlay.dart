import 'package:flutter/material.dart';
import '../config/theme.dart';

class ScanOverlay extends StatelessWidget {
  final bool isScanning;
  final VoidCallback? onFlashToggle;
  final bool isFlashOn;

  const ScanOverlay({
    Key? key,
    this.isScanning = false,
    this.onFlashToggle,
    this.isFlashOn = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Dark overlay
        Container(
          color: Colors.black.withOpacity(0.5),
        ),

        // Scan frame
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isScanning ? AppTheme.accentColor : Colors.white,
                    width: 3,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: isScanning
                  ? _buildScanningAnimation()
                  : SizedBox.expand(),
              ),
              SizedBox(height: 32),
              Text(
                isScanning ? 'Scanning...' : 'Align barcode with frame',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        // Top controls
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back button would go here
                  SizedBox.expand(),
                  if (onFlashToggle != null)
                    IconButton(
                      icon: Icon(
                        isFlashOn ? Icons.flash_on : Icons.flash_off,
                        color: Colors.white,
                        size: 28,
                      ),
                      onPressed: onFlashToggle,
                    ),
                ],
              ),
            ),
          ),
        ),

        // Bottom hint
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.all(16),
            color: Colors.black.withOpacity(0.3),
            child: SafeArea(
              child: Text(
                'Scan barcodes or RFID tags on parcels',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScanningAnimation() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(height: 40),
          Container(
            width: 2,
            height: 80,
            color: AppTheme.accentColor,
            margin: EdgeInsets.symmetric(vertical: 8),
          ),
          SizedBox(height: 40),
        ],
      ),
    );
  }
}

class ScanResultCard extends StatelessWidget {
  final String trackingId;
  final String? parcelType;
  final String? senderName;
  final String? receiverName;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onLoadParcel;

  const ScanResultCard({
    Key? key,
    required this.trackingId,
    this.parcelType,
    this.senderName,
    this.receiverName,
    this.onAccept,
    this.onReject,
    this.onLoadParcel,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.all(16),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Parcel Scanned',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.successColor,
              ),
            ),
            SizedBox(height: 16),
            _buildDetailRow('Tracking ID', trackingId),
            if (parcelType != null)
              _buildDetailRow('Type', parcelType!),
            if (senderName != null)
              _buildDetailRow('From', senderName!),
            if (receiverName != null)
              _buildDetailRow('To', receiverName!),
            SizedBox(height: 16),
            Row(
              children: [
                if (onReject != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorColor,
                        side: BorderSide(color: AppTheme.errorColor),
                      ),
                      child: Text('Reject'),
                    ),
                  ),
                if (onReject != null && (onAccept != null || onLoadParcel != null))
                  SizedBox(width: 8),
                if (onAccept != null)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onAccept,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.successColor,
                      ),
                      child: Text('Accept'),
                    ),
                  ),
                if (onLoadParcel != null)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onLoadParcel,
                      child: Text('Mark Loaded'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
