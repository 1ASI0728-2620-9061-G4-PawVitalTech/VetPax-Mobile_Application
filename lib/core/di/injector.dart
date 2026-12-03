import 'package:vetpax_frontend/core/api/api_client.dart';
import 'package:vetpax_frontend/core/constants.dart';
import 'package:vetpax_frontend/core/realtime/realtime_service.dart';
import 'package:vetpax_frontend/core/storage/token_storage.dart';
import 'package:vetpax_frontend/core/storage/token_storage_impl.dart';
import 'package:vetpax_frontend/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:vetpax_frontend/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:vetpax_frontend/features/auth/domain/repositories/auth_repository.dart';
import 'package:vetpax_frontend/features/auth/domain/usecases/login_user.dart';
import 'package:vetpax_frontend/features/auth/domain/usecases/register_user.dart';
import 'package:vetpax_frontend/features/appointments/data/datasources/appointments_remote_data_source.dart';
import 'package:vetpax_frontend/features/appointments/data/repositories/appointments_repository_impl.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/book_appointment.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/cancel_appointment.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/get_appointment.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/get_availability.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/get_booking_pets.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/get_my_appointments.dart';
import 'package:vetpax_frontend/features/appointments/domain/usecases/reschedule_appointment.dart';
import 'package:vetpax_frontend/features/clinics/data/datasources/clinics_remote_data_source.dart';
import 'package:vetpax_frontend/features/clinics/data/repositories/clinics_repository_impl.dart';
import 'package:vetpax_frontend/features/clinics/domain/usecases/get_clinic_veterinarians.dart';
import 'package:vetpax_frontend/features/clinics/domain/usecases/get_clinics.dart';
import 'package:vetpax_frontend/features/vetpax/data/vetpax_repository.dart';
import 'package:vetpax_frontend/core/notifications/push_notification_service.dart';

final TokenStorage tokenStorage = TokenStorageImpl();
final ApiClient apiClient = ApiClient(
  baseUrl: BASE_URL,
  tokenStorage: tokenStorage,
);
final PushNotificationService pushNotificationService = PushNotificationService(
  api: apiClient,
  storage: tokenStorage,
);
final AuthRemoteDataSource authRemoteDataSource = AuthRemoteDataSource(
  apiClient: apiClient,
);
final AuthRepository authRepository = AuthRepositoryImpl(
  remoteDataSource: authRemoteDataSource,
  tokenStorage: tokenStorage,
  beforeLogout: pushNotificationService.stop,
);
final LoginUser loginUserUseCase = LoginUser(authRepository);
final RegisterUser registerUserUseCase = RegisterUser(authRepository);
final VetPaxRepository vetPaxRepository = VetPaxRepository(apiClient);
final appointmentsRepository = AppointmentsRepositoryImpl(
  remote: AppointmentsRemoteDataSource(apiClient),
);
final clinicsRepository = ClinicsRepositoryImpl(
  ClinicsRemoteDataSource(apiClient),
);
final RealtimeService realtimeService = RealtimeService(
  storage: tokenStorage,
  auth: authRepository,
  uri: realtimeUri(),
);

void configureInjector() {
  apiClient.refreshAccessToken = authRepository.refreshAccessToken;
}

T injector<T>() {
  if (T == PushNotificationService) {
    return pushNotificationService as T;
  }
  if (T == TokenStorage) return tokenStorage as T;
  if (T == ApiClient) return apiClient as T;
  if (T == AuthRepository) return authRepository as T;
  if (T == LoginUser) return loginUserUseCase as T;
  if (T == RegisterUser) return registerUserUseCase as T;
  if (T == VetPaxRepository) return vetPaxRepository as T;
  if (T == RealtimeService) return realtimeService as T;
  if (T == GetMyAppointments)
    return GetMyAppointments(appointmentsRepository) as T;
  if (T == GetBookingPets) return GetBookingPets(appointmentsRepository) as T;
  if (T == GetAvailability) return GetAvailability(appointmentsRepository) as T;
  if (T == BookAppointment) return BookAppointment(appointmentsRepository) as T;
  if (T == GetAppointment) return GetAppointment(appointmentsRepository) as T;
  if (T == CancelAppointment)
    return CancelAppointment(appointmentsRepository) as T;
  if (T == RescheduleAppointment)
    return RescheduleAppointment(appointmentsRepository) as T;
  if (T == GetClinics) return GetClinics(clinicsRepository) as T;
  if (T == GetClinicVeterinarians)
    return GetClinicVeterinarians(clinicsRepository) as T;
  throw StateError('Dependencia no registrada: $T');
}
