import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:vetpax_frontend/core/api/api_client.dart';
import 'package:vetpax_frontend/features/appointments/data/datasources/appointments_remote_data_source.dart';
import 'package:vetpax_frontend/features/appointments/data/repositories/appointments_repository_impl.dart';
import 'package:vetpax_frontend/features/appointments/domain/entities/appointment.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/get_my_appointments.dart';
import 'test_support.dart';

Map<String, dynamic> _appt(String id, {String date = '2026-11-12', String start = '10:30:00', String end = '11:00:00', String status = 'Pending'}) => {
      'appointmentId': id, 'ownerId': 'o1', 'petId': 'p1', 'clinicId': 'c1', 'veterinarianId': 'v1',
      'date': date, 'startTime': start, 'endTime': end, 'reason': 'Control', 'status': status,
      'clinicalAttentionId': status == 'Attended' ? 'att-1' : null,
      'createdAt': '2026-11-01T10:00:00Z', 'updatedAt': '2026-11-01T10:00:00Z',
    };

AppointmentsRepositoryImpl _repo(ApiClient api) => AppointmentsRepositoryImpl(
      remote: AppointmentsRemoteDataSource(api),
    );

// "Ahora" fijo en Lima: martes 10/11/2026 12:00.
DateTime _now() => DateTime(2026, 11, 10, 12);

void main() {
  group('Entidades', () {
    test('Appointment.fromJson y etiquetas de hora', () {
      final a = Appointment.fromJson(_appt('a1'));
      expect(a.id, 'a1');
      expect(a.status, AppointmentStatus.pending);
      expect(a.startLabel, '10:30');
      expect(a.endLabel, '11:00');
      expect(a.startsAt, DateTime(2026, 11, 12, 10, 30));
    });

    test('vigente y modificable según la hora de Lima', () {
      final future = Appointment.fromJson(_appt('a1'));
      final ongoing = Appointment.fromJson(_appt('a2', date: '2026-11-10', start: '11:45:00', end: '12:15:00'));
      final cancelled = Appointment.fromJson(_appt('a3', status: 'Cancelled'));
      expect(future.isUpcoming(_now()), isTrue);
      expect(future.canModify(_now()), isTrue);
      expect(ongoing.isUpcoming(_now()), isTrue);   // aún no termina
      expect(ongoing.canModify(_now()), isFalse);   // ya empezó
      expect(cancelled.isUpcoming(_now()), isFalse);
      expect(cancelled.canModify(_now()), isFalse);
    });

    test('estado desconocido no rompe', () {
      expect(appointmentStatusFrom('Algo'), AppointmentStatus.unknown);
      expect(appointmentStatusFrom(null), AppointmentStatus.unknown);
      expect(appointmentStatusFrom('Attended'), AppointmentStatus.attended);
    });

    test('Availability.fromJson', () {
      final a = Availability.fromJson({
        'clinicId': 'c1', 'veterinarianId': 'v1', 'date': '2026-11-12', 'timeZoneId': 'America/Lima',
        'durationMinutes': 30, 'slots': [{'startTime': '09:00:00', 'endTime': '09:30:00'}, {'startTime': '09:30:00', 'endTime': '10:00:00'}],
      });
      expect(a.slots, hasLength(2));
      expect(a.slots.first.label, '09:00');
      expect(a.durationMinutes, 30);
    });
  });

  group('GetMyAppointments', () {
    test('separa próximas (ascendente) y anteriores (más reciente primero)', () async {
      final data = [
        _appt('late', date: '2026-12-01'),
        _appt('soon', date: '2026-11-11'),
        _appt('old1', date: '2026-10-01'),
        _appt('old2', date: '2026-10-20'),
        _appt('cancelled', date: '2026-11-20', status: 'Cancelled'),
      ];
      final api = apiWith((r) async {
        expect(r.url.path, '/api/v1/me/appointments');
        return http.Response(jsonEncode(data), 200);
      });
      final result = await GetMyAppointments(_repo(api), clock: _now)();
      expect(result.upcoming.map((a) => a.id).toList(), ['soon', 'late']);
      expect(result.past.map((a) => a.id).toList(), ['cancelled', 'old2', 'old1']);
    });
  });

  group('Repositorio', () {
    test('vincula la mascota antes de agendar y envía el cuerpo correcto', () async {
      final methods = <String>[];
      late Map<String, dynamic> sent;
      final api = apiWith((r) async {
        methods.add(r.method);
        if (r.method == 'PUT') {
          expect(r.url.path, '/api/v1/pets/p1/clinics/c1');
          return http.Response('', 204);
        }
        expect(r.url.path, '/api/v1/appointments');
        sent = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
        return http.Response(jsonEncode(_appt('new-1')), 201);
      });
      final appt = await _repo(api).book(
          petId: 'p1', clinicId: 'c1', veterinarianId: 'v1', date: '2026-11-12', startTime: '10:30:00', reason: 'Control');
      expect(appt.id, 'new-1');
      expect(methods, ['PUT', 'POST']);
      expect(sent, {'petId': 'p1', 'clinicId': 'c1', 'veterinarianId': 'v1', 'date': '2026-11-12', 'startTime': '10:30:00', 'reason': 'Control'});
    });

    test('el listado vacío y los errores provienen del backend', () async {
      final emptyApi = apiWith((r) async => http.Response('[]', 200));
      expect(await _repo(emptyApi).getMyAppointments(), isEmpty);
      final api = apiWith((r) async => throw http.ClientException('sin red'));
      await expectLater(_repo(api).getMyAppointments(), throwsA(isA<http.ClientException>()));
    });

    test('cancelar y reprogramar usan PATCH con la operación correcta', () async {
      final bodies = <Map<String, dynamic>>[];
      final api = apiWith((r) async {
        expect(r.method, 'PATCH');
        expect(r.url.path, '/api/v1/appointments/a1');
        bodies.add(Map<String, dynamic>.from(jsonDecode(r.body) as Map));
        return http.Response(jsonEncode(_appt('a1', status: bodies.length == 1 ? 'Cancelled' : 'Pending')), 200);
      });
      final repo = _repo(api);
      final cancelled = await repo.cancel('a1');
      await repo.reschedule('a1', date: '2026-11-15', startTime: '09:00:00');
      expect(cancelled.status, AppointmentStatus.cancelled);
      expect(bodies[0], {'operation': 'cancel'});
      expect(bodies[1], {'operation': 'reschedule', 'date': '2026-11-15', 'startTime': '09:00:00'});
    });

    test('mascotas y disponibilidad usan los parámetros del backend', () async {
      final api = apiWith((r) async {
        if (r.url.path.endsWith('/pets')) return http.Response(jsonEncode([{'petId': 'p1', 'name': 'Luna', 'species': 'Dog'}]), 200);
        expect(r.url.queryParameters, {'clinicId': 'c1', 'veterinarianId': 'v1', 'date': '2026-11-12'});
        return http.Response(jsonEncode({'clinicId': 'c1', 'veterinarianId': 'v1', 'date': '2026-11-12', 'timeZoneId': 'America/Lima', 'durationMinutes': 30, 'slots': []}), 200);
      });
      final repo = _repo(api);
      expect((await repo.getMyPets()).single.name, 'Luna');
      expect((await repo.getAvailability(clinicId: 'c1', veterinarianId: 'v1', date: '2026-11-12')).slots, isEmpty);
    });
  });
}
