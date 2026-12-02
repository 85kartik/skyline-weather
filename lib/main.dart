import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard.dart';
import 'providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (_) {
    // Searches and unit changes still work for this session.
  }
  runApp(
    ProviderScope(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
      child: const SkylineApp(),
    ),
  );
}

class SkylineApp extends StatelessWidget {
  const SkylineApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xff8bbcff),
      brightness: Brightness.dark,
    ).copyWith(
      primary: const Color(0xffa9ccff),
      surface: const Color(0xff141e31),
      outlineVariant: const Color(0xff30415d),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Skyline Weather',
      theme: ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: const Color(0xff0d1525),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: colors.surface,
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: const Dashboard(),
    );
  }
}
