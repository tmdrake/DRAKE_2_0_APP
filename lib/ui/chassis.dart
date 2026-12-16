import 'package:flutter/material.dart';

/// Chassis wordmark. RFMON paints the second half in readout green.
class DrakeMark extends StatelessWidget {
  const DrakeMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: Chassis.mono.copyWith(color: Chassis.ink, fontSize: 16),
        children: const [
          TextSpan(text: 'DRA'),
          TextSpan(text: 'KE', style: TextStyle(color: Chassis.green)),
        ],
      ),
    );
  }
}

/// RFMON site chassis. See TMDrake-rfmon wordpress/theme/rfmon/style.css.
class Chassis {
  static const bg = Color(0xFF07090D);
  static const panel = Color(0xFF10151C);
  static const panel2 = Color(0xFF0C1117);
  static const line = Color(0xFF243044);
  static const ink = Color(0xFFE6EEF6);
  static const muted = Color(0xFF8B9BB0);
  static const green = Color(0xFF7DFFB2);
  static const amber = Color(0xFFFFB020);
  static const danger = Color(0xFFFF6B6B);
  static const onGreen = Color(0xFF04140C);

  static const mono = TextStyle(
    fontFamily: 'Cascadia Code',
    fontFamilyFallback: <String>['Consolas', 'monospace'],
    letterSpacing: 1.4,
  );

  static ThemeData theme() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: green,
      onPrimary: onGreen,
      secondary: amber,
      onSecondary: onGreen,
      error: danger,
      onError: ink,
      surface: panel,
      onSurface: ink,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      fontFamily: 'Segoe UI',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xCC07090D),
        surfaceTintColor: Colors.transparent,
        indicatorColor: green.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: 'Cascadia Code',
            fontFamilyFallback: const ['Consolas', 'monospace'],
            fontSize: 11,
            letterSpacing: 0.6,
            color: selected ? green : muted,
          );
        }),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: panel,
        contentTextStyle: TextStyle(color: ink),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: panel),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: panel),
    );
  }
}
