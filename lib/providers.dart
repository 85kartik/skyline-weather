import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'weather.dart';

const apiKey = String.fromEnvironment('OPENWEATHER_API_KEY');
final preferencesProvider = Provider<SharedPreferences?>(
  (ref) => throw StateError('Preferences have not been initialized.'),
);

class DashboardPreferences
    extends Notifier<({TemperatureUnit unit, List<String> recent})> {
  Future<void> _writes = Future.value();

  @override
  ({TemperatureUnit unit, List<String> recent}) build() {
    final preferences = ref.watch(preferencesProvider);
    return (
      unit: preferences?.getString('unit') == TemperatureUnit.fahrenheit.name
          ? TemperatureUnit.fahrenheit
          : TemperatureUnit.celsius,
      recent: List.unmodifiable(
        preferences?.getStringList('recentCities') ?? [],
      ),
    );
  }

  Future<bool> selectUnit(TemperatureUnit unit) {
    state = (unit: unit, recent: state.recent);
    return _save((preferences) => preferences.setString('unit', unit.name));
  }

  Future<bool> remember(String city) {
    final recent = [
      city,
      ...state.recent.where(
        (previous) => previous.toLowerCase() != city.toLowerCase(),
      ),
    ].take(6).toList(growable: false);
    state = (unit: state.unit, recent: List.unmodifiable(recent));
    return _save(
      (preferences) => preferences.setStringList('recentCities', recent),
    );
  }

  Future<bool> _save(Future<bool> Function(SharedPreferences) write) {
    final preferences = ref.read(preferencesProvider);
    if (preferences == null) return Future.value(false);
    final result = _writes.then((_) async {
      try {
        return await write(preferences);
      } catch (_) {
        return false;
      }
    });
    _writes = result.then<void>((_) {});
    return result;
  }
}

final dashboardPreferencesProvider = NotifierProvider<DashboardPreferences,
    ({TemperatureUnit unit, List<String> recent})>(DashboardPreferences.new);

final weatherApiProvider = Provider<WeatherApi>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return WeatherApi(client, apiKey.trim());
});

final selectedCityProvider = StateProvider<String?>((ref) => null);

final weatherProvider = FutureProvider.autoDispose
    .family<WeatherReport?, String>((ref, query) async {
  final api = ref.watch(weatherApiProvider);
  final link = ref.keepAlive();
  Timer? expiry;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    expiry?.cancel();
  });

  try {
    final report = await api.fetch(query);
    if (disposed) return report;
    if (report != null &&
        report.forecastIssue == null &&
        report.days.isNotEmpty) {
      expiry = Timer(const Duration(minutes: 10), link.close);
    } else {
      link.close();
    }
    return report;
  } catch (_) {
    if (!disposed) link.close();
    rethrow;
  }
});
