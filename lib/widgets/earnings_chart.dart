import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/earning.dart';
import '../utils/helpers.dart';

class EarningsChart extends StatelessWidget {
  final List<Earning> earnings;

  const EarningsChart({
    Key? key,
    required this.earnings,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (earnings.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No earnings data available'),
        ),
      );
    }

    final maxEarning = earnings
      .map((e) => e.totalEarnings)
      .reduce((a, b) => a > b ? a : b);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(earnings.length, (index) {
            final earning = earnings[index];
            final height = (earning.totalEarnings / maxEarning) * 150;
            final dayName = _getDayName(earning.date);

            return Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    Helpers.formatCurrency(earning.totalEarnings),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  SizedBox(height: 8),
                  Container(
                    width: 40,
                    height: height,
                    decoration: BoxDecoration(
                      color: AppTheme.accentColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    dayName,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  String _getDayName(DateTime date) {
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[date.weekday - 1];
  }
}

class EarningsBreakdown extends StatelessWidget {
  final double baseAmount;
  final double tips;
  final double deductions;

  const EarningsBreakdown({
    Key? key,
    required this.baseAmount,
    required this.tips,
    required this.deductions,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final total = baseAmount + tips - deductions;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            _buildBreakdownRow(
              context,
              'Delivery Earnings',
              baseAmount,
              AppTheme.successColor,
            ),
            Divider(height: 16),
            _buildBreakdownRow(
              context,
              'Tips',
              tips,
              AppTheme.infoColor,
            ),
            Divider(height: 16),
            _buildBreakdownRow(
              context,
              'Deductions',
              -deductions,
              AppTheme.errorColor,
            ),
            Divider(height: 16),
            _buildBreakdownRow(
              context,
              'Total',
              total,
              AppTheme.primaryColor,
              isBold: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBreakdownRow(
    BuildContext context,
    String label,
    double amount,
    Color color, {
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          Helpers.formatCurrency(amount.abs()),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: color,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
