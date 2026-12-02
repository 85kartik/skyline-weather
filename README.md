# Skyline Weather

A Flutter dashboard for current conditions and a five-day forecast. It saves recent city searches and Celsius or Fahrenheit preferences on the device.

## Screenshots

![Dashboard with current weather and a five-day temperature chart](docs/dashboard.jpg)

![Five-day forecast with daily low and high temperatures](docs/forecast.jpg)

## Clone and run on another laptop

1. Install [Git](https://git-scm.com/downloads), [Flutter](https://docs.flutter.dev/install) 3.29.3 or newer, and Chrome or Microsoft Edge. Add Flutter to your PATH and check your setup with `flutter doctor`.
2. Sign in to GitHub as an account with access to this repository. Clone it and install the project dependencies:

   ```sh
   git clone https://github.com/85kartik/skyline-weather.git
   cd skyline-weather
   flutter pub get
   ```

3. Run the dashboard in Chrome:

   ```sh
   flutter run -d chrome
   ```

   On Windows, use `flutter run -d edge` for Microsoft Edge. On Android, start an emulator or connect a device, run `flutter devices`, and replace `chrome` with the device ID.

### Demo and live weather

With no key, the interface shows **Demo mode** with sample forecasts for London, Mumbai, and Tokyo. For live weather, obtain an active [OpenWeather API key](https://home.openweathermap.org/api_keys) and pass it when launching the app:

```sh
flutter run -d chrome --dart-define=OPENWEATHER_API_KEY=YOUR_KEY
```

Keep your key out of source control. Client builds contain compiled configuration values, so use your own key locally and keep it out of shared builds.

## How it works

- OpenWeather geocoding resolves a city name before the current and five-day forecast requests run in parallel. Add a country code, such as `London, GB`, to narrow the search.
- Riverpod caches complete reports per normalized query for ten minutes after fetching. The refresh button requests fresh data. Current conditions remain visible if only the forecast fails.
- The chart plots the prediction nearest local noon. Daily lows and highs use the available three-hour forecast periods, including partial days.
- The six most recent successful searches and the temperature unit are stored with `shared_preferences`. Changing units converts the values locally.

## Checks

```sh
flutter analyze
flutter test
flutter build web
```

OpenWeather references: [Current weather](https://openweathermap.org/api/current) · [Five-day forecast](https://openweathermap.org/api/forecast5).


