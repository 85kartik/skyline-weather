import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'weather.dart';

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key});

  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  final _search = TextEditingController();
  final _form = GlobalKey<FormState>();
  int _searchVersion = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submit(String city) {
    if (_search.text != city) _search.text = city;
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final query = city.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final sameCity = ref.read(selectedCityProvider) == query;
    final result = sameCity ? ref.read(weatherProvider(query)) : null;
    ref.read(selectedCityProvider.notifier).state = query;
    _load(query,
        refresh: result != null &&
            !result.isLoading &&
            result.asData?.value == null);
  }

  Future<void> _load(String query, {bool refresh = false}) async {
    final version = ++_searchVersion;
    final provider = weatherProvider(query).future;
    final WeatherReport? report;
    try {
      report = await (refresh ? ref.refresh(provider) : ref.read(provider));
    } catch (_) {
      // The weather provider exposes the error to the dashboard.
      return;
    }
    if (mounted && version == _searchVersion && report != null) {
      await _remember(query);
    }
  }

  Future<void> _remember(String query) async {
    final saved =
        await ref.read(dashboardPreferencesProvider.notifier).remember(query);
    if (!saved && mounted) _showStorageError();
  }

  void _showStorageError() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not save your preferences on this device.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedCityProvider);
    final preferences = ref.watch(dashboardPreferencesProvider);
    final unit = preferences.unit;
    final theme = Theme.of(context);
    final demo = apiKey.trim().isEmpty;
    final weather =
        selected == null ? null : ref.watch(weatherProvider(selected));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1024),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 32),
              children: [
                Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Skyline Weather',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SegmentedButton<TemperatureUnit>(
                      showSelectedIcon: false,
                      segments: [
                        for (final option in TemperatureUnit.values)
                          ButtonSegment(
                            value: option,
                            label: Text(option.label),
                          ),
                      ],
                      selected: {unit},
                      onSelectionChanged: (selection) async {
                        final saved = await ref
                            .read(dashboardPreferencesProvider.notifier)
                            .selectUnit(selection.single);
                        if (!saved && mounted) _showStorageError();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Form(
                  key: _form,
                  child: TextFormField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onFieldSubmitted: _submit,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a city name.'
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Search by city',
                      hintText: 'e.g. London, GB',
                      prefixIcon: const Icon(Icons.location_on_outlined),
                      suffixIcon: IconButton(
                        tooltip: 'Search',
                        icon: const Icon(Icons.search),
                        onPressed: () => _submit(_search.text),
                      ),
                    ),
                  ),
                ),
                if (demo) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Demo mode · Sample weather for London, Mumbai and Tokyo',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (preferences.recent.isNotEmpty || demo) ...[
                  const SizedBox(height: 16),
                  Text(
                    preferences.recent.isEmpty
                        ? 'Try a city'
                        : 'Recent searches',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final city in preferences.recent.isNotEmpty
                          ? preferences.recent
                          : ['London', 'Mumbai', 'Tokyo'])
                        ActionChip(
                          avatar: Icon(
                            preferences.recent.isEmpty
                                ? Icons.location_city
                                : Icons.history,
                            size: 16,
                          ),
                          label: Text(city),
                          onPressed: () => _submit(city),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                if (selected == null)
                  const _Message(
                    Icons.travel_explore,
                    'Find your forecast',
                    'Search for a city to see current conditions and the days ahead.',
                  )
                else if (weather!.isLoading)
                  _Message(
                    Icons.cloud_outlined,
                    'Loading weather',
                    'Fetching conditions for $selected.',
                    action: const CircularProgressIndicator(),
                  )
                else
                  weather.when(
                    data: (report) => report == null
                        ? _Message(
                            Icons.search_off,
                            'No matching city',
                            demo
                                ? 'Try London, Mumbai or Tokyo.'
                                : 'Check the spelling or add a country code, such as GB.',
                          )
                        : _WeatherContent(
                            report: report,
                            unit: unit,
                            refresh: () => _load(selected, refresh: true),
                          ),
                    loading: () => const SizedBox.shrink(),
                    error: (error, _) => _Message(
                      Icons.cloud_off,
                      'Weather unavailable',
                      error is WeatherFailure
                          ? error.message
                          : 'The weather response could not be read.',
                      action: error is WeatherFailure && !error.retryable
                          ? null
                          : OutlinedButton(
                              onPressed: () => _load(selected, refresh: true),
                              child: const Text('Try again'),
                            ),
                    ),
                  ),
                const SizedBox(height: 24),
                if (!demo)
                  Text(
                    'Weather data by OpenWeather',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.icon, this.title, this.description, {this.action});

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            children: [
              Icon(icon, size: 42, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text(
                title,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(description, textAlign: TextAlign.center),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

class _WeatherContent extends StatelessWidget {
  const _WeatherContent({
    required this.report,
    required this.unit,
    required this.refresh,
  });
  final WeatherReport report;
  final TemperatureUnit unit;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = report.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff243e72), Color(0xff182641)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      report.location,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh weather',
                    icon: const Icon(Icons.refresh),
                    onPressed: refresh,
                  ),
                ],
              ),
              Text(report.isDemo ? 'Sample conditions' : 'Current conditions'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    unit.temperature(current.temperature),
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(
                    weatherIcon(current.icon),
                    color: const Color(0xffffd58a),
                    size: 54,
                  ),
                ],
              ),
              Text(
                current.description.isEmpty
                    ? 'Conditions unavailable'
                    : '${current.description[0].toUpperCase()}${current.description.substring(1)}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 22,
                runSpacing: 8,
                children: [
                  Text('Feels like ${unit.temperature(current.feelsLike)}'),
                  Text('Humidity ${current.humidity}%'),
                  Text('Wind ${unit.wind(current.wind)}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (report.forecastIssue != null || report.days.isEmpty)
          _Message(
            Icons.event_busy_outlined,
            'Forecast unavailable',
            report.forecastIssue ?? 'OpenWeather returned no forecast periods.',
            action: OutlinedButton(
              onPressed: refresh,
              child: const Text('Retry forecast'),
            ),
          )
        else ...[
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Temperature trend', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('Forecast near local noon · ${unit.label}'),
                const SizedBox(height: 18),
                TemperatureChart(days: report.days, unit: unit),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('5-day forecast', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                const Text('Low and high from available 3-hour predictions'),
                const SizedBox(height: 10),
                for (final day in report.days)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(day.date),
                    ),
                    leading: Icon(
                      weatherIcon(day.midday.icon),
                      color: theme.colorScheme.primary,
                    ),
                    trailing: Text(
                      '${unit.temperature(day.low)} / ${unit.temperature(day.high)}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class TemperatureChart extends StatelessWidget {
  const TemperatureChart({super.key, required this.days, required this.unit});
  final List<ForecastDay> days;
  final TemperatureUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (days.isEmpty) return const SizedBox.shrink();
    final dates = MaterialLocalizations.of(context);
    final accent = theme.colorScheme.primary;
    final spots = [
      for (var index = 0; index < days.length; index++)
        FlSpot(index.toDouble(), unit.convert(days[index].midday.temperature)),
    ];
    final lowest = spots.map((spot) => spot.y).reduce(math.min);
    final highest = spots.map((spot) => spot.y).reduce(math.max);
    final step = math.max(2, ((highest - lowest + 2) / 4).ceil()).toDouble();
    final minY = ((lowest - 1) / step).floor() * step;
    final maxY = ((highest + 1) / step).ceil() * step;
    return Semantics(
      label:
          'Temperature trend. ${days.map((day) => '${dates.formatMediumDate(day.date)} ${unit.temperature(day.midday.temperature)}').join(', ')}',
      child: SizedBox(
        height: 198,
        child: LineChart(
          LineChartData(
            minX: days.length == 1 ? -1 : 0,
            maxX: days.length == 1 ? 1 : days.length - 1.0,
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: step,
              getDrawingHorizontalLine: (_) => FlLine(
                color: theme.colorScheme.outlineVariant,
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: step,
                  getTitlesWidget: (value, _) => Text(
                    '${value.round()}°',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  reservedSize: 26,
                  getTitlesWidget: (value, meta) {
                    final index = value.round();
                    if (index < 0 || index >= days.length) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        dates.narrowWeekdays[days[index].date.weekday % 7],
                        style: theme.textTheme.labelSmall,
                      ),
                    );
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItems: (points) => [
                  for (final point in points)
                    LineTooltipItem(
                      '${point.y.round()}${unit.label}',
                      const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                color: accent,
                barWidth: 3,
                belowBarData: BarAreaData(
                  show: spots.length > 1,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      accent.withValues(alpha: .24),
                      accent.withValues(alpha: .02),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData weatherIcon(String icon) => switch (icon) {
      '01d' => Icons.wb_sunny_outlined,
      '01n' => Icons.nightlight_round,
      '02d' => Icons.wb_cloudy_outlined,
      '02n' || '03d' || '03n' || '04d' || '04n' => Icons.cloud_outlined,
      '09d' || '09n' || '10d' || '10n' => Icons.water_drop_outlined,
      '11d' || '11n' => Icons.thunderstorm_outlined,
      '13d' || '13n' => Icons.ac_unit,
      '50d' || '50n' => Icons.foggy,
      _ => Icons.cloud_outlined,
    };
