import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vetpax_frontend/core/api/api_client.dart';

import '../../support/test_support.dart';

void main() {
  group('ApiClient', () {
    test('envia el token y combina los parametros de consulta', () async {
      final client = ApiClient(
        baseUrl: 'https://api.vetpax.test/api/v1/',
        tokenStorage: MemoryTokenStorage(),
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/pets');
          expect(request.url.queryParameters, {'page': '2'});
          expect(request.headers['Authorization'], 'Bearer test-token');
          expect(request.headers['Accept'], 'application/json');
          return http.Response(jsonEncode({'items': <Object>[]}), 200);
        }),
      );

      final response = await client.get('/pets', query: {'page': '2'});

      expect(response, {'items': <Object>[]});
    });

    test('no envia credenciales en una solicitud publica', () async {
      final client = ApiClient(
        baseUrl: 'https://api.vetpax.test/api/v1',
        tokenStorage: MemoryTokenStorage(),
        client: MockClient((request) async {
          expect(request.headers.containsKey('Authorization'), isFalse);
          return http.Response('{}', 200);
        }),
      );

      await client.post(
        '/auth/register',
        body: {'email': 'owner@vetpax.test'},
        requiresAuth: false,
      );
    });

    test('renueva el token una sola vez despues de recibir 401', () async {
      var requests = 0;
      var refreshes = 0;
      final client = ApiClient(
        baseUrl: 'https://api.vetpax.test/api/v1',
        tokenStorage: MemoryTokenStorage(),
        client: MockClient((request) async {
          requests++;
          if (requests == 1) {
            expect(request.headers['Authorization'], 'Bearer test-token');
            return http.Response('{"message":"Expired"}', 401);
          }
          expect(request.headers['Authorization'], 'Bearer renewed-token');
          return http.Response('{"userId":"owner-1"}', 200);
        }),
      );
      client.refreshAccessToken = () async {
        refreshes++;
        return 'renewed-token';
      };

      final response = await client.get('/auth/me');

      expect(response, {'userId': 'owner-1'});
      expect(requests, 2);
      expect(refreshes, 1);
    });

    test(
      'devuelve null cuando la respuesta exitosa no tiene contenido',
      () async {
        final client = ApiClient(
          baseUrl: 'https://api.vetpax.test/api/v1',
          tokenStorage: MemoryTokenStorage(),
          client: MockClient((request) async => http.Response('', 204)),
        );

        expect(await client.delete('/devices/device-1'), isNull);
      },
    );

    test('convierte el detalle del backend en VetPaxApiException', () async {
      final client = ApiClient(
        baseUrl: 'https://api.vetpax.test/api/v1',
        tokenStorage: MemoryTokenStorage(),
        client: MockClient(
          (request) async => http.Response(
            jsonEncode({'detail': 'La mascota no pertenece al propietario.'}),
            403,
          ),
        ),
      );

      await expectLater(
        client.get('/pets/pet-1'),
        throwsA(
          isA<VetPaxApiException>()
              .having((error) => error.statusCode, 'statusCode', 403)
              .having(
                (error) => error.message,
                'message',
                'La mascota no pertenece al propietario.',
              ),
        ),
      );
    });
  });
}
