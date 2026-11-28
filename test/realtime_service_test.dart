import 'package:flutter_test/flutter_test.dart';
import 'package:vetpax_frontend/core/constants.dart';
import 'package:vetpax_frontend/core/realtime/realtime_service.dart';

void main() {
  test('deriva el WebSocket desde el host REST de producción', () {
    expect(realtimeUri().scheme, 'wss');
    expect(realtimeUri().host, 'vetpax-api-production.up.railway.app');
    expect(realtimeUri().path, '/ws/updates');
  });

  test('parsea solamente eventos WebSocket válidos', () {
    final event = RealtimeEvent.parse(
      '{"eventId":"event-1","eventType":"appointment.updated",'
      '"occurredAtUtc":"2026-11-28T03:27:52.4508618Z"}',
    );
    expect(event, isNotNull);
    expect(event!.eventId, 'event-1');
    expect(event.eventType, 'appointment.updated');
    expect(event.occurredAtUtc.isUtc, isTrue);
    expect(RealtimeEvent.parse('{}'), isNull);
    expect(RealtimeEvent.parse('not-json'), isNull);
    expect(RealtimeEvent.parse(null), isNull);
  });
}
