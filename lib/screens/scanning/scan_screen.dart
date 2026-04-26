import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/parcel.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/scan_overlay.dart';

class ScanScreen extends StatefulWidget {
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _barcodeController = TextEditingController();
  bool _isScanning = false;
  bool _isFlashOn = false;
  Parcel? _lastScannedParcel;
  List<String> _recentScans = [];

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  void _toggleScanning() {
    setState(() => _isScanning = !_isScanning);
  }

  void _toggleFlash() {
    setState(() => _isFlashOn = !_isFlashOn);
  }

  void _processScan(String barcode) {
    // Simulate parcel lookup
    setState(() {
      _recentScans.insert(0, barcode);
      if (_recentScans.length > 10) _recentScans.removeLast();

      _lastScannedParcel = Parcel(
        id: 'P${barcode.hashCode}',
        trackingId: barcode,
        senderId: 'SND001',
        senderName: 'Sender Name',
        senderPhone: '+91 99876 54321',
        senderCity: 'Source City',
        senderAddress: 'Sender Address',
        receiverId: 'RCV001',
        receiverName: 'Receiver Name',
        receiverPhone: '+91 98765 43210',
        receiverCity: 'Destination City',
        receiverAddress: 'Receiver Address',
        parcelType: 'Parcel',
        weight: 2.5,
        dimensions: '30x20x15 cm',
        status: 'Pending',
        createdAt: DateTime.now(),
        amount: 450.0,
        isFragile: false,
        isPerishable: false,
        isOversized: false,
      );

      _isScanning = false;
    });
  }

  void _markAsLoaded() {
    if (_lastScannedParcel != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_lastScannedParcel!.trackingId} marked as loaded'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      setState(() => _lastScannedParcel = null);
    }
  }

  void _markAsPickedUp() {
    if (_lastScannedParcel != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_lastScannedParcel!.trackingId} marked as picked up'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      setState(() => _lastScannedParcel = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Scan Parcel'),
          bottom: TabBar(
            tabs: [
              Tab(text: 'Camera'),
              Tab(text: 'Manual Entry'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Camera tab
            _buildCameraTab(),
            // Manual entry tab
            _buildManualEntryTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraTab() {
    return Stack(
      children: [
        Container(color: Colors.black),
        if (_isScanning)
          ScanOverlay(
            isScanning: true,
            isFlashOn: _isFlashOn,
            onFlashToggle: _toggleFlash,
          ),
        if (!_isScanning)
          Column(
            children: [
              SizedBox(height: 40),
              Expanded(
                child: Center(
                  child: Icon(Icons.camera_alt, color: Colors.white, size: 80),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(16),
                child: CustomButton(
                  label: _isScanning ? 'Stop Scanning' : 'Start Scanning',
                  onPressed: _toggleScanning,
                  width: double.infinity,
                ),
              ),
              if (_lastScannedParcel != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: ScanResultCard(
                    trackingId: _lastScannedParcel!.trackingId,
                    parcelType: _lastScannedParcel!.parcelType,
                    senderName: _lastScannedParcel!.senderName,
                    receiverName: _lastScannedParcel!.receiverName,
                    onAccept: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Parcel accepted')),
                      );
                      setState(() => _lastScannedParcel = null);
                    },
                    onReject: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Parcel rejected')),
                      );
                      setState(() => _lastScannedParcel = null);
                    },
                    onLoadParcel: _markAsLoaded,
                  ),
                ),
              SizedBox(height: 16),
              if (_recentScans.isNotEmpty)
                Container(
                  padding: EdgeInsets.all(16),
                  color: Colors.black.withOpacity(0.7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recent Scans',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      SizedBox(
                        height: 80,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _recentScans.length,
                          itemBuilder: (context, index) {
                            return Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Chip(
                                label: Text(
                                  _recentScans[index],
                                  style: TextStyle(color: Colors.white),
                                ),
                                backgroundColor: AppTheme.primaryColor,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildManualEntryTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: Column(
        children: [
          SizedBox(height: 24),
          Icon(Icons.qr_code_2, color: AppTheme.primaryColor, size: 60),
          SizedBox(height: 24),
          TextField(
            controller: _barcodeController,
            decoration: InputDecoration(
              labelText: 'Enter Barcode or RFID',
              hintText: 'DPZ2026001234',
              prefixIcon: Icon(Icons.qr_code),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onSubmitted: (value) {
              if (value.isNotEmpty) {
                _processScan(value);
                _barcodeController.clear();
              }
            },
          ),
          SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: CustomButton(
              label: 'Search Parcel',
              onPressed: () {
                if (_barcodeController.text.isNotEmpty) {
                  _processScan(_barcodeController.text);
                  _barcodeController.clear();
                }
              },
            ),
          ),
          SizedBox(height: 32),
          if (_lastScannedParcel != null)
            ScanResultCard(
              trackingId: _lastScannedParcel!.trackingId,
              parcelType: _lastScannedParcel!.parcelType,
              senderName: _lastScannedParcel!.senderName,
              receiverName: _lastScannedParcel!.receiverName,
              onAccept: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Parcel accepted')),
                );
                setState(() => _lastScannedParcel = null);
              },
              onReject: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Parcel rejected')),
                );
                setState(() => _lastScannedParcel = null);
              },
              onLoadParcel: _markAsPickedUp,
            ),
          if (_recentScans.isNotEmpty) ...[
            SizedBox(height: 32),
            Text(
              'Recent Scans',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 12),
            ListView.builder(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              itemCount: _recentScans.length,
              itemBuilder: (context, index) {
                return Card(
                  margin: EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: Icon(Icons.qr_code, color: AppTheme.primaryColor),
                    title: Text(_recentScans[index]),
                    subtitle: Text('${index + 1}. ${DateTime.now().toString().substring(0, 16)}'),
                    onTap: () {
                      _processScan(_recentScans[index]);
                    },
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
