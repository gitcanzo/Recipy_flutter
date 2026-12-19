import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// shared_preferences key for the dark-theme switch. Never rename it: the
/// user's choice would be forgotten on update (see CLAUDE.md, data rule).
const _prefsKey = 'dark_theme';

/// Persists and exposes the light / dark theme choice.
///
/// It is an on/off switch rather than "follow the system": the app was
/// light-only until v0.7.0, so it starts light and only turns dark when the
/// user asks for it, instead of changing look on its own after an update.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  /// Starts light, then loads the saved choice.
  ThemeModeNotifier() : super(ThemeMode.light) {
    _load();
  }

  /// Reads the saved choice; nothing saved means light.
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefsKey) ?? false) state = ThemeMode.dark;
  }

  /// Switches between light and dark, then saves the new choice.
  Future<void> toggle() async {
    final dark = state != ThemeMode.dark;
    state = dark ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, dark);
  }
}

/// The app's current [ThemeMode], watched by `MaterialApp.router`.
final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (_) => ThemeModeNotifier(),
);
