import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../features/auth/domain/repositories/auth_repository.dart';
import '../storage/token_storage.dart';

class RealtimeEvent {
  final String eventId;
  final String eventType;
  final DateTime occurredAtUtc;

  const RealtimeEvent(this.eventId, this.eventType, this.occurredAtUtc);

  static RealtimeEvent? parse(dynamic raw) {
    if (raw is! String) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map ||
          value['eventId'] is! String ||
          value['eventType'] is! String ||
          value['occurredAtUtc'] is! String) {
        return null;
      }
      final occurredAt = DateTime.tryParse(value['occurredAtUtc'] as String);
      if (occurredAt == null) return null;
      return RealtimeEvent(
        value['eventId'] as String,
        value['eventType'] as String,
        occurredAt.toUtc(),
      );
    } catch (_) {
      return null;
    }
  }
}

class RealtimeService {
  final TokenStorage storage;
  final AuthRepository auth;
  final Uri uri;

  RealtimeService({
    required this.storage,
    required this.auth,
    required this.uri,
  });

  final _events = StreamController<RealtimeEvent>.broadcast();
  final _connected = StreamController<void>.broadcast();
  final _sessionEnded = StreamController<void>.broadcast();

  Stream<RealtimeEvent> get events => _events.stream;
  Stream<void> get connected => _connected.stream;
  Stream<void> get sessionEnded => _sessionEnded.stream;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  bool _active = false;
  bool _connecting = false;
  int _generation = 0;
  int _attempt = 0;

  bool _isCurrent(int generation) => _active && generation == _generation;

  void start() {
    if (_active) return;
    _active = true;
    unawaited(_open(_generation));
  }

  Future<void> _open(int generation) async {
    if (!_isCurrent(generation) || _connecting || _socket != null) return;
    _connecting = true;
    try {
      var token = await storage.getToken();
      final expiry = await storage.getTokenExpiry();
      if (!_isCurrent(generation)) return;
      if (token == null ||
          expiry == null ||
          !expiry.isAfter(
            DateTime.now().toUtc().add(const Duration(seconds: 25)),
          )) {
        token = await auth.refreshAccessToken();
      }
      if (!_isCurrent(generation)) return;
      if (token == null) {
        stop();
        _sessionEnded.add(null);
        return;
      }

      final socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (!_isCurrent(generation)) {
        await socket.close();
        return;
      }

      _socket = socket;
      _subscription = socket.listen(
        (raw) {
          if (!_isCurrent(generation) || !identical(_socket, socket)) return;
          final event = RealtimeEvent.parse(raw);
          if (event != null) _events.add(event);
        },
        onError: (_, _) => _lost(generation, socket),
        onDone: () => _lost(generation, socket),
        cancelOnError: true,
      );
      _attempt = 0;
      _connected.add(null);
    } catch (_) {
      if (_isCurrent(generation)) _schedule(generation);
    } finally {
      if (generation == _generation) _connecting = false;
    }
  }

  void _lost(int generation, WebSocket socket) {
    if (!_isCurrent(generation) || !identical(_socket, socket)) return;
    _socket = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    unawaited(socket.close());
    _schedule(generation);
  }

  void _schedule(int generation) {
    if (!_isCurrent(generation) || _retry != null) return;
    const delays = [1, 2, 5, 10, 30];
    final seconds = delays[min(_attempt++, delays.length - 1)];
    _retry = Timer(
      Duration(milliseconds: seconds * 1000 + Random().nextInt(300)),
      () {
        _retry = null;
        unawaited(_open(generation));
      },
    );
  }

  void stop() {
    _active = false;
    _generation++;
    _connecting = false;
    _attempt = 0;
    _retry?.cancel();
    _retry = null;
    final subscription = _subscription;
    _subscription = null;
    final socket = _socket;
    _socket = null;
    if (subscription != null) unawaited(subscription.cancel());
    if (socket != null) unawaited(socket.close(1000, 'Session ended'));
  }
}
