# LOGIC UI Components Skill

A comprehensive skill for building acrylic/glassmorphism calculator apps with the UI patterns and components from the LOGIC app.

## Overview

This skill provides reusable UI components, patterns, and design tokens from the LOGIC calculator app. It covers the complete acrylic/glassmorphism design system including dynamic backgrounds, glassmorphism components, scientific function layouts, and theme management.

## Design Tokens

### Colors
```dart
// AppTheme defaults
static const Color oledBlack = Color(0xFF000000);
static const Color pureWhite = Color(0xFFFFFFFF);
static const AppTheme defaults = AppTheme(accent: pureWhite, background: oledBlack);

// Theme presets (8)
const List<_ThemePreset> themePresets = [
  _ThemePreset('OLED Black', Color(0xFF000000), Color(0xFFFFFFFF), isDefault: true),
  _ThemePreset('White', Color(0xFFFFFFFF), Color(0xFF000000), isDefault: true),
  _ThemePreset('Midnight', Color(0xFF0B1026), Color(0xFF74B9FF)),
  _ThemePreset('Royal', Color(0xFF1A0B2E), Color(0xFFB388FF)),
  _ThemePreset('Crimson', Color(0xFF2A0508), Color(0xFFFF6B6B)),
  _ThemePreset('Forest', Color(0xFF06201A), Color(0xFF00D4AA)),
  _ThemePreset('Sunset', Color(0xFF2B1206), Color(0xFFF5A623)),
  _ThemePreset('Paper', Color(0xFFF4EFE6), Color(0xFFE17055)),
];
```

### Spacing & Sizing
```dart
// Button sizes
const double calculatorButtonSize = 68.0;
const double scientificButtonHeight = 52.0;
const double converterButtonSize = 56.0;
const double iconButtonSize = 40.0;
const double circleButtonSize = 32.0;

// Border radius
const double cardRadius = 36.0;
const double panelRadius = 28.0;
const double buttonRadius = 20.0; // half of button size
const double capsuleRadius = 26.0; // half of scientific button height
const double inputRadius = 18.0;
const double chipRadius = 14.0;

// Shadows
const double shadowBlur = 12.0;
const double shadowOffset = 6.0;
const double pressedShadowBlur = 4.0;
const double pressedShadowOffset = 1.0;
```

### Animation Durations
```dart
const Duration fastAnimation = Duration(milliseconds: 80);
const Duration mediumAnimation = Duration(milliseconds: 180);
const Duration slowAnimation = Duration(milliseconds: 260);
const Duration switchAnimation = Duration(milliseconds: 260);
const Duration backgroundAnimation = Duration(seconds: 15);
```

---

## Core Components

### 1. AppTheme & Theme Controller
```dart
class AppTheme {
  final Color accent;
  final Color background;
  
  bool get isLight => background.computeLuminance() > 0.45;
  Color get foreground => isLight ? Colors.black : Colors.white;
  Color get onAccent => accent.computeLuminance() > 0.45 ? Colors.black : Colors.white;
  Color get visibleAccent { /* contrast logic */ }
  bool get isMonochrome => HSVColor.fromColor(background).saturation < 0.12;
  AppTheme copyWith({Color? accent, Color? background});
}

final ValueNotifier<AppTheme> appTheme = ValueNotifier(AppTheme.defaults);

class AppThemeController {
  static Future<void> load();
  static Future<void> setTheme(AppTheme theme);
  static Future<void> setAccent(Color c);
  static Future<void> setBackground(Color c);
  static Future<void> addCustomColor(Color c);
  static Future<void> removeCustomColor(Color c);
}
```

### 2. Dynamic Fluid Background
```dart
class _DynamicFluidBackground extends StatelessWidget {
  final AnimationController controller;
  final AppTheme theme;
  
  // 6 layered waves with blur, theme-aware colors
  // RepaintBoundary for performance
  // BlendMode.screen for dark, BlendMode.multiply for light
}

class _FluidPainter extends CustomPainter {
  // 6 waves with configurable: yOffset, heightFactor, frequency, speed
  // Palette generation from theme (accent/background hue variations)
}
```

### 3. Glassmorphism Components

#### Glass Button
```dart
class _GlassButton extends StatefulWidget {
  final String text;
  final BtnType type; // number, operator, function, clear, equals
  final VoidCallback onTap;
  final double size;
  final Color accentColor;
  
  // Neumorphic shadows, press animation, haptic feedback
  // Type-specific colors: equals=accent, operator=accent text, function=medium glass
}
```

#### Glass Icon Button
```dart
Widget _glassIconButton({
  required IconData icon,
  required VoidCallback onTap,
  bool isActive = false,
}) {
  // 40x40, animated container, active state styling
  // Haptic feedback on tap
}
```

#### Glass Circle Button
```dart
Widget _glassCircleButton({
  required IconData icon,
  required VoidCallback onTap,
  bool enabled = true,
}) {
  // 32x32, circular, disabled opacity animation
}
```

#### Glass Panel
```dart
Container(
  decoration: BoxDecoration(
    color: fg.withValues(alpha: 0.12),
    borderRadius: BorderRadius.circular(36),
    border: Border.all(color: fg.withValues(alpha: 0.22), width: 1.5),
  ),
  child: BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
    child: content,
  ),
)
```

### 3. Scientific Function Row
```dart
Widget _buildScientificRow() {
  // Horizontal ListView with 30+ functions
  // Gradient fade edges (left/right)
  // Capsule buttons with dynamic width
  // BouncingScrollPhysics
  
  final scientificFunctions = [
    // Trigonometric: sin, cos, tan, asin, acos, atan, sinh, cosh, tanh
    // Logarithmic: log, ln, log2, log10, exp, expm1
    // Power/Root: x², x³, xʸ, √, ∛, ʸ√x
    // Constants: π, e, φ, τ
    // Combinatorics: x!, nPr, nCr
    // Other: abs, mod, 10ˣ, 2ˣ, eˣ, round, floor, ceil, 1/x, %, ±
  ];
}
```

### 4. Scientific Capsule Button
```dart
class _ScientificCapsuleButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final bool isDark;
  final Color textColor;
  final Color accentColor;
  
  // Dynamic width: 42 (1-2 chars), 52 (3-4 chars), 68 (5+ chars)
  // Vertical stadium pill (borderRadius: 26)
  // Light/Dark gradients with press state
  // Neumorphic shadows with press animation
  // Scale animation on press (0.92)
}
```

### 5. Calculator Keypad
```dart
Widget _buildGrid({double buttonSize = 68}) {
  // 4x5 grid using _buildRow
  // Bottom row: 0 | . | ⌫ | = (4 equal columns)
  // _buildRow uses Expanded for equal column widths
}

Widget _buildRow(List<_ButtonData> buttons, {double buttonSize = 68}) {
  Row(
    children: buttons.map((btn) => Expanded(
      child: Padding(
        padding: EdgeInsets.only(left: index == 0 ? 0 : 10),
        child: _GlassButton(...),
      ),
    )).toList(),
  )
}
```

### 6. History Overlay
```dart
Widget _buildHistoryOverlay() {
  // GestureDetector to dismiss on background tap
  // Acrylic panel with blur, border, shadow
  // Header with icon, title, clear button
  // ListView.separated with _HistoryEntryTile
  // Flexible for scroll, shrinkWrap
}

class _HistoryEntryTile extends StatelessWidget {
  // Container with acrylic background, border
  // Expression + formatted result
  // Chevron indicator
  // Tap to recall
}
```

### 7. Settings Sheet
```dart
class _SettingsSheet extends StatefulWidget {
  // DraggableScrollableSheet (0.4 - 0.95)
  // BackdropFilter + AnimatedContainer
  // Sections: App Color, Number Formatting, Display Options, About
  
  // App Color:
  // - Live preview (_ThemePreview)
  // - Theme presets horizontal list (_PresetCard)
  // - Accent/Background swatches (_swatchGrid with _ColorSwatch)
  // - Custom color picker (_ColorPickerDialog)
  
  // Number Formatting: 5 options with monospace preview
  // Display Options: Fullscreen toggle (_buildToggleTile)
}
```

### 8. Custom Color Picker
```dart
class _ColorPickerDialog extends StatefulWidget {
  // HSV color model
  // SV square drag (saturation/value)
  // Hue slider drag
  // Live preview + hex input with validation
  // _SvPainter for saturation/value square
  // _thumb widget for draggable indicators
}
```

### 9. Converter UI
```dart
Widget _buildConverterUI() {
  // Category tabs (Temperature, Weight, Currency)
  // From/To displays with unit dropdown
  // Swap button
  // 4x4 keypad matching calculator layout
}
```

### 10. Tip Calculator
```dart
Widget _buildTipUI() {
  // Hero card with per-person total
  // Split people stepper
  // Tip preset pills (10%, 15%, 18%, 20%, 25%)
  // Custom slider (0-50%)
  // Bill input display + keypad
  // Quick add buttons (+$10, +$20, +$50)
}
```

### 11. BMI Calculator
```dart
Widget _buildBmiUI() {
  // Unit toggle (Metric/Imperial)
  // Hero score card with category badge
  // Spectrum bar with gradient + needle
  // Height/Weight steppers + sliders
  // Healthy range calculation
}
```

### 11. Number Formatter
```dart
class NumberFormatter {
  static String format(double value, {required NumberFormatOption option, int maxSignificantDigits = 15});
  static String _formatScientific(...);
  static double parse(String formatted, NumberFormatOption option);
  
  // Live formatting: _formatInputLive, _stripFormatting, _removeLastDigit
  // Handles: grouping separators, decimal separators, negatives, scientific notation
}

enum NumberFormatOption {
  commaDot('1,234.56', ',', '.'),
  dotComma('1.234,56', '.', ','),
  spaceComma('1 234,56', ' ', ','),
  spaceDot('1 234.56', ' ', '.'),
  none('1234.56', '', '.');
}
```

### 12. History Manager
```dart
class HistoryManager {
  static const maxEntries = 100;
  static final ValueNotifier<List<HistoryEntry>> entries = ValueNotifier([]);
  
  static Future<void> load();
  static Future<void> add(expression, result, formattedResult);
  static Future<void> clear();
  
  // JSON serialization with legacy pipe format support
}
```

---

## Usage Patterns

### Creating a Glass Button
```dart
_GlassButton(
  text: '=',
  type: BtnType.equals,
  onTap: () => calculate(),
  size: 68,
  accentColor: theme.visibleAccent,
)
```

### Creating a Scientific Capsule
```dart
_ScientificCapsuleButton(
  label: 'sin',
  onTap: () => handleScientific('sin'),
  isDark: !theme.isLight,
  textColor: theme.foreground,
  accentColor: theme.visibleAccent,
)
```

### Using the Theme
```dart
ValueListenableBuilder<AppTheme>(
  valueListenable: appTheme,
  builder: (context, t, _) {
    return MaterialApp(
      theme: ThemeData(
        brightness: t.isLight ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: t.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: t.visibleAccent,
          brightness: t.isLight ? Brightness.light : Brightness.dark,
        ),
      ),
      home: MyApp(),
    );
  },
)
```

### Adding Custom Colors
```dart
await AppThemeController.addCustomColor(Color(0xFF123456));
await AppThemeController.setAccent(Color(0xFF123456));
await AppThemeController.setBackground(Color(0xFF654321));
```

### Number Formatting
```dart
// Live formatting while typing
_displayText = _formatInputLive(rawInput);

// Parsing for calculations
final value = NumberFormatter.parse(_displayText, _numberFormat);

// Formatting results
_displayText = NumberFormatter.format(result, option: _numberFormat);
```

---

## Integration Guide

1. **Copy the design tokens** into your project's constants file
2. **Copy component classes** (_GlassButton, _ScientificCapsuleButton, etc.)
3. **Set up AppTheme + AppThemeController** with SharedPreferences
4. **Add DynamicFluidBackground** to your scaffold background
5. **Wrap content in Glass Panels** with BackdropFilter
6. **Use ValueListenableBuilder** for theme-reactive UI
7. **Add HistoryManager** for persistent calculation history

---

## Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter
  shared_preferences: ^2.5.0
  # No external UI packages needed - pure Flutter
```

---

## License

MIT License - Feel free to use and modify.