import 'package:flutter/material.dart';

import 'design_tokens.dart';

abstract final class AppTheme {
  static ThemeData light({bool reducedMotion = false}) {
    final colors = ColorScheme.fromSeed(seedColor: CareTokens.teal).copyWith(
      primary: CareTokens.deepTeal,
      onPrimary: Colors.white,
      primaryContainer: CareTokens.mint,
      onPrimaryContainer: CareTokens.deepTeal,
      secondary: CareTokens.teal,
      onSecondary: Colors.white,
      secondaryContainer: CareTokens.mint,
      onSecondaryContainer: CareTokens.deepTeal,
      surface: CareTokens.surface,
      onSurface: CareTokens.ink,
      surfaceContainerLowest: CareTokens.surface,
      surfaceContainerLow: CareTokens.background,
      surfaceContainer: CareTokens.snapshot,
      surfaceContainerHigh: CareTokens.snapshot,
      surfaceContainerHighest: CareTokens.snapshot,
      onSurfaceVariant: CareTokens.muted,
      outline: CareTokens.muted,
      outlineVariant: CareTokens.border,
      error: CareTokens.error,
      onError: Colors.white,
      errorContainer: CareTokens.errorSurface,
      onErrorContainer: CareTokens.error,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final duration = reducedMotion ? Duration.zero : CareTokens.fast;
    const buttonShape = StadiumBorder();
    return base.copyWith(
      scaffoldBackgroundColor: CareTokens.background,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      textTheme: base.textTheme.copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w600,
          letterSpacing: -1,
          height: 1.15,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          fontSize: 14,
          height: 1.45,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          height: 1.4,
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          fontSize: 12,
          height: 1.35,
        ),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: base.textTheme.labelMedium?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: CareTokens.background,
        foregroundColor: CareTokens.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        toolbarHeight: 64,
      ),
      cardTheme: CardThemeData(
        color: CareTokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CareTokens.radius),
          side: const BorderSide(color: CareTokens.border, width: .7),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintStyle: const TextStyle(color: CareTokens.muted, fontSize: 14),
        labelStyle: const TextStyle(color: CareTokens.ink, fontSize: 14),
        floatingLabelStyle: const TextStyle(
          color: CareTokens.deepTeal,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
          borderSide: const BorderSide(color: CareTokens.teal, width: 2),
        ),
        hintMaxLines: 2,
        helperMaxLines: 5,
        errorMaxLines: 5,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
          borderSide: const BorderSide(color: CareTokens.inputBorder),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
          borderSide: const BorderSide(color: CareTokens.border),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
          borderSide: const BorderSide(color: CareTokens.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
          borderSide: const BorderSide(color: CareTokens.error, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: buttonShape,
          animationDuration: duration,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: buttonShape,
          animationDuration: duration,
          side: const BorderSide(color: CareTokens.border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          animationDuration: duration,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          animationDuration: duration,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: CareTokens.deepTeal,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            color: CareTokens.deepTeal,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? Colors.white
                : CareTokens.muted,
            size: 22,
          ),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: CareTokens.teal,
        linearTrackColor: CareTokens.mint,
        borderRadius: BorderRadius.all(Radius.circular(100)),
        linearMinHeight: 4,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: CareTokens.deepTeal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(
        color: CareTokens.border,
        thickness: .7,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: CareTokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CareTokens.heroRadius),
          side: const BorderSide(color: CareTokens.border),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: CareTokens.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: CarePageTransitions(reducedMotion: reducedMotion),
        },
      ),
    );
  }
}
