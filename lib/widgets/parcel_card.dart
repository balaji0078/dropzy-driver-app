import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../models/parcel.dart';
import '../utils/helpers.dart';
import 'status_badge.dart';

class ParcelCard extends StatelessWidget {
  final Parcel parcel;
  final VoidCallback? onTap;
  final bool showConditions;

  const ParcelCard({
    Key? key,
    required this.parcel,
    this.onTap,
    this.showConditions = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final conditions = Helpers.getConditionBadges(
      parcel.isFragile,
      parcel.isPerishable,
      parcel.isOversized,
      parcel.isLiquid,
      parcel.isHazardous,
    );

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          parcel.trackingId,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.primaryColor,
                              ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          parcel.parcelType,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: parcel.status),
                ],
              ),
              SizedBox(height: 12),

              // Sender to Receiver
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'From',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        SizedBox(height: 2),
                        Text(
                          parcel.senderName,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          parcel.senderCity,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward, color: AppTheme.textTertiary, size: 16),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'To',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        SizedBox(height: 2),
                        Text(
                          parcel.receiverName,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          parcel.receiverCity,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.textSecondary,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Weight and amount
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    Helpers.formatWeight(parcel.weight),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    Helpers.formatCurrency(parcel.amount),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                  ),
                  Text(
                    Helpers.calculateAge(parcel.createdAt),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                  ),
                ],
              ),

              // Conditions
              if (showConditions && conditions.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 4,
                    children: conditions
                      .map((condition) => Chip(
                        label: Text(
                          condition,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        backgroundColor: AppTheme.warningColor,
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ))
                      .toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
