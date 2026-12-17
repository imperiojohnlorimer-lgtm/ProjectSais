import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// "12 minutes late": an attendance record whose clock-in came after its
/// hours had started (AttendanceRecord.lateLabel).
class LatePill extends StatelessWidget {
  final String label;

  const LatePill({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.amber500.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppTheme.amber500,
        ),
      ),
    );
  }
}
