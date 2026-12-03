import '../../domain/entities/appointment.dart';
import '../../domain/repositories/appointments_repository.dart';
import '../datasources/appointments_remote_data_source.dart';

class AppointmentsRepositoryImpl implements AppointmentsRepository {
  final AppointmentsRemoteDataSource remote;
  AppointmentsRepositoryImpl({required this.remote});

  @override
  Future<List<BookingPet>> getMyPets() => remote.fetchPets();

  @override
  Future<Availability> getAvailability({
    required String clinicId,
    required String veterinarianId,
    required String date,
    String? petId,
  }) =>
      remote.fetchAvailability(
        clinicId: clinicId,
        veterinarianId: veterinarianId,
        date: date,
        petId: petId,
      );

  @override
  Future<Appointment> book({
    required String petId,
    required String clinicId,
    required String veterinarianId,
    required String date,
    required String startTime,
    required String reason,
  }) async {
    await remote.linkPetToClinic(petId, clinicId);
    return remote.book(
      petId: petId,
      clinicId: clinicId,
      veterinarianId: veterinarianId,
      date: date,
      startTime: startTime,
      reason: reason,
    );
  }

  @override
  Future<List<Appointment>> getMyAppointments() => remote.fetchMyAppointments();

  @override
  Future<Appointment> getAppointment(String id) => remote.fetch(id);

  @override
  Future<Appointment> cancel(String id) =>
      remote.patch(id, {'operation': 'cancel'});

  @override
  Future<Appointment> reschedule(String id,
          {required String date, required String startTime}) =>
      remote.patch(id, {
        'operation': 'reschedule',
        'date': date,
        'startTime': startTime,
      });
}
