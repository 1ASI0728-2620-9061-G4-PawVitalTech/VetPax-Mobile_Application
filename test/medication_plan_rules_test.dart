import 'package:flutter_test/flutter_test.dart';
import 'package:vetpax_frontend/features/vetpax/domain/medication_plan_rules.dart';

void main() {
  final today = DateTime.utc(2026, 11, 26, 12);

  test('considera activo un plan vigente incluyendo sus fechas limite', () {
    expect(
      isMedicationPlanActive({
        'status': 'Active',
        'startDate': '2026-11-26',
        'endDate': '2026-11-26',
      }, now: today),
      isTrue,
    );
    expect(
      isMedicationPlanActive({
        'status': 'Active',
        'startDate': '2026-11-01',
        'endDate': null,
      }, now: today),
      isTrue,
    );
  });

  test('excluye planes vencidos, futuros o desactivados', () {
    expect(
      isMedicationPlanActive({
        'status': 'Active',
        'startDate': '2026-11-01',
        'endDate': '2026-11-22',
      }, now: today),
      isFalse,
    );
    expect(
      isMedicationPlanActive({
        'status': 'Active',
        'startDate': '2026-12-01',
      }, now: today),
      isFalse,
    );
    expect(
      isMedicationPlanActive({
        'status': 'Inactive',
        'startDate': '2026-11-01',
      }, now: today),
      isFalse,
    );
  });
}
