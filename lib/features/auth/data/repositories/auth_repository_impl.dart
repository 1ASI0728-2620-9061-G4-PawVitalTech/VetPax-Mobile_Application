import 'package:flutter/foundation.dart';
import 'package:vetpax_frontend/core/storage/token_storage.dart';
import 'package:vetpax_frontend/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:vetpax_frontend/features/auth/domain/entities/session.dart';
import 'package:vetpax_frontend/features/auth/domain/entities/user.dart';
import 'package:vetpax_frontend/features/auth/domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;
  final TokenStorage tokenStorage;
  final Future<void> Function()? beforeLogout;

  Future<String?>? _refreshing;
  Future<bool>? _logoutInFlight;
  bool _closingSession = false;

  AuthRepositoryImpl({
    required this.remoteDataSource,
    required this.tokenStorage,
    this.beforeLogout,
  });

  @override
  bool get isLoggingOut => _logoutInFlight != null;

  Future<void> _saveTokens(KeycloakTokens tokens) async {
    await tokenStorage.saveToken(tokens.accessToken);

    if (tokens.refreshToken != null) {
      await tokenStorage.saveRefreshToken(tokens.refreshToken!);
    }

    if (tokens.idToken != null) {
      await tokenStorage.saveIdToken(tokens.idToken!);
    }

    if (tokens.expiry != null) {
      await tokenStorage.saveTokenExpiry(tokens.expiry!);
    }
  }

  @override
  Future<Session> login(String email, String password) async {
    if (isLoggingOut) {
      throw StateError('El cierre de sesión todavía está en curso.');
    }

    final tokens = await remoteDataSource.login(loginHint: email);

    // Evitar conservar credenciales de otra cuenta.
    await tokenStorage.clearAll();
    await _saveTokens(tokens);

    try {
      final user = await remoteDataSource.me();

      if (user.role != Role.owner) {
        await logout();

        throw StateError(
          'Esta aplicación es solo para '
          'propietarios de mascotas.',
        );
      }

      await tokenStorage.saveUserId(user.id);
      await tokenStorage.saveRole('owner');

      return Session(token: tokens.accessToken, user: user);
    } catch (_) {
      await tokenStorage.clearAll();
      rethrow;
    }
  }

  @override
  Future<Session?> restoreSession() async {
    if (isLoggingOut) return null;

    if (await tokenStorage.getRefreshToken() == null) {
      return null;
    }

    final token = await refreshAccessToken();

    if (token == null) return null;

    try {
      final user = await remoteDataSource.me();

      if (user.role != Role.owner) {
        await logout();
        return null;
      }

      await tokenStorage.saveUserId(user.id);
      await tokenStorage.saveRole('owner');

      return Session(token: token, user: user);
    } catch (_) {
      await logout();
      return null;
    }
  }

  @override
  Future<String?> refreshAccessToken() async {
    if (_closingSession) return null;

    final previous = _refreshing;

    if (previous != null) return previous;

    final future = _performRefresh();
    _refreshing = future;

    try {
      return await future;
    } finally {
      _refreshing = null;
    }
  }

  Future<String?> _performRefresh() async {
    final refreshToken = await tokenStorage.getRefreshToken();

    if (refreshToken == null) return null;

    try {
      final result = await remoteDataSource.refresh(refreshToken);

      if (result == null) {
        await tokenStorage.clearAll();
        return null;
      }

      await _saveTokens(result);

      return result.accessToken;
    } catch (_) {
      await tokenStorage.clearAll();
      return null;
    }
  }

  @override
  Future<bool> logout({bool endSso = false}) async {
    final previous = _logoutInFlight;

    if (previous != null) {
      return previous;
    }

    final future = _performLogout(endSso: endSso);

    _logoutInFlight = future;

    try {
      return await future;
    } finally {
      _logoutInFlight = null;
      _closingSession = false;
    }
  }

  Future<bool> _performLogout({required bool endSso}) async {
    // 1. Desregistrar Firebase mientras existe
    // una sesión autenticada.
    try {
      await beforeLogout?.call();
    } catch (_) {
      debugPrint('No se pudo completar la limpieza de FCM.');
    }

    // 2. Evitar nuevas renovaciones del token.
    _closingSession = true;

    final refreshing = _refreshing;

    if (refreshing != null) {
      await refreshing;
    }

    // 3. Conservar el ID Token en memoria para
    // utilizarlo durante el logout de Keycloak.
    String? idToken;

    try {
      idToken = await tokenStorage.getIdToken();
    } finally {
      // 4. Eliminar las credenciales locales.
      await tokenStorage.clearAll();
    }

    if (!endSso) return true;

    if (idToken == null || idToken.isEmpty) {
      debugPrint('Logout SSO: no existe ID Token almacenado.');

      return false;
    }

    // 5. Finalizar la sesión SSO de Keycloak.
    try {
      await remoteDataSource.endSession(idToken);

      debugPrint('Keycloak: sesión SSO finalizada.');

      return true;
    } catch (_) {
      debugPrint('Keycloak: no se pudo confirmar el logout SSO.');

      // La sesión local ya fue eliminada.
      return false;
    }
  }

  @override
  Future<User> register({
    required String email,
    required String password,
    required String firstName,
    required String lastName,
  }) => remoteDataSource.register(
    email: email,
    password: password,
    firstName: firstName,
    lastName: lastName,
  );
}
