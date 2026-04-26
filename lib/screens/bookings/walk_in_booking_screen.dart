import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../config/constants.dart';
import '../../config/theme.dart';
import '../../models/booking.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';

class WalkInBookingScreen extends StatefulWidget {
  @override
  State<WalkInBookingScreen> createState() => _WalkInBookingScreenState();
}

class _WalkInBookingScreenState extends State<WalkInBookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _senderNameController = TextEditingController();
  final _senderPhoneController = TextEditingController();
  final _senderCityController = TextEditingController();
  final _senderAddressController = TextEditingController();
  final _receiverNameController = TextEditingController();
  final _receiverPhoneController = TextEditingController();
  final _receiverCityController = TextEditingController();
  final _receiverAddressController = TextEditingController();
  final _weightController = TextEditingController();
  final _dimensionsController = TextEditingController();
  final _adjustmentReasonController = TextEditingController();

  String? _selectedParcelType;
  bool _isFragile = false;
  bool _isPerishable = false;
  bool _isOversized = false;
  bool _isLiquid = false;
  bool _isHazardous = false;
  double? _calculatedPrice;
  double? _adjustedPrice;
  String? _parcelImagePath;
  String? _bookingCode;
  String? _eWayBillNo;
  bool _isLoading = false;
  int _currentStep = 0;

  final ApiService _apiService = ApiService();

  @override
  void dispose() {
    _senderNameController.dispose();
    _senderPhoneController.dispose();
    _senderCityController.dispose();
    _senderAddressController.dispose();
    _receiverNameController.dispose();
    _receiverPhoneController.dispose();
    _receiverCityController.dispose();
    _receiverAddressController.dispose();
    _weightController.dispose();
    _dimensionsController.dispose();
    _adjustmentReasonController.dispose();
    super.dispose();
  }

  void _calculatePrice() {
    if (_selectedParcelType != null && _weightController.text.isNotEmpty) {
      final weight = double.tryParse(_weightController.text) ?? 0;
      _calculatedPrice = Helpers.calculatePrice(weight, _selectedParcelType!);
      setState(() {});
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image != null) {
      setState(() {
        _parcelImagePath = image.path;
      });
    }
  }

  void _generateBookingCode() {
    setState(() {
      _bookingCode = Helpers.generateTrackingId();
    });
  }

  Future<void> _generateEWayBill() async {
    if (_bookingCode == null) return;

    setState(() => _isLoading = true);
    try {
      final authProvider = context.read<AuthProvider>();
      if (authProvider.token != null) {
        _eWayBillNo = await _apiService.generateEWayBill(
          authProvider.token!,
          _bookingCode!,
        );
        setState(() {});
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _submitBooking() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      try {
        final booking = WalkInBooking(
          senderName: _senderNameController.text,
          senderPhone: _senderPhoneController.text,
          senderCity: _senderCityController.text,
          senderAddress: _senderAddressController.text,
          receiverName: _receiverNameController.text,
          receiverPhone: _receiverPhoneController.text,
          receiverCity: _receiverCityController.text,
          receiverAddress: _receiverAddressController.text,
          parcelType: _selectedParcelType ?? 'Parcel',
          weight: double.tryParse(_weightController.text) ?? 0,
          dimensions: _dimensionsController.text.isEmpty ? null : _dimensionsController.text,
          isFragile: _isFragile,
          isPerishable: _isPerishable,
          isOversized: _isOversized,
          isLiquid: _isLiquid,
          isHazardous: _isHazardous,
          calculatedPrice: _calculatedPrice ?? 0,
          adjustedPrice: _adjustedPrice,
          priceAdjustmentReason: _adjustmentReasonController.text.isEmpty ? null : _adjustmentReasonController.text,
          bookingCode: _bookingCode,
          eWayBillNo: _eWayBillNo,
          createdAt: DateTime.now(),
        );

        final authProvider = context.read<AuthProvider>();
        if (authProvider.token != null) {
          await _apiService.createWalkInBooking(authProvider.token!, booking);

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Booking created successfully!'),
                backgroundColor: AppTheme.successColor,
              ),
            );
            Navigator.of(context).pop();
          }
        }
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Walk-in Booking'),
        elevation: 0,
      ),
      body: Stepper(
        currentStep: _currentStep,
        onStepContinue: () {
          if (_currentStep < 3) {
            setState(() => _currentStep++);
          }
        },
        onStepCancel: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
          }
        },
        onStepTapped: (step) {
          setState(() => _currentStep = step);
        },
        steps: [
          // Step 1: Sender Information
          Step(
            title: Text('Sender Info'),
            isActive: _currentStep >= 0,
            content: Form(
              key: _currentStep == 0 ? _formKey : null,
              child: Column(
                children: [
                  CustomTextField(
                    label: 'Sender Name',
                    controller: _senderNameController,
                    prefixIcon: Icon(Icons.person),
                    validator: (value) {
                      if (value?.isEmpty ?? true) return 'Required';
                      return null;
                    },
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Phone',
                    controller: _senderPhoneController,
                    keyboardType: TextInputType.phone,
                    prefixIcon: Icon(Icons.phone),
                    validator: (value) {
                      if (value?.isEmpty ?? true) return 'Required';
                      if (!Helpers.isValidPhone(value!)) return 'Invalid phone';
                      return null;
                    },
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'City',
                    controller: _senderCityController,
                    prefixIcon: Icon(Icons.location_city),
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Address',
                    controller: _senderAddressController,
                    maxLines: 2,
                    prefixIcon: Icon(Icons.home),
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                ],
              ),
            ),
          ),

          // Step 2: Receiver Information
          Step(
            title: Text('Receiver Info'),
            isActive: _currentStep >= 1,
            content: Form(
              key: _currentStep == 1 ? _formKey : null,
              child: Column(
                children: [
                  CustomTextField(
                    label: 'Receiver Name',
                    controller: _receiverNameController,
                    prefixIcon: Icon(Icons.person),
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Phone',
                    controller: _receiverPhoneController,
                    keyboardType: TextInputType.phone,
                    prefixIcon: Icon(Icons.phone),
                    validator: (value) {
                      if (value?.isEmpty ?? true) return 'Required';
                      if (!Helpers.isValidPhone(value!)) return 'Invalid phone';
                      return null;
                    },
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'City',
                    controller: _receiverCityController,
                    prefixIcon: Icon(Icons.location_city),
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Address',
                    controller: _receiverAddressController,
                    maxLines: 2,
                    prefixIcon: Icon(Icons.home),
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                ],
              ),
            ),
          ),

          // Step 3: Package Details
          Step(
            title: Text('Package Details'),
            isActive: _currentStep >= 2,
            content: Form(
              key: _currentStep == 2 ? _formKey : null,
              child: Column(
                children: [
                  CustomDropdown(
                    label: 'Parcel Type',
                    value: _selectedParcelType,
                    items: [
                      AppConstants.typeDocument,
                      AppConstants.typeParcel,
                      AppConstants.typeMedicine,
                      AppConstants.typeFood,
                      AppConstants.typeElectronics,
                      AppConstants.typeClothes,
                      AppConstants.typeExcessBaggage,
                    ],
                    onChanged: (value) {
                      setState(() => _selectedParcelType = value);
                      _calculatePrice();
                    },
                    validator: (value) => (value?.isEmpty ?? true) ? 'Required' : null,
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Weight (kg)',
                    controller: _weightController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _calculatePrice(),
                    validator: (value) {
                      if (value?.isEmpty ?? true) return 'Required';
                      if (double.tryParse(value!) == null) return 'Invalid number';
                      return null;
                    },
                  ),
                  SizedBox(height: 16),
                  CustomTextField(
                    label: 'Dimensions (optional)',
                    controller: _dimensionsController,
                    hint: 'e.g., 30x20x15 cm',
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Conditions',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  SizedBox(height: 12),
                  _buildCheckbox('Fragile', _isFragile, (value) => setState(() => _isFragile = value ?? false)),
                  _buildCheckbox('Perishable', _isPerishable, (value) => setState(() => _isPerishable = value ?? false)),
                  _buildCheckbox('Oversized', _isOversized, (value) => setState(() => _isOversized = value ?? false)),
                  _buildCheckbox('Liquid', _isLiquid, (value) => setState(() => _isLiquid = value ?? false)),
                  _buildCheckbox('Hazardous', _isHazardous, (value) => setState(() => _isHazardous = value ?? false)),
                  SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _pickImage,
                    icon: Icon(Icons.camera_alt),
                    label: Text(_parcelImagePath != null ? 'Image Selected' : 'Take Photo'),
                  ),
                ],
              ),
            ),
          ),

          // Step 4: Pricing & Confirmation
          Step(
            title: Text('Confirm Booking'),
            isActive: _currentStep >= 3,
            content: Column(
              children: [
                if (_calculatedPrice != null)
                  Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Calculated Price',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          SizedBox(height: 8),
                          Text(
                            Helpers.formatCurrency(_calculatedPrice!),
                            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              color: AppTheme.accentColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                SizedBox(height: 16),
                CustomTextField(
                  label: 'Adjustment Reason (optional)',
                  controller: _adjustmentReasonController,
                  maxLines: 2,
                  hint: 'If you are changing the price',
                ),
                SizedBox(height: 16),
                if (_calculatedPrice != null && _adjustmentReasonController.text.isNotEmpty)
                  CustomTextField(
                    label: 'Adjusted Price',
                    hint: Helpers.formatCurrency(_calculatedPrice!),
                    onChanged: (value) {
                      _adjustedPrice = double.tryParse(value);
                    },
                  ),
                SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: CustomButton(
                        label: 'Generate Code',
                        onPressed: _generateBookingCode,
                        backgroundColor: AppTheme.primaryColor,
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: CustomButton(
                        label: 'Generate E-Way Bill',
                        onPressed: _bookingCode != null ? () => _generateEWayBill() : () {},
                        isLoading: _isLoading,
                        backgroundColor: AppTheme.accentColor,
                      ),
                    ),
                  ],
                ),
                if (_bookingCode != null)
                  Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.successColor.withOpacity(0.1),
                        border: Border.all(color: AppTheme.successColor),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Booking Code: $_bookingCode',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.successColor,
                        ),
                      ),
                    ),
                  ),
                if (_eWayBillNo != null)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.infoColor.withOpacity(0.1),
                        border: Border.all(color: AppTheme.infoColor),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'E-Way Bill: $_eWayBillNo',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.infoColor,
                        ),
                      ),
                    ),
                  ),
                SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: CustomButton(
                    label: 'Confirm & Book',
                    onPressed: _submitBooking,
                    isLoading: _isLoading,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckbox(String label, bool value, void Function(bool?) onChanged) {
    return CheckboxListTile(
      title: Text(label),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
    );
  }
}
