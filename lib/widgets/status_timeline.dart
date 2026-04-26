import 'package:flutter/material.dart';
import '../config/theme.dart';
import '../utils/helpers.dart';

class StatusTimeline extends StatelessWidget {
  final List<TimelineEvent> events;

  const StatusTimeline({
    Key? key,
    required this.events,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: events.length,
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      itemBuilder: (context, index) {
        final event = events[index];
        final isLast = index == events.length - 1;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Helpers.getStatusColor(event.status).withOpacity(0.2),
                    border: Border.all(
                      color: Helpers.getStatusColor(event.status),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Helpers.getStatusIcon(event.status),
                    color: Helpers.getStatusColor(event.status),
                    size: 20,
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: 60,
                    color: AppTheme.textTertiary,
                  ),
              ],
            ),
            SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.status,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      Helpers.formatDateTime(event.timestamp),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (event.description != null)
                      Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          event.description!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class TimelineEvent {
  final String status;
  final DateTime timestamp;
  final String? description;

  TimelineEvent({
    required this.status,
    required this.timestamp,
    this.description,
  });
}
