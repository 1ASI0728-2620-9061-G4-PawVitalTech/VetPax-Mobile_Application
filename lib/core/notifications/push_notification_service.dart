import 'dart:async';
import 'local_notification_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../api/api_client.dart';
import '../storage/token_storage.dart';

class PushNotificationService {
  final ApiClient api;
  final TokenStorage storage;

  PushNotificationService({required this.api, required this.storage});

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  late final LocalNotificationService _localNotifications =
      LocalNotificationService(onTap: _handleLocalTap);
  static const _deviceKey = 'vetpax_fcm_device_id';
  static const _ownerKey = 'vetpax_fcm_owner_id';

  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _messageSubscription;
  StreamSubscription<RemoteMessage>? _openSubscription;

  final _openedNotifications =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get openedNotifications =>
      _openedNotifications.stream;

  bool _initialOpenChecked = false;
  bool _active = false;
  Future<void> _pending = Future<void>.value();

  // Evita que un registro y un cierre de sesión se ejecuten a la vez.
  Future<void> _enqueue(Future<void> Function() operation) {
    _pending = _pending.then((_) async {
      try {
        await operation();
      } catch (error) {
        debugPrint('FCM: operación fallida (${error.runtimeType})');
      }
    });

    return _pending;
  }

  Future<void> start() {
    final firstStart = !_active;
    _active = true;

    _tokenSubscription ??= _messaging.onTokenRefresh.listen(
      (_) {
        if (_active) {
          unawaited(_enqueue(() => _register()));
        }
      },
      onError: (Object error) {
        debugPrint('FCM: error al renovar el token');
      },
    );

    _messageSubscription ??= FirebaseMessaging.onMessage.listen((message) {
      if (!_active) return;

      unawaited(
        _enqueue(() async {
          if (!_active) return;

          final ownerId = await storage.getUserId();
          final role = await storage.getRole();

          if (ownerId == null || role != 'owner') return;

          final prefs = await SharedPreferences.getInstance();

          if (prefs.getString(_ownerKey) != ownerId) return;
          if (!_active) return;

          debugPrint('FCM recibido: ${message.data['type'] ?? 'unknown'}');

          await _localNotifications.show(message);
        }),
      );
    });
    _openSubscription ??= FirebaseMessaging.onMessageOpenedApp.listen((
      message,
    ) {
      if (!_active) return;

      unawaited(_enqueue(() => _forwardOpen(message.data)));
    });

    return _enqueue(() async {
      try {
        await _initializeOpenHandlers();
      } catch (_) {
        debugPrint('FCM: no se pudo inicializar la navegación');
      }

      await _register(requestPermission: firstStart);
    });
  }

  Future<void> _register({bool requestPermission = false}) async {
    if (!_active) return;

    final ownerId = await storage.getUserId();
    final role = await storage.getRole();

    if (ownerId == null || role != 'owner') return;

    final settings = requestPermission
        ? await _messaging.requestPermission(
            alert: true,
            badge: true,
            sound: true,
          )
        : await _messaging.getNotificationSettings();

    final authorized =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;

    if (!authorized || !_active) {
      debugPrint('FCM: permisos no concedidos');
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    final previousOwner = prefs.getString(_ownerKey);
    final previousDevice = prefs.getString(_deviceKey);

    // Si quedó un registro de otra cuenta, rotar el token.
    if (previousOwner != null && previousOwner != ownerId) {
      await _messaging.setAutoInitEnabled(false);
      await _messaging.deleteToken();
      await prefs.remove(_deviceKey);
      await prefs.remove(_ownerKey);
    }

    await _messaging.setAutoInitEnabled(true);

    final token = await _messaging.getToken();

    if (token == null || token.isEmpty || !_active) {
      return;
    }

    if (await storage.getUserId() != ownerId) return;

    final response = await api.post(
      '/me/medication-devices',
      body: {'token': token, 'platform': 'android'},
    );

    if (response is! Map<String, dynamic> || response['deviceId'] is! String) {
      throw StateError('Respuesta de dispositivo inválida');
    }

    final deviceId = response['deviceId'] as String;

    await prefs.setString(_deviceKey, deviceId);
    await prefs.setString(_ownerKey, ownerId);

    // Eliminar el registro anterior si el token cambió.
    if (previousOwner == ownerId &&
        previousDevice != null &&
        previousDevice != deviceId) {
      await _unregister(previousDevice);
    }

    debugPrint('FCM: dispositivo registrado correctamente');
  }

  Future<bool> _unregister(String deviceId) async {
    try {
      await api.delete('/me/medication-devices/$deviceId');
      return true;
    } on VetPaxApiException catch (error) {
      if (error.statusCode == 404) return true;

      debugPrint('FCM: error al desregistrar (${error.statusCode})');

      return false;
    } catch (_) {
      debugPrint('FCM: no se pudo desregistrar el dispositivo');
      return false;
    }
  }

  Future<void> stop() async {
    _active = false;

    await _tokenSubscription?.cancel();
    await _messageSubscription?.cancel();
    await _openSubscription?.cancel();

    _openSubscription = null;
    _tokenSubscription = null;
    _messageSubscription = null;

    await _enqueue(() async {
      try {
        await _localNotifications.cancelAll();
      } catch (_) {
        debugPrint('FCM: no se pudieron limpiar las notificaciones');
      }

      final prefs = await SharedPreferences.getInstance();

      final deviceId = prefs.getString(_deviceKey);
      final registeredOwner = prefs.getString(_ownerKey);
      final currentOwner = await storage.getUserId();

      bool unregistered = false;
      bool tokenDeleted = false;

      if (deviceId != null &&
          currentOwner != null &&
          currentOwner == registeredOwner) {
        unregistered = await _unregister(deviceId);
      }

      try {
        await _messaging.setAutoInitEnabled(false);
        await _messaging.deleteToken();
        tokenDeleted = true;
      } catch (_) {
        debugPrint('FCM: no se pudo eliminar el token local');
      }

      if (unregistered || tokenDeleted) {
        await prefs.remove(_deviceKey);
        await prefs.remove(_ownerKey);
      }

      debugPrint('FCM: servicio detenido');
    });
  }

  void _handleLocalTap(String? payload) {
    if (!_active || payload == null) return;

    try {
      final decoded = jsonDecode(payload);

      if (decoded is Map<String, dynamic>) {
        unawaited(_enqueue(() => _forwardOpen(decoded)));
      }
    } catch (_) {
      debugPrint('FCM: payload local inválido');
    }
  }

  Future<void> _forwardOpen(Map<String, dynamic> data) async {
    if (!_active) return;

    final ownerId = await storage.getUserId();
    final role = await storage.getRole();

    if (ownerId == null || role != 'owner') return;

    final prefs = await SharedPreferences.getInstance();

    if (prefs.getString(_ownerKey) != ownerId) return;

    const supportedTypes = {
      'appointment_reminder',
      'medication_reminder',
      'feeding_reminder',
      'adherence_level_promotion',
    };

    if (!supportedTypes.contains(data['type'])) {
      return;
    }

    if (!_active) return;

    _openedNotifications.add(Map<String, dynamic>.unmodifiable(data));
  }

  Future<void> _initializeOpenHandlers() async {
    await _localNotifications.initialize();

    if (_initialOpenChecked) return;

    _initialOpenChecked = true;

    // Apertura desde una notificación FCM.
    final initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      await _forwardOpen(initialMessage.data);
      return;
    }

    // Apertura desde una notificación local.
    final payload = await _localNotifications.getInitialPayload();

    if (payload == null) return;

    try {
      final decoded = jsonDecode(payload);

      if (decoded is Map<String, dynamic>) {
        await _forwardOpen(decoded);
      }
    } catch (_) {
      debugPrint('FCM: payload inicial inválido');
    }
  }
}
