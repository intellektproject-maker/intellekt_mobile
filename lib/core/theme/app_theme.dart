import 'package:flutter/material.dart';

import '../constants/colors.dart';
import '../constants/app_sizes.dart';
import 'text_theme.dart';
import '../ui/depth.dart';
import '../ui/motion.dart';

/// ===========================================================
/// INTELLEKT APPLICATION THEME
/// ===========================================================
///
/// Centralized Material 3 Theme.
///
/// All UI should inherit from this theme.
/// Never style widgets individually unless necessary.
///
/// ===========================================================

class AppTheme {
  AppTheme._();

  // ==========================================================
  // LIGHT THEME
  // ==========================================================

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,

      brightness: Brightness.light,

      primaryColor: AppColors.primary,

      scaffoldBackgroundColor: AppColors.background,

      fontFamily: 'Roboto',

      textTheme: AppTextTheme.lightTextTheme,

      splashFactory: InkSparkle.splashFactory,

      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: DepthPageTransitionsBuilder(),
          TargetPlatform.iOS: DepthPageTransitionsBuilder(),
        },
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: AppTones.mist,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: AppColors.primary.withValues(alpha: 0.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
        ),
        titleTextStyle: const TextStyle(
          color: AppColors.primary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textSecondary,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        indicator: const UnderlineTabIndicator(
          borderRadius: BorderRadius.all(Radius.circular(4)),
          borderSide: BorderSide(width: 3.5, color: AppColors.primary),
        ),
        overlayColor: WidgetStateProperty.all(AppTones.haze),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: AppTones.haze,
        selectedColor: AppColors.primary,
        side: BorderSide.none,
        labelStyle: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),

      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(Colors.white),
          surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
        ),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppColors.primary
                : Colors.white,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : AppColors.primary,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : AppColors.primary,
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: AppColors.primary),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.primary,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),

      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        secondary: AppColors.secondary,
        surface: AppColors.surface,
        error: AppColors.error,
      ),

      // ======================================================
      // AppBar
      // ======================================================

      appBarTheme: const AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 2,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        toolbarHeight: AppSizes.appBarHeight,
      ),

      // ======================================================
      // Cards
      // ======================================================

      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: AppColors.primary.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppTones.haze, width: 1),
        ),
      ),

      // ======================================================
      // Elevated Button
      // ======================================================

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(
            double.infinity,
            AppSizes.buttonHeight,
          ),
          elevation: 0,
          shadowColor: Colors.transparent,
          enableFeedback: true,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ).copyWith(backgroundBuilder: depthButtonBackground),
      ),

      filledButtonTheme: const FilledButtonThemeData(
        style: ButtonStyle(
          backgroundBuilder: depthButtonBackground,
          enableFeedback: true,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
          ),
        ),
      ),

      // ======================================================
      // Outlined Button
      // ======================================================

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(
            double.infinity,
            AppSizes.buttonHeight,
          ),
          side: const BorderSide(
            color: AppColors.primary,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              AppSizes.buttonRadius,
            ),
          ),
        ),
      ),

      // ======================================================
      // Text Button
      // ======================================================

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
        ),
      ),

      // ======================================================
      // Input Decoration
      // ======================================================

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // The field in use gets a soft lilac glow.
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.focused) &&
                  !states.contains(WidgetState.error)
              ? const Color(0xFFF4F5FF)
              : Colors.white,
        ),
        floatingLabelStyle: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: AppColors.primary,

        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),

        border: OutlineInputBorder(
          borderRadius:
          BorderRadius.circular(AppSizes.inputRadius),
          borderSide: const BorderSide(
            color: AppColors.border,
          ),
        ),

        enabledBorder: OutlineInputBorder(
          borderRadius:
          BorderRadius.circular(AppSizes.inputRadius),
          borderSide: const BorderSide(
            color: AppColors.border,
          ),
        ),

        focusedBorder: OutlineInputBorder(
          borderRadius:
          BorderRadius.circular(AppSizes.inputRadius),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 2,
          ),
        ),

        errorBorder: OutlineInputBorder(
          borderRadius:
          BorderRadius.circular(AppSizes.inputRadius),
          borderSide: const BorderSide(
            color: AppColors.error,
          ),
        ),
      ),

      // ======================================================
      // Divider
      // ======================================================

      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: AppSizes.dividerThickness,
      ),

      // ======================================================
      // Floating Action Button
      // ======================================================

      floatingActionButtonTheme:
      const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),

      // ======================================================
      // Progress Indicator
      // ======================================================

      progressIndicatorTheme:
      const ProgressIndicatorThemeData(
        color: AppColors.primary,
      ),

      // ======================================================
      // SnackBar
      // ======================================================

      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primary,
        contentTextStyle: AppTextTheme.lightTextTheme.bodyMedium!
            .copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        elevation: 10,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),

      // ======================================================
      // Checkbox
      // ======================================================

      checkboxTheme: CheckboxThemeData(
        fillColor:
        WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return Colors.white;
        }),
      ),

      // ======================================================
      // Radio
      // ======================================================

      radioTheme: RadioThemeData(
        fillColor:
        WidgetStateProperty.resolveWith((states) {
          return AppColors.primary;
        }),
      ),

      // ======================================================
      // Switch
      // ======================================================

      switchTheme: SwitchThemeData(
        thumbColor:
        WidgetStateProperty.resolveWith((states) {
          return Colors.white;
        }),
        trackColor:
        WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return Colors.grey;
        }),
      ),
    );
  }

  // ==========================================================
  // DARK THEME
  // ==========================================================

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,

      brightness: Brightness.dark,

      primaryColor: AppColors.primary,

      scaffoldBackgroundColor: const Color(0xFF121212),

      fontFamily: 'Roboto',

      textTheme: AppTextTheme.darkTextTheme,

      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        secondary: AppColors.secondary,
      ),
    );
  }
}