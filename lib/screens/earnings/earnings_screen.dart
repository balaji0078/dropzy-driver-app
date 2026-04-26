import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/earning.dart';
import '../../services/api_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/earnings_chart.dart';

class EarningsScreen extends StatefulWidget {
  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  final ApiService _apiService = ApiService();
  late Future<List<Earning>> _earningsFuture;
  String _selectedPeriod = 'Week';

  @override
  void initState() {
    super.initState();
    _loadEarnings();
  }

  void _loadEarnings() {
    _earningsFuture = _apiService.getEarnings('mock_token', days: _selectedPeriod == 'Week' ? 7 : 30);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Earnings'),
        elevation: 0,
      ),
      body: FutureBuilder<List<Earning>>(
        future: _earningsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(child: Text('No earnings data available'));
          }

          final earnings = snapshot.data!;
          final todayEarning = earnings.isNotEmpty ? earnings.first : null;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                // Today's earnings card
                if (todayEarning != null)
                  _buildTodayEarningsCard(context, todayEarning),
                SizedBox(height: 16),

                // Period selector
                _buildPeriodSelector(),
                SizedBox(height: 16),

                // Chart
                Card(
                  margin: EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Weekly Earnings',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      EarningsChart(earnings: earnings),
                    ],
                  ),
                ),
                SizedBox(height: 16),

                // Earnings breakdown
                if (todayEarning != null)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: EarningsBreakdown(
                      baseAmount: todayEarning.amount,
                      tips: todayEarning.tips,
                      deductions: todayEarning.deductions,
                    ),
                  ),
                SizedBox(height: 16),

                // Transaction history
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Transaction History',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(height: 12),
                _buildTransactionsList(context, earnings),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTodayEarningsCard(BuildContext context, Earning earning) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.primaryColor, AppTheme.primaryColor.withOpacity(0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Today's Earnings",
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 8),
          Text(
            Helpers.formatCurrency(earning.totalEarnings),
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildEarningStatItem(
                context,
                'Delivered',
                '${earning.parcelsDelivered}',
                Colors.white70,
              ),
              _buildEarningStatItem(
                context,
                'Base',
                Helpers.formatCurrency(earning.amount),
                Colors.white70,
              ),
              _buildEarningStatItem(
                context,
                'Tips',
                Helpers.formatCurrency(earning.tips),
                Colors.white70,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEarningStatItem(BuildContext context, String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
        SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodSelector() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(label: Text('Week'), value: 'Week'),
                ButtonSegment(label: Text('Month'), value: 'Month'),
              ],
              selected: {_selectedPeriod},
              onSelectionChanged: (value) {
                setState(() {
                  _selectedPeriod = value.first;
                  _loadEarnings();
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsList(BuildContext context, List<Earning> earnings) {
    return ListView.builder(
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      itemCount: earnings.length,
      itemBuilder: (context, index) {
        final earning = earnings[index];
        return Container(
          margin: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey[300]!),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Helpers.formatDate(earning.date),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '${earning.parcelsDelivered} parcel${earning.parcelsDelivered != 1 ? 's' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Helpers.formatCurrency(earning.totalEarnings),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.successColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (earning.tips > 0)
                    Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        '+${Helpers.formatCurrency(earning.tips)} tips',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppTheme.infoColor,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
