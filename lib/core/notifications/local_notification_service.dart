import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class LocalNotificationService {
  final void Function(String? payload) onTap;

  LocalNotificationService({required this.onTap});
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'vetpax_reminders',
    'Recordatorios de VetPax',
    description: 'Citas, medicamentos, alimentación y reconocimientos.',
    importance: Importance.high,
  );

  Future<void> initialize() async {
    if (_initialized) return;

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    );

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        onTap(response.payload);
      },
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await android?.createNotificationChannel(_channel);

    _initialized = true;
  }

  Future<void> show(RemoteMessage message) async {
    final notification = message.notification;

    if (notification == null) return;

    await initialize();

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'vetpax_reminders',
        'Recordatorios de VetPax',
        channelDescription:
            'Citas, medicamentos, alimentación y reconocimientos.',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_notification',
        playSound: true,
        enableVibration: true,
        visibility: NotificationVisibility.private,
      ),
    );

    final id =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
        0x7fffffff;

    await _plugin.show(
      id: id,
      title: notification.title ?? 'VetPax',
      body: notification.body ?? '',
      notificationDetails: details,
      payload: jsonEncode(message.data),
    );
  }

  Future<String?> getInitialPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();

    if (details?.didNotificationLaunchApp != true) {
      return null;
    }

    return details?.notificationResponse?.payload;
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
