import 'package:vetpax_frontend/core/utils/date_time_utils.dart';

bool isMedicationPlanActive(Map<String, dynamic> plan, {DateTime? now}) {
  if (plan['status']?.toString().toLowerCase() != 'active') return false;

  final startDate = DateTime.tryParse(plan['startDate']?.toString() ?? '');
  final endDate = DateTime.tryParse(plan['endDate']?.toString() ?? '');
  if (startDate == null) return false;

  final current = limaNow(now);
  final today = DateTime(current.year, current.month, current.day);
  final start = DateTime(startDate.year, startDate.month, startDate.day);
  final end = endDate == null
      ? null
      : DateTime(endDate.year, endDate.month, endDate.day);

  return !today.isBefore(start) && (end == null || !today.isAfter(end));
}
