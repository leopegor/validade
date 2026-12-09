import 'package:flutter/material.dart';

import '../../domain/entities/expiration_urgency.dart';

class UrgencyBadge extends StatelessWidget {
  final ExpirationUrgency urgency;
  final int? daysRemaining;

  const UrgencyBadge({super.key, required this.urgency, this.daysRemaining});

  @override
  Widget build(BuildContext context) {
    String text = urgency.label;
    if (daysRemaining != null) {
      if (daysRemaining! < 0) {
        final abs = daysRemaining!.abs();
        text = 'Vencido há ${abs}d';
      } else if (daysRemaining == 0) {
        text = 'Vence Hoje!';
      } else if (daysRemaining == 1) {
        text = 'Vence Amanhã';
      } else {
        text = '$daysRemaining dias';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: urgency.backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: urgency.iconColor.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(urgency.icon, size: 15, color: urgency.iconColor),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: urgency.color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
