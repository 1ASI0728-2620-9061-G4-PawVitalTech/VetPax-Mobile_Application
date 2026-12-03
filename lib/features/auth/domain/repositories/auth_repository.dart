import '../entities/session.dart';
import '../entities/user.dart';

abstract class AuthRepository {
  Future<Session> login(String email, String password);

  Future<Session?> restoreSession();

  Future<bool> logout({bool endSso = false});

  bool get isLoggingOut;

  Future<String?> refreshAccessToken();

  Future<User> register({
    required String email,
    required String password,
    required String firstName,
    required String lastName,
  });
}
