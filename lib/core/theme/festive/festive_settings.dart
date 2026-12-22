import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Christmas theme switches. The theme is shown only to admins, and only
/// in season.
///
/// The snow effect can be turned off by the user (tap the snowflake on the
/// festive banner). The choice is remembered on the device.
class FestiveSettings {
  FestiveSettings._();

  static const String _snowKey = 'festive_snow_enabled';

  /// The festive decorations (lights, snow, banners, gift and star
  /// animations) show only from 1 December to 6 January, so they switch
  /// themselves off after the season without a new app.
  static bool inSeason([DateTime? now]) {
    final d = now ?? DateTime.now();
    return d.month == 12 || (d.month == 1 && d.day <= 6);
  }

  /// Whether falling snow is drawn over the app.
  static final ValueNotifier<bool> snowEnabled = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      snowEnabled.value = prefs.getBool(_snowKey) ?? true;
    } catch (_) {
      // Keep the default if storage is not available.
    }
  }

  static Future<void> toggleSnow() async {
    snowEnabled.value = !snowEnabled.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_snowKey, snowEnabled.value);
    } catch (_) {}
  }
}

/// Christmas colours used only by the festive decorations.
class FestiveColors {
  FestiveColors._();

  static const Color red = Color(0xFFC62828);
  static const Color green = Color(0xFF14532D);
  static const Color gold = Color(0xFFF5B800);
}
