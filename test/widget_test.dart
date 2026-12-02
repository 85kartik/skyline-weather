import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skyline_weather/main.dart';
import 'package:skyline_weather/providers.dart';
import 'package:skyline_weather/weather.dart';

void main() {
  testWidgets(
    'shows sample forecasts, switches units and persists recent search',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWithValue(preferences),
            weatherApiProvider.overrideWithValue(WeatherApi(
              MockClient(
                  (_) async => throw StateError('Demo mode sent a request.')),
              '',
            )),
          ],
          child: const SkylineApp(),
        ),
      );
      expect(find.text('Find your forecast'), findsOneWidget);
      await tester.tap(find.widgetWithText(ActionChip, 'London'));
      await tester.pumpAndSettle();
      expect(find.text('London, GB'), findsOneWidget);
      expect(find.text('16°C'), findsOneWidget);
      expect(preferences.getStringList('recentCities'), ['london']);

      await tester.tap(find.text('°F'));
      await tester.pumpAndSettle();
      expect(find.text('61°F'), findsOneWidget);
      expect(preferences.getString('unit'), 'fahrenheit');

      await tester.enterText(find.byType(TextFormField), 'Atlantis');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(find.text('No matching city'), findsOneWidget);
      expect(preferences.getStringList('recentCities'), ['london']);
    },
  );
}
