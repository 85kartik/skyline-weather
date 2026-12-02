import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:skyline_weather/weather.dart';

void main() {
  final condition = {'icon': '01d', 'description': 'clear sky'};

  http.Response result(Object data) => http.Response(
        jsonEncode(data),
        200,
        headers: {'content-type': 'application/json'},
      );

  test(
    'uses coordinates for both endpoints and groups forecasts by city time',
    () async {
      final visited = <String>[];
      final api = WeatherApi(
        MockClient((request) async {
          final path = request.url.path;
          final parameters = request.url.queryParameters;
          visited.add(path);
          expect(parameters['appid'], 'test-key');
          if (path == '/geo/1.0/direct') {
            expect(parameters['q'], 'Mumbai, IN');
            return result([
              {'lat': 19, 'lon': 72, 'name': 'Mumbai', 'country': 'IN'},
            ]);
          }
          expect(parameters['lat'], '19');
          expect(parameters['lon'], '72');
          expect(parameters['units'], 'metric');
          if (path == '/data/2.5/weather') {
            return result({
              'main': {'temp': 30, 'feels_like': 33, 'humidity': 60},
              'wind': {'speed': 3},
              'weather': [condition],
            });
          }
          return result({
            'city': {'timezone': 19800},
            'list': [
              for (final (hour, temp) in [(18, 18), (21, 20), (0, 25), (6, 29)])
                {
                  'dt': DateTime.utc(
                        2025,
                        3,
                        hour < 12 ? 2 : 1,
                        hour,
                      ).millisecondsSinceEpoch ~/
                      1000,
                  'main': {'temp': temp},
                  'weather': [condition],
                },
            ],
          });
        }),
        'test-key',
      );

      final report = (await api.fetch('Mumbai, IN'))!;
      expect(
        visited,
        unorderedEquals([
          '/geo/1.0/direct',
          '/data/2.5/weather',
          '/data/2.5/forecast',
        ]),
      );
      expect(report.location, 'Mumbai, IN');
      expect(report.days.map((day) => day.date.day), [1, 2]);
      expect(report.days.last.low, 20);
      expect(report.days.last.high, 29);
      expect(report.days.last.midday.temperature, 29);
      expect(
        TemperatureUnit.fahrenheit.temperature(report.current.temperature),
        '86°F',
      );
    },
  );

  test('returns an empty result when geocoding finds no city', () async {
    final api = WeatherApi(
      MockClient((request) async {
        expect(request.url.path, '/geo/1.0/direct');
        return result([]);
      }),
      'test-key',
    );
    expect(await api.fetch('Unknown place'), isNull);
  });

  test(
    'reports authentication failure with a credential-specific message',
    () async {
      final api = WeatherApi(
        MockClient((_) async => http.Response('', 401)),
        'bad-key',
      );
      await expectLater(
        api.fetch('London'),
        throwsA(
          isA<WeatherFailure>().having(
            (failure) => failure.retryable,
            'retryable',
            false,
          ),
        ),
      );
    },
  );

  test('keeps current conditions when the forecast request fails', () async {
    final api = WeatherApi(
      MockClient((request) async {
        if (request.url.path == '/geo/1.0/direct') {
          return result([
            {'lat': 51, 'lon': 0, 'name': 'London', 'country': 'GB'},
          ]);
        }
        if (request.url.path == '/data/2.5/weather') {
          return result({
            'main': {'temp': 15, 'feels_like': 12, 'humidity': 70},
            'wind': {'speed': 8},
            'weather': [condition],
          });
        }
        return http.Response('', 503);
      }),
      'test-key',
    );

    final report = (await api.fetch('London'))!;
    expect(report.current.temperature, 15);
    expect(report.days, isEmpty);
    expect(report.forecastIssue, isNotNull);
  });
}
