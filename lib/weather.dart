import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

enum TemperatureUnit {
  celsius('°C', 'km/h'),
  fahrenheit('°F', 'mph');

  const TemperatureUnit(this.label, this.windLabel);
  final String label;
  final String windLabel;

  double convert(double celsius) =>
      this == fahrenheit ? celsius * 9 / 5 + 32 : celsius;
  String temperature(double celsius) => '${convert(celsius).round()}$label';
  String wind(double metersPerSecond) =>
      '${(metersPerSecond * (this == fahrenheit ? 2.23694 : 3.6)).round()} $windLabel';
}

class WeatherFailure implements Exception {
  const WeatherFailure(this.message, {this.retryable = true});
  final String message;
  final bool retryable;
}

class Conditions {
  const Conditions(
    this.temperature,
    this.feelsLike,
    this.humidity,
    this.wind,
    this.description,
    this.icon,
  );
  final double temperature;
  final double feelsLike;
  final int humidity;
  final double wind;
  final String description;
  final String icon;
}

class ForecastPoint {
  const ForecastPoint(this.localTime, this.temperature, this.icon);
  final DateTime localTime;
  final double temperature;
  final String icon;
}

class ForecastDay {
  ForecastDay(List<ForecastPoint> points)
      : date = points.first.localTime,
        low = points.map((point) => point.temperature).reduce(math.min),
        high = points.map((point) => point.temperature).reduce(math.max),
        midday = points.reduce(
          (first, second) =>
              _noonDistance(first) <= _noonDistance(second) ? first : second,
        );

  final DateTime date;
  final double low;
  final double high;
  final ForecastPoint midday;

  static int _noonDistance(ForecastPoint point) =>
      (point.localTime.hour * 60 + point.localTime.minute - 720).abs();
}

class WeatherReport {
  WeatherReport(
    this.location,
    this.current,
    List<ForecastPoint> forecast, {
    this.forecastIssue,
    this.isDemo = false,
  }) : days = _groupDays(forecast);

  final String location;
  final Conditions current;
  final List<ForecastDay> days;
  final String? forecastIssue;
  final bool isDemo;

  static List<ForecastDay> _groupDays(List<ForecastPoint> points) {
    final groups = <DateTime, List<ForecastPoint>>{};
    final sorted = [...points]
      ..sort((a, b) => a.localTime.compareTo(b.localTime));
    for (final point in sorted) {
      final time = point.localTime;
      final day = DateTime.utc(time.year, time.month, time.day);
      groups.putIfAbsent(day, () => []).add(point);
    }
    return List.unmodifiable(groups.values.take(5).map(ForecastDay.new));
  }
}

class WeatherApi {
  WeatherApi(this.client, this.apiKey);
  final http.Client client;
  final String apiKey;

  // A null report means geocoding returned zero matches.
  Future<WeatherReport?> fetch(String query) async {
    if (apiKey.isEmpty) return _demo(query);
    final matches = await _get('/geo/1.0/direct', {'q': query, 'limit': '1'})
        as List<dynamic>;
    if (matches.isEmpty) return null;
    final location = matches.first as Map<String, dynamic>;
    final coordinates = {
      'lat': (location['lat'] as num).toString(),
      'lon': (location['lon'] as num).toString(),
      'units': 'metric',
    };

    // Attach error handlers to both requests immediately through Future.wait.
    final results = await Future.wait([
      _current(coordinates),
      _forecast(coordinates),
    ]);
    final (points, issue) = results[1] as (List<ForecastPoint>, String?);
    final name = location['name'] as String;
    final country = location['country'] as String;
    return WeatherReport(
      '$name, $country',
      results[0] as Conditions,
      points,
      forecastIssue: issue,
    );
  }

  Future<Conditions> _current(Map<String, String> coordinates) async {
    final data =
        await _get('/data/2.5/weather', coordinates) as Map<String, dynamic>;
    final main = data['main'] as Map<String, dynamic>;
    final wind = data['wind'] as Map<String, dynamic>;
    final weather =
        (data['weather'] as List<dynamic>).first as Map<String, dynamic>;
    return Conditions(
      (main['temp'] as num).toDouble(),
      (main['feels_like'] as num).toDouble(),
      main['humidity'] as int,
      (wind['speed'] as num).toDouble(),
      weather['description'] as String,
      weather['icon'] as String,
    );
  }

  Future<(List<ForecastPoint>, String?)> _forecast(
    Map<String, String> coordinates,
  ) async {
    try {
      final data =
          await _get('/data/2.5/forecast', coordinates) as Map<String, dynamic>;
      final city = data['city'] as Map<String, dynamic>;
      final offset = Duration(seconds: city['timezone'] as int);
      final points = (data['list'] as List<dynamic>).map((entry) {
        final item = entry as Map<String, dynamic>;
        final main = item['main'] as Map<String, dynamic>;
        final weather =
            (item['weather'] as List<dynamic>).first as Map<String, dynamic>;
        final time = DateTime.fromMillisecondsSinceEpoch(
          (item['dt'] as int) * 1000,
          isUtc: true,
        ).add(offset);
        return ForecastPoint(
          time,
          (main['temp'] as num).toDouble(),
          weather['icon'] as String,
        );
      }).toList();
      return (points, null);
    } on WeatherFailure catch (error) {
      return (<ForecastPoint>[], error.message);
    } catch (_) {
      return (<ForecastPoint>[], 'The forecast response could not be read.');
    }
  }

  Future<dynamic> _get(String path, Map<String, String> parameters) async {
    final uri = Uri.https('api.openweathermap.org', path, {
      ...parameters,
      'appid': apiKey,
    });
    final http.Response response;
    try {
      response = await client.get(uri).timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const WeatherFailure('The request timed out.');
    } on http.ClientException {
      throw const WeatherFailure(
        'Could not connect. Check your internet connection.',
      );
    }
    switch (response.statusCode) {
      case 200:
        return jsonDecode(utf8.decode(response.bodyBytes));
      case 401:
      case 403:
        throw const WeatherFailure(
          'OpenWeather rejected the API key. Check that it is active.',
          retryable: false,
        );
      case 429:
        throw const WeatherFailure(
          'OpenWeather rate limit reached. Try again later.',
        );
      default:
        throw const WeatherFailure(
          'OpenWeather could not complete the request.',
        );
    }
  }

  WeatherReport? _demo(String query) {
    final sample = switch (query.toLowerCase().replaceAll(RegExp(r'\s+'), '')) {
      'london' || 'london,gb' => ('London, GB', 16.0, '02d', 'partly cloudy'),
      'mumbai' || 'mumbai,in' => ('Mumbai, IN', 29.0, '10d', 'light rain'),
      'tokyo' || 'tokyo,jp' => ('Tokyo, JP', 22.0, '01d', 'clear sky'),
      _ => null,
    };
    if (sample == null) return null;
    final (name, base, icon, description) = sample;
    final today = DateTime.now();
    final start = DateTime.utc(today.year, today.month, today.day);
    const changes = [0, 2, 1, -2, 1];
    final points = [
      for (var day = 0; day < changes.length; day++)
        for (final hour in [0, 3, 6, 9, 12, 15, 18, 21])
          ForecastPoint(
            start.add(Duration(days: day, hours: hour)),
            base + changes[day] + 3 * math.cos((hour - 15) * math.pi / 12),
            icon,
          ),
    ];
    return WeatherReport(
      name,
      Conditions(base, base - 1, 68, 4.2, description, icon),
      points,
      isDemo: true,
    );
  }
}
