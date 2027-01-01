import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppThemeController.load();
  await HistoryManager.load();
  runApp(const AcrylicCalculatorApp());
}

Widget _mobileAwareBackdropBlur(
  BuildContext context, {
  required double sigma,
  required Widget child,
}) {
  if (MediaQuery.sizeOf(context).shortestSide < 600) return child;
  return BackdropFilter(
    filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
    child: child,
  );
}

// ────────────────────────────────────────────────
// App Theme (accent + background), shared app-wide
// ────────────────────────────────────────────────

/// Immutable description of the app's colors.
/// Default = OLED black background with a white accent.
class AppTheme {
  final Color accent;
  final Color background;

  /// Translucent background mode: frosted panels over the phone wallpaper.
  /// [panelOpacity] reaches true 0 (no fill — wallpaper shows through) and
  /// [backdropBlur] is the independent frosted-glass blur sigma.
  final bool translucent;
  final double panelOpacity; // 0.0–1.0, 0 = wallpaper shows through
  final double backdropBlur; // sigma 0–40

  const AppTheme({
    required this.accent,
    required this.background,
    this.translucent = false,
    this.panelOpacity = 0.72,
    this.backdropBlur = 18,
  });

  /// Scaffold fill: transparent in translucent mode so the wallpaper can
  /// show through; the chosen background colour otherwise.
  Color get scaffoldBackground =>
      translucent ? Colors.transparent : background;

  static const Color oledBlack = Color(0xFF000000);
  static const Color pureWhite = Color(0xFFFFFFFF);

  /// Default app look: OLED black + white.
  static const AppTheme oled = AppTheme(accent: pureWhite, background: oledBlack);

  /// Light look: white background + black accent.
  static const AppTheme white = AppTheme(accent: oledBlack, background: pureWhite);

  static const AppTheme defaults = oled;

  /// True when the background is light, so text/icons must be dark.
  bool get isLight => background.computeLuminance() > 0.45;

  /// True when the background is pitch black OLED.
  bool get isOled =>
      background.toARGB32() == oledBlack.toARGB32() ||
      background.computeLuminance() < 0.01;

  /// Main color for text, icons and glass tint (contrasts the background).
  Color get foreground => isLight ? Colors.black : Colors.white;

  /// Text color drawn on top of the accent color (e.g. "=" button).
  Color get onAccent =>
      accent.computeLuminance() > 0.45 ? Colors.black : Colors.white;

  /// Accent guaranteed to be visible on the background. If the user picks an
  /// accent almost identical to the background, fall back to the foreground.
  Color get visibleAccent {
    final a = accent.computeLuminance();
    final b = background.computeLuminance();
    final contrast = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
    return contrast < 1.4 ? foreground : accent;
  }

  /// True when the background is (nearly) colorless – pure OLED/white/gray.
  bool get isMonochrome => HSVColor.fromColor(background).saturation < 0.12;

  AppTheme copyWith({
    Color? accent,
    Color? background,
    bool? translucent,
    double? panelOpacity,
    double? backdropBlur,
  }) =>
      AppTheme(
        accent: accent ?? this.accent,
        background: background ?? this.background,
        translucent: translucent ?? this.translucent,
        // Lower bound is 0.0 on purpose: opacity 0 must mean no fill.
        panelOpacity: (panelOpacity?.isFinite ?? false)
            ? panelOpacity!.clamp(0.0, 1.0)
            : this.panelOpacity,
        backdropBlur: (backdropBlur?.isFinite ?? false)
            ? backdropBlur!.clamp(0, 40)
            : this.backdropBlur,
      );

  @override
  bool operator ==(Object other) =>
      other is AppTheme &&
      other.accent.toARGB32() == accent.toARGB32() &&
      other.background.toARGB32() == background.toARGB32() &&
      other.translucent == translucent &&
      other.panelOpacity == panelOpacity &&
      other.backdropBlur == backdropBlur;

  @override
  int get hashCode => Object.hash(accent.toARGB32(), background.toARGB32(),
      translucent, panelOpacity, backdropBlur);
}

/// Global notifier so any widget can react to theme changes instantly.
final ValueNotifier<AppTheme> appTheme = ValueNotifier(AppTheme.defaults);

/// Loads / saves the theme with SharedPreferences.
class AppThemeController {
  static const _accentKey = 'accent_color';
  static const _backgroundKey = 'background_color';
  static const _translucentKey = 'translucent_mode';
  static const _panelOpacityKey = 'panel_opacity';
  static const _backdropBlurKey = 'backdrop_blur';
  static const _customColorsKey = 'custom_colors';

  /// User-created colors shown in the swatch rows.
  static final ValueNotifier<List<Color>> customColors = ValueNotifier([]);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final accent = prefs.getInt(_accentKey);
      final bg = prefs.getInt(_backgroundKey);
      double numOr(Object? v, double fallback) =>
          v is num && v.isFinite ? v.toDouble() : fallback;
      appTheme.value = AppTheme(
        accent: accent != null ? Color(accent) : AppTheme.defaults.accent,
        background: bg != null ? Color(bg) : AppTheme.defaults.background,
        translucent: prefs.getBool(_translucentKey) ?? false,
        panelOpacity: numOr(prefs.getDouble(_panelOpacityKey), 0.72)
            .clamp(0.0, 1.0),
        backdropBlur:
            numOr(prefs.getDouble(_backdropBlurKey), 18).clamp(0, 40),
      );
      TranslucentWindow.apply(appTheme.value);
      customColors.value = (prefs.getStringList(_customColorsKey) ?? [])
          .map((s) => int.tryParse(s))
          .whereType<int>()
          .map((v) => Color(v))
          .toList();
    } catch (_) {
      appTheme.value = AppTheme.defaults;
    }
  }

  static Future<void> setTheme(AppTheme theme) async {
    appTheme.value = theme;
    TranslucentWindow.apply(theme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_accentKey, theme.accent.toARGB32());
    await prefs.setInt(_backgroundKey, theme.background.toARGB32());
    await prefs.setBool(_translucentKey, theme.translucent);
    await prefs.setDouble(_panelOpacityKey, theme.panelOpacity);
    await prefs.setDouble(_backdropBlurKey, theme.backdropBlur);
  }

  static Future<void> setTranslucent(bool v) =>
      setTheme(appTheme.value.copyWith(translucent: v));

  static Future<void> setPanelOpacity(double v) =>
      setTheme(appTheme.value.copyWith(panelOpacity: v));

  static Future<void> setBackdropBlur(double v) =>
      setTheme(appTheme.value.copyWith(backdropBlur: v));

  static Future<void> setAccent(Color c) =>
      setTheme(appTheme.value.copyWith(accent: c));

  static Future<void> setBackground(Color c) =>
      setTheme(appTheme.value.copyWith(background: c));

  static Future<void> reset() => setTheme(AppTheme.defaults);

  static Future<void> addCustomColor(Color c) async {
    final list = customColors.value
        .where((e) => e.toARGB32() != c.toARGB32())
        .toList()
      ..insert(0, c);
    if (list.length > 8) list.removeRange(8, list.length);
    customColors.value = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _customColorsKey,
      list.map((e) => e.toARGB32().toString()).toList(),
    );
  }

  static Future<void> removeCustomColor(Color c) async {
    final list =
        customColors.value.where((e) => e.toARGB32() != c.toARGB32()).toList();
    customColors.value = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _customColorsKey,
      list.map((e) => e.toARGB32().toString()).toList(),
    );
  }
}

/// Android window control for translucent mode: shows the real phone
/// wallpaper behind the app and (API 31+) frosts it with blur-behind.
/// No-op on web/other platforms, where a simulated backdrop is drawn.
class TranslucentWindow {
  static const _channel = MethodChannel('metic/translucent_window');

  static void apply(AppTheme theme) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _channel.invokeMethod<void>('apply', {
      'enabled': theme.translucent,
      'blur': theme.backdropBlur,
    }).catchError((_) {});
  }
}

/// Full-screen translucent backdrop: blur + tint over the wallpaper.
/// At panel opacity 0 the tint alpha is exactly 0 — wallpaper only.
/// On web there is no phone wallpaper, so a simulated gradient backdrop
/// is drawn and the sliders work over it.
class TranslucentBackdrop extends StatelessWidget {
  final AppTheme theme;
  final Widget child;
  const TranslucentBackdrop(
      {super.key, required this.theme, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!theme.translucent) return child;
    final tint = ColoredBox(
      key: const ValueKey('translucent-tint'),
      color: theme.background
          .withValues(alpha: theme.panelOpacity * 0.55),
    );
    return Stack(
      children: [
        if (kIsWeb || defaultTargetPlatform != TargetPlatform.android)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.background,
                    Color.alphaBlend(
                        theme.accent.withValues(alpha: 0.35),
                        theme.background),
                    theme.background,
                  ],
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: theme.backdropBlur > 0
              ? BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: theme.backdropBlur,
                    sigmaY: theme.backdropBlur,
                  ),
                  child: tint,
                )
              : tint,
        ),
        child,
      ],
    );
  }
}

String colorToHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color? hexToColor(String input) {
  var hex = input.trim().replaceAll('#', '');
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  if (hex.length != 6) return null;
  final v = int.tryParse(hex, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// Number formatting options for the calculator display
enum NumberFormatOption {
  commaDot('1,234.56', ',', '.'),
  dotComma('1.234,56', '.', ','),
  spaceComma('1 234,56', ' ', ','),
  spaceDot('1 234.56', ' ', '.'),
  none('1234.56', '', '.');

  const NumberFormatOption(this.example, this.groupSeparator, this.decimalSeparator);
  final String example;
  final String groupSeparator;
  final String decimalSeparator;
}

/// Shared number formatting helper
class NumberFormatter {
  static String format(
    double value, {
    required NumberFormatOption option,
    int maxSignificantDigits = 15,
  }) {
    // Handle special values
    if (value.isNaN) return 'NaN';
    if (value.isInfinite) return value.isNegative ? '-∞' : '∞';

    // Check if we should use scientific notation
    final absValue = value.abs();
    if (absValue >= 1e15 || (absValue > 0 && absValue < 1e-6)) {
      return _formatScientific(value, option: option, maxSignificantDigits: maxSignificantDigits);
    }

    // Split into integer and decimal parts
    final isNegative = value < 0;
    final absVal = absValue;
    
    // Get the decimal part as string without scientific notation
    String fullStr = absVal.toStringAsFixed(10).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    
    // Handle case where toStringAsFixed might still produce scientific notation for very small numbers
    if (fullStr.contains('e') || fullStr.contains('E')) {
      return _formatScientific(value, option: option, maxSignificantDigits: maxSignificantDigits);
    }

    final parts = fullStr.split('.');
    String integerPart = parts[0];
    String decimalPart = parts.length > 1 ? parts[1] : '';

    // Add grouping separators to integer part
    if (option.groupSeparator.isNotEmpty && integerPart.length > 3) {
      final buffer = StringBuffer();
      for (int i = 0; i < integerPart.length; i++) {
        final posFromRight = integerPart.length - i;
        if (i > 0 && posFromRight % 3 == 0) {
          buffer.write(option.groupSeparator);
        }
        buffer.write(integerPart[i]);
      }
      integerPart = buffer.toString();
    }

    // Build result
    final result = StringBuffer();
    if (isNegative) result.write('-');
    result.write(integerPart);
    if (decimalPart.isNotEmpty) {
      result.write(option.decimalSeparator);
      result.write(decimalPart);
    }

    return result.toString();
  }

  static String _formatScientific(
    double value, {
    required NumberFormatOption option,
    required int maxSignificantDigits,
  }) {
    final raw = value.toStringAsExponential(maxSignificantDigits - 1);
    final parts = raw.split('e');
    var mantissa = parts[0]
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    if (option.decimalSeparator != '.') {
      mantissa = mantissa.replaceAll('.', option.decimalSeparator);
    }
    final exponent = int.parse(parts[1]);
    return '${mantissa}e${exponent >= 0 ? '+' : ''}$exponent';
  }

  /// Strip formatting separators from a string to get a parseable number
  static double parse(String formatted, NumberFormatOption option) {
    var cleaned = formatted.trim();
    if (cleaned == '∞') return double.infinity;
    if (cleaned == '-∞') return double.negativeInfinity;
    if (cleaned == 'NaN' || cleaned == 'Error') return double.nan;
    if (option.groupSeparator.isNotEmpty) {
      cleaned = cleaned.replaceAll(option.groupSeparator, '');
    }
    if (option.decimalSeparator != '.') {
      cleaned = cleaned.replaceAll(option.decimalSeparator, '.');
    }
    cleaned = cleaned.replaceAll(' ', '');
    return double.tryParse(cleaned) ?? 0.0;
  }
}

/// History entry with expression, raw result, formatted result, and timestamp
class HistoryEntry {
  final String expression;
  final double result;
  final String formattedResult;
  final DateTime timestamp;

  HistoryEntry({
    required this.expression,
    required this.result,
    required this.formattedResult,
    required this.timestamp,
  });

  /// Standard robust JSON serialization
  String toJson() {
    return jsonEncode({
      'e': expression,
      'r': result.isFinite ? result : result.toString(),
      'f': formattedResult,
      't': timestamp.millisecondsSinceEpoch,
    });
  }

  /// Deserializer supporting standard JSON and backwards compatibility with legacy pipe '|'
  static HistoryEntry? fromJson(String raw) {
    try {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        final Map<String, dynamic> data = jsonDecode(trimmed);
        final expr = data['e']?.toString() ?? '';
        final res = (data['r'] is num)
            ? (data['r'] as num).toDouble()
            : double.tryParse(data['r']?.toString() ?? '0') ?? 0.0;
        // double.tryParse handles 'Infinity'/'-Infinity'/'NaN' strings
        // written for non-finite results (jsonEncode rejects them raw).
        final formatted = data['f']?.toString() ?? '';
        final timeMs = (data['t'] is num)
            ? (data['t'] as num).toInt()
            : int.tryParse(data['t']?.toString() ?? '0') ??
                DateTime.now().millisecondsSinceEpoch;
        return HistoryEntry(
          expression: expr,
          result: res,
          formattedResult: formatted,
          timestamp: DateTime.fromMillisecondsSinceEpoch(timeMs),
        );
      }

      // Fallback for legacy format: expression|result|formattedResult|timestamp
      final parts = trimmed.split('|');
      if (parts.length >= 4) {
        final expr = parts[0];
        final res = double.tryParse(parts[1]) ?? 0.0;
        final formatted = parts[2];
        final timeMs =
            int.tryParse(parts[3]) ?? DateTime.now().millisecondsSinceEpoch;
        return HistoryEntry(
          expression: expr,
          result: res,
          formattedResult: formatted,
          timestamp: DateTime.fromMillisecondsSinceEpoch(timeMs),
        );
      }
    } catch (_) {
      // Ignore unparseable entry
    }
    return null;
  }
}

/// Central persistent controller for calculation history.
/// Preloaded before runApp so data is instantly available and never lost.
class HistoryManager {
  static const String _key = 'calc_history';
  static const int maxEntries = 100;

  static final ValueNotifier<List<HistoryEntry>> entries =
      ValueNotifier<List<HistoryEntry>>([]);

  /// Load all entries from SharedPreferences into memory.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_key) ?? [];
      final loaded = <HistoryEntry>[];
      for (final item in list) {
        final entry = HistoryEntry.fromJson(item);
        if (entry != null) {
          loaded.add(entry);
        }
      }
      entries.value = loaded;
    } catch (_) {
      // Preserve memory state if reading fails
    }
  }

  /// Add a calculation to history and immediately commit to disk.
  static Future<void> add(
      String expression, double result, String formattedResult) async {
    final entry = HistoryEntry(
      expression: expression,
      result: result,
      formattedResult: formattedResult,
      timestamp: DateTime.now(),
    );

    final current = List<HistoryEntry>.from(entries.value);
    while (current.length >= maxEntries) {
      current.removeAt(0);
    }
    current.add(entry);
    entries.value = current;

    try {
      final prefs = await SharedPreferences.getInstance();
      final stringList = current.map((e) => e.toJson()).toList();
      await prefs.setStringList(_key, stringList);
    } catch (_) {}
  }

  /// Clear history only when the user explicitly triggers it.
  static Future<void> clear() async {
    entries.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}

class AcrylicCalculatorApp extends StatelessWidget {
  const AcrylicCalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppTheme>(
      valueListenable: appTheme,
      builder: (context, t, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'LOGIC',
          color: Colors.transparent,
          builder: (context, child) =>
              TranslucentBackdrop(theme: t, child: child!),
          theme: ThemeData(
            brightness: t.isLight ? Brightness.light : Brightness.dark,
            scaffoldBackgroundColor: t.scaffoldBackground,
            colorScheme: ColorScheme.fromSeed(
              seedColor: t.visibleAccent,
              brightness: t.isLight ? Brightness.light : Brightness.dark,
            ),
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}

// ────────────────────────────────────────────────
// Splash Screen
// ────────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _bgController;
  bool _animateBackground = false;
  late AnimationController _animController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;
  late Animation<double> _textFadeAnim;
  late Animation<double> _pulseAnim;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    );

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _scaleAnim = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.6, curve: Curves.elasticOut),
      ),
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );

    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animController,
            curve: const Interval(0.3, 0.7, curve: Curves.easeOut),
          ),
        );

    _textFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.3, 0.7, curve: Curves.easeOut),
      ),
    );

    _pulseAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.6, 1.0, curve: Curves.easeIn),
      ),
    );

    _animController.forward();

    _navTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (_, _, _) => const CalculatorScreen(),
            transitionDuration: const Duration(milliseconds: 600),
            transitionsBuilder: (_, anim, _, child) {
              return FadeTransition(opacity: anim, child: child);
            },
          ),
        );
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shouldAnimate = MediaQuery.sizeOf(context).shortestSide >= 600;
    if (shouldAnimate == _animateBackground) return;
    _animateBackground = shouldAnimate;
    if (shouldAnimate) {
      _bgController.repeat();
    } else {
      _bgController
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _bgController.dispose();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = appTheme.value;
    final fg = t.foreground;
    return Scaffold(
      backgroundColor: t.scaffoldBackground,
      body: Stack(
        children: [
          if (!t.translucent)
            _DynamicFluidBackground(
              controller: _bgController,
              theme: t,
              lowPower: !_animateBackground,
              animate: _animateBackground,
            ),
          Center(
            child: AnimatedBuilder(
              animation: _animController,
              builder: (context, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // App icon
                    Opacity(
                      opacity: _fadeAnim.value,
                      child: Transform.scale(
                        scale: _scaleAnim.value,
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: t.visibleAccent.withValues(alpha: 0.35),
                                blurRadius: 40,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child: Image.asset(
                              'assets/app_icon.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    // App name
                    SlideTransition(
                      position: _slideAnim,
                      child: Opacity(
                        opacity: _textFadeAnim.value,
                        child: Text(
                                                  'LOGIC',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w200,
                            color: fg,
                            letterSpacing: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SlideTransition(
                      position: _slideAnim,
                      child: Opacity(
                        opacity: _textFadeAnim.value,
                        child: Text(
                                                  'LOGIC',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w300,
                            color: fg.withValues(alpha: 0.5),
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 60),
                    // Loading indicator
                    Opacity(
                      opacity: _pulseAnim.value,
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            fg.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Mode enums
// ────────────────────────────────────────────────
enum CalcMode { calculator, converter, tip, bmi }

enum ConverterCategory { temperature, weight, currency }

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _bgController;
  bool _animateBackground = false;

  // Calculator State
  String _displayText = '0';
  String _expressionText = '';
  String _operand = '';
  double _num1 = 0;
  bool _justEvaluated = false;
  bool _waitingForOperand = false;

  // ── Feature 1: History ──
  List<HistoryEntry> get _history => HistoryManager.entries.value;
  bool _showHistory = false;

  // ── Feature 2: Scientific ──
  bool _isScientific = false;

  // ── Feature 3: Converter ──
  CalcMode _calcMode = CalcMode.calculator;
  ConverterCategory _converterCategory = ConverterCategory.temperature;
  String _converterInput = '0';
  int _fromUnitIndex = 0;
  int _toUnitIndex = 1;

  // ── Feature 4: Tip Calculator ──
  double _tipBillAmount = 50.0;
  String _tipBillInput = '50';
  double _tipPercent = 15.0;
  int _tipSplitPeople = 2;

  double get _tipTotalTip => _tipBillAmount * (_tipPercent / 100);
  double get _tipTotalBill => _tipBillAmount + _tipTotalTip;
  double get _tipPerPersonTotal =>
      _tipSplitPeople > 0 ? _tipTotalBill / _tipSplitPeople : _tipTotalBill;
  double get _tipPerPersonTip =>
      _tipSplitPeople > 0 ? _tipTotalTip / _tipSplitPeople : _tipTotalTip;

  void _tipButtonPressed(String btn) {
    HapticFeedback.lightImpact();
    setState(() {
      if (btn == 'AC') {
        _tipBillInput = '0';
        _tipBillAmount = 0.0;
      } else if (btn == '⌫') {
        if (_tipBillInput.length > 1) {
          _tipBillInput = _tipBillInput.substring(0, _tipBillInput.length - 1);
        } else {
          _tipBillInput = '0';
        }
        _tipBillAmount = double.tryParse(_tipBillInput) ?? 0.0;
      } else if (btn == '.') {
        if (!_tipBillInput.contains('.')) {
          _tipBillInput += '.';
        }
      } else {
        if (_tipBillInput == '0') {
          _tipBillInput = btn;
        } else {
          if (_tipBillInput.contains('.')) {
            final parts = _tipBillInput.split('.');
            if (parts.length > 1 && parts[1].length >= 2) return;
          }
          if (_tipBillInput.length < 8) {
            _tipBillInput += btn;
          }
        }
        _tipBillAmount = double.tryParse(_tipBillInput) ?? 0.0;
      }
    });
  }

  // ── Feature 5: BMI Calculator ──
  bool _bmiIsMetric = true; // Metric (cm, kg) vs Imperial (in, lbs)
  double _bmiHeight = 175.0; // cm or inches
  double _bmiWeight = 70.0; // kg or lbs

  double get _bmiScore {
    if (_bmiIsMetric) {
      final hInMeters = _bmiHeight / 100;
      if (hInMeters <= 0) return 0;
      return _bmiWeight / (hInMeters * hInMeters);
    } else {
      if (_bmiHeight <= 0) return 0;
      return (_bmiWeight / (_bmiHeight * _bmiHeight)) * 703;
    }
  }

  String get _bmiCategory {
    final score = _bmiScore;
    if (score < 18.5) return 'Underweight';
    if (score < 25.0) return 'Normal weight';
    if (score < 30.0) return 'Overweight';
    return 'Obese';
  }

  Color get _bmiCategoryColor {
    final score = _bmiScore;
    if (score < 18.5) return const Color(0xFF0A84FF);
    if (score < 25.0) return const Color(0xFF34C759);
    if (score < 30.0) return const Color(0xFFFF9500);
    return const Color(0xFFFF453A);
  }

  // ── Number Formatting ──
  NumberFormatOption _numberFormat = NumberFormatOption.commaDot;

  // ── Theme/Color Settings (driven by the global appTheme notifier) ──
  AppTheme get _theme => appTheme.value;
  Color get _accentColor => _theme.visibleAccent;
  Color get _fg => _theme.foreground;
  bool _isFullscreen = true;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    );
    appTheme.addListener(_onThemeChanged);
    HistoryManager.entries.addListener(_onHistoryChanged);
    _loadSettings();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shouldAnimate = MediaQuery.sizeOf(context).shortestSide >= 600;
    if (shouldAnimate == _animateBackground) return;
    _animateBackground = shouldAnimate;
    if (shouldAnimate) {
      _bgController.repeat();
    } else {
      _bgController
        ..stop()
        ..value = 0;
    }
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  void _onHistoryChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final formatIndex = prefs.getInt('number_format') ?? 0;
    final fullscreen = prefs.getBool('fullscreen') ?? true;
    if (!mounted) return;
    setState(() {
      if (formatIndex >= 0 && formatIndex < NumberFormatOption.values.length) {
        _numberFormat = NumberFormatOption.values[formatIndex];
      }
      _isFullscreen = fullscreen;
    });
    _applyFullscreen(fullscreen);
  }

  void _applyFullscreen(bool fullscreen) {
    SystemChrome.setEnabledSystemUIMode(
      fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _saveNumberFormat(NumberFormatOption option) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('number_format', option.index);
  }

  Future<void> _saveFullscreen(bool fullscreen) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('fullscreen', fullscreen);
  }

  void _addToHistory(String expression, double result) {
    final formattedResult =
        NumberFormatter.format(result, option: _numberFormat);
    HistoryManager.add(expression, result, formattedResult);
  }

  void _clearHistory() {
    HistoryManager.clear();
  }

  void _recallHistoryEntry(HistoryEntry entry) {
    setState(() {
      _displayText = entry.formattedResult;
      _expressionText = '';
      _num1 = entry.result;
      _operand = '';
      _justEvaluated = true;
      _showHistory = false;
    });
  }

  @override
  void dispose() {
    appTheme.removeListener(_onThemeChanged);
    HistoryManager.entries.removeListener(_onHistoryChanged);
    _bgController.dispose();
    super.dispose();
  }

  // ────────────────────────────────────────────────
  // Converter helpers
  // ────────────────────────────────────────────────
  List<String> get _unitLabels {
    switch (_converterCategory) {
      case ConverterCategory.temperature:
        return ['°C', '°F', 'K'];
      case ConverterCategory.weight:
        return ['kg', 'lb', 'oz'];
      case ConverterCategory.currency:
        return ['USD', 'EUR', 'GBP', 'NGN'];
    }
  }

  String get _conversionResult {
    final val = double.tryParse(_converterInput) ?? 0;
    final from = _unitLabels[_fromUnitIndex];
    final to = _unitLabels[_toUnitIndex];
    double result = val;

    switch (_converterCategory) {
      case ConverterCategory.temperature:
        result = _convertTemperature(val, from, to);
        break;
      case ConverterCategory.weight:
        result = _convertWeight(val, from, to);
        break;
      case ConverterCategory.currency:
        result = _convertCurrency(val, from, to);
        break;
    }

    if (!result.isFinite) return 'Error';
    if (result == 0) return '0';
    final absResult = result.abs();
    if (absResult >= 1e15 || absResult < 1e-4) {
      return result
          .toStringAsExponential(6)
          .replaceAll(RegExp(r'0+e'), 'e')
          .replaceAll('.e', 'e');
    }
    return result
        .toStringAsFixed(6)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  double _convertTemperature(double val, String from, String to) {
    // Convert to Celsius first
    double celsius;
    if (from == '°C') {
      celsius = val;
    } else if (from == '°F') {
      celsius = (val - 32) * 5 / 9;
    } else {
      celsius = val - 273.15;
    }
    // Convert from Celsius to target
    if (to == '°C') return celsius;
    if (to == '°F') return celsius * 9 / 5 + 32;
    return celsius + 273.15; // K
  }

  double _convertWeight(double val, String from, String to) {
    // Convert to kg first
    double kg;
    if (from == 'kg') {
      kg = val;
    } else if (from == 'lb') {
      kg = val * 0.453592;
    } else {
      kg = val * 0.0283495;
    }
    // Convert from kg to target
    if (to == 'kg') return kg;
    if (to == 'lb') return kg / 0.453592;
    return kg / 0.0283495; // oz
  }

  double _convertCurrency(double val, String from, String to) {
    // Static rates relative to USD (Approx current rates)
    const rates = {'USD': 1.0, 'EUR': 0.92, 'GBP': 0.79, 'NGN': 1500.0};
    final usd = val / rates[from]!;
    return usd * rates[to]!;
  }

  void _converterButtonPressed(String btn) {
    setState(() {
      if (btn == 'AC') {
        _converterInput = '0';
      } else if (btn == '±') {
        _converterInput = _converterInput.startsWith('-')
            ? _converterInput.substring(1)
            : '-$_converterInput';
      } else if (btn == '⇄') {
        final temp = _fromUnitIndex;
        _fromUnitIndex = _toUnitIndex;
        _toUnitIndex = temp;
      } else if (btn == '⌫') {
        if (_converterInput.length > 1) {
          _converterInput = _converterInput.substring(
            0,
            _converterInput.length - 1,
          );
        } else {
          _converterInput = '0';
        }
        } else if (btn == '00') {
          // Double zero button
          if (_converterInput != '0') {
            _converterInput += '00';
          }
        } else {
          // Number or decimal
          if (_converterInput.replaceAll(RegExp(r'[^0-9]'), '').length >= 15 &&
              btn != '.') {
            // Cap input length.
          } else if (_converterInput == '0' && btn != '.') {
            _converterInput = btn;
          } else if (btn == '.' && _converterInput.contains('.')) {
            // ignore
          } else {
            _converterInput += btn;
          }
        }
      });
    }

  double _evaluateBinary(double a, String op, double b) {
    switch (op) {
      case '+':
        return a + b;
      case '-':
        return a - b;
      case '×':
        return a * b;
      case '÷':
        return b != 0 ? a / b : double.nan;
      case 'xʸ':
        return math.pow(a, b).toDouble();
      case 'ʸ√x':
        if (b == 0) return double.nan;
        if (a < 0) {
          final isOddIntegerRoot =
              b == b.roundToDouble() && b.toInt().isOdd;
          return isOddIntegerRoot
              ? -math.pow(-a, 1 / b).toDouble()
              : double.nan;
        }
        return math.pow(a, 1 / b).toDouble();
      case 'nPr':
        return (a == a.roundToDouble() && b == b.roundToDouble())
            ? _nPr(a.toInt(), b.toInt())
            : double.nan;
      case 'nCr':
        return (a == a.roundToDouble() && b == b.roundToDouble())
            ? _nCr(a.toInt(), b.toInt())
            : double.nan;
      case 'mod':
        return b != 0 ? a % b : double.nan;
      default:
        return b;
    }
  }

  void _showResult(double result, String expression, {bool save = true}) {
    _expressionText = expression;
    if (result.isFinite) {
      _displayText = NumberFormatter.format(result, option: _numberFormat);
      if (save) _addToHistory(expression, result);
    } else {
      _displayText = 'Error';
    }
    _operand = '';
    _waitingForOperand = false;
    _justEvaluated = true;
  }

  // ────────────────────────────────────────────────
      // Calculator button press
      // ────────────────────────────────────────────────
      void _buttonPressed(String btn) {
        setState(() {
            // ── Scientific functions (single-argument) ──
            final singleArgFunctions = [
              'sin', 'cos', 'tan', 'asin', 'acos', 'atan',
              'sinh', 'cosh', 'tanh',
              'log', 'ln', 'log2', 'log10',
              'exp', 'expm1',
              'x²', 'x³', '√', '∛',
              'x!', 'abs', 'round', 'floor', 'ceil',
              '1/x', '±', '10ˣ', '2ˣ', 'eˣ',
              'π', 'e', 'φ', 'τ',
              '%', // percentage
            ];
            if (singleArgFunctions.contains(btn)) {
              _handleScientific(btn);
              return;
            }

            // ── Two-argument functions (need second operand) ──
            final twoArgFunctions = ['xʸ', 'ʸ√x', 'nPr', 'nCr', 'mod'];
            if (twoArgFunctions.contains(btn)) {
              if (_displayText == 'Error') return;
              if (_operand.isNotEmpty && !_waitingForOperand) {
                final pending = _evaluateBinary(
                  _num1,
                  _operand,
                  NumberFormatter.parse(_displayText, _numberFormat),
                );
                if (!pending.isFinite) {
                  _showResult(pending, _expressionText, save: false);
                  return;
                }
                _num1 = pending;
              } else if (_operand.isEmpty) {
                _num1 = NumberFormatter.parse(_displayText, _numberFormat);
              }
              _operand = btn;
              _expressionText =
                  '${NumberFormatter.format(_num1, option: _numberFormat)} $btn';
              _displayText = '0';
              _waitingForOperand = true;
              _justEvaluated = false;
              return;
            }

            if (btn == 'AC') {
              _displayText = '0';
              _expressionText = '';
              _num1 = 0;
              _operand = '';
              _waitingForOperand = false;
              _justEvaluated = false;
            } else if (btn == '+' || btn == '-' || btn == '×' || btn == '÷') {
              if (_displayText == 'Error') return;
              if (_operand.isNotEmpty && !_waitingForOperand) {
                // Chaining: 2 + 3 + 4 evaluates 2 + 3 first.
                final pending = _evaluateBinary(
                  _num1,
                  _operand,
                  NumberFormatter.parse(_displayText, _numberFormat),
                );
                if (!pending.isFinite) {
                  _showResult(pending, _expressionText, save: false);
                  return;
                }
                _num1 = pending;
              } else if (_operand.isEmpty) {
                _num1 = NumberFormatter.parse(_displayText, _numberFormat);
              }
              // If waiting for an operand, this just replaces the operator.
              _operand = btn;
              _expressionText =
                  '${NumberFormatter.format(_num1, option: _numberFormat)} $btn';
              _displayText = '0';
              _waitingForOperand = true;
              _justEvaluated = false;
            } else if (btn == '=') {
              if (_operand.isEmpty || _displayText == 'Error') return;
              final num2 = NumberFormatter.parse(_displayText, _numberFormat);
              final result = _evaluateBinary(_num1, _operand, num2);
              _showResult(result, '$_expressionText $_displayText =');
            } else if (btn == '+/-') {
              if (_displayText == 'Error') return;
              _waitingForOperand = false;
              final val = NumberFormatter.parse(_displayText, _numberFormat);
              final result = val * -1;
              _displayText = NumberFormatter.format(result, option: _numberFormat);
            } else if (btn == '⌫') {
              // Backspace: delete last character of current input (handles formatted numbers)
              _displayText = _removeLastDigit(_displayText);
              _waitingForOperand = false;
              _justEvaluated = false;
            } else {
                  _waitingForOperand = false;
                  // Number or decimal - with live formatting
                  if (_justEvaluated) {
                    _displayText = btn == '.' ? '0${_numberFormat.decimalSeparator}' : btn;
                    _justEvaluated = false;
                  } else if (_displayText == '0' && btn != '.') {
                    _displayText = btn;
                  } else if (btn == '.' &&
                      _stripFormatting(_displayText).contains('.')) {
                    // ignore second decimal separator
                  } else {
                    final rawInput = _stripFormatting(_displayText);
                    final digits = rawInput.replaceAll(RegExp(r'[^0-9]'), '');
                    if (btn != '.' && digits.length >= 16) return;
                    // Canonical raw input always uses '.'; localisation
                    // happens only in _formatInputLive.
                    _displayText = _formatInputLive(rawInput + btn);
                  }
                }
      });
    }

  void _handleScientific(String fn) {
      if (_displayText == 'Error' && fn != 'AC') return;
      final val = NumberFormatter.parse(_displayText, _numberFormat);
      double result;

      // Functions that return a constant (no input needed)
      switch (fn) {
        case 'π':
          _displayText = NumberFormatter.format(math.pi, option: _numberFormat);
          _justEvaluated = true;
          _waitingForOperand = false;
          return;
        case 'e':
          _displayText = NumberFormatter.format(math.e, option: _numberFormat);
          _justEvaluated = true;
          _waitingForOperand = false;
          return;
        case 'φ': // Golden ratio
          _displayText = NumberFormatter.format((1 + math.sqrt(5)) / 2, option: _numberFormat);
          _justEvaluated = true;
          _waitingForOperand = false;
          return;
        case 'τ': // Tau = 2π
          _displayText = NumberFormatter.format(2 * math.pi, option: _numberFormat);
          _justEvaluated = true;
          _waitingForOperand = false;
          return;
      }

      // Single-argument functions
      switch (fn) {
        // Trigonometric (degrees)
        case 'sin':
          result = math.sin(val * math.pi / 180);
          break;
        case 'cos':
          result = math.cos(val * math.pi / 180);
          break;
        case 'tan':
          result = math.tan(val * math.pi / 180);
          break;
        case 'asin':
          result = val >= -1 && val <= 1 ? math.asin(val) * 180 / math.pi : double.nan;
          break;
        case 'acos':
          result = val >= -1 && val <= 1 ? math.acos(val) * 180 / math.pi : double.nan;
          break;
        case 'atan':
          result = math.atan(val) * 180 / math.pi;
          break;
        // Hyperbolic
        case 'sinh':
          result = _sinh(val);
          break;
        case 'cosh':
          result = _cosh(val);
          break;
        case 'tanh':
          result = _tanh(val);
          break;
        // Logarithmic
        case 'log': // base 10
          result = val > 0 ? math.log(val) / math.ln10 : double.nan;
          break;
        case 'ln': // natural log
          result = val > 0 ? math.log(val) : double.nan;
          break;
        case 'log2':
          result = val > 0 ? math.log(val) / math.ln2 : double.nan;
          break;
        case 'log10':
          result = val > 0 ? math.log(val) / math.ln10 : double.nan;
          break;
        // Exponential
        case 'exp':
          result = math.exp(val).toDouble();
          break;
        case 'expm1':
          result = (math.exp(val) - 1).toDouble();
          break;
        // Power & Root
        case 'x²':
          result = val * val;
          break;
        case 'x³':
          result = val * val * val;
          break;
        case '√':
          result = val >= 0 ? math.sqrt(val) : double.nan;
          break;
        case '∛':
          result = val >= 0 ? math.pow(val, 1/3).toDouble() : -math.pow(-val, 1/3).toDouble();
          break;
        // Factorial & Combinatorics
        case 'x!':
          result = val >= 0 && val == val.floorToDouble() && val <= 170
              ? _factorial(val.toInt())
              : double.nan;
          break;
        // Other
        case 'abs':
          result = val.abs();
          break;
        case 'round':
          result = val.roundToDouble();
          break;
        case 'floor':
          result = val.floorToDouble();
          break;
        case 'ceil':
          result = val.ceilToDouble();
          break;
        case '1/x':
          result = val != 0 ? 1 / val : double.infinity;
          break;
        case '±':
          result = -val;
          break;
        case '10ˣ':
          result = math.pow(10, val).toDouble();
          break;
        case '2ˣ':
          result = math.pow(2, val).toDouble();
          break;
        case 'eˣ':
          result = math.exp(val).toDouble();
          break;
        case '%':
          // 200 + 10% means 200 + 20; 200 × 10% means 200 × 0.1.
          result = (_operand == '+' || _operand == '-')
              ? _num1 * val / 100
              : val / 100;
          break;
        default:
          return; // Unknown function
      }

      if (_operand.isEmpty) _expressionText = '$fn($val)';
      _displayText = result.isFinite
          ? NumberFormatter.format(result, option: _numberFormat)
          : 'Error';
      _waitingForOperand = false;
      // Next digit starts a fresh entry instead of appending to the result;
      // an operator still uses the result as its first operand.
      _justEvaluated = _operand.isEmpty;
    }

    double _factorial(int n) {
      if (n <= 1) return 1;
      double result = 1;
      for (int i = 2; i <= n; i++) {
        result *= i;
      }
      return result;
    }

    double _nPr(int n, int r) {
      if (r > n || n < 0 || r < 0 || n > 10000) return double.nan;
      double result = 1;
      for (int i = 0; i < r; i++) {
        result *= (n - i);
        if (!result.isFinite) return result;
      }
      return result;
    }

    double _nCr(int n, int r) {
      if (r > n || n < 0 || r < 0 || n > 10000) return double.nan;
      if (r > n - r) r = n - r;
      double result = 1;
      for (int i = 1; i <= r; i++) {
        result = result * (n - r + i) / i;
        if (!result.isFinite) return result;
      }
      return result;
    }

    // Hyperbolic functions (not in dart:math)
    double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
    double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
    double _tanh(double x) {
      if (x > 20) return 1;
      if (x < -20) return -1;
      final e2x = math.exp(2 * x);
      return (e2x - 1) / (e2x + 1);
    }

  // ────────────────────────────────────────────────
        // Live number formatting helpers
        // ────────────────────────────────────────────────
  
        /// Strip all formatting (group separators, custom decimal separator) from input
        String _stripFormatting(String input) {
          var raw = input;
          if (_numberFormat.decimalSeparator != '.') {
            raw = raw.replaceAll(_numberFormat.decimalSeparator, '\u0001');
          }
          if (_numberFormat.groupSeparator.isNotEmpty) {
            raw = raw.replaceAll(_numberFormat.groupSeparator, '');
          }
          return raw.replaceAll('\u0001', '.');
        }

        /// Format input in real-time as user types (adds group separators)
        String _formatInputLive(String rawInput) {
          if (rawInput.isEmpty) return '0';
    
          // Handle negative sign
          final isNegative = rawInput.startsWith('-');
          final working = isNegative ? rawInput.substring(1) : rawInput;
    
          // Split integer and decimal parts
          final parts = working.split('.');
          String integerPart = parts[0];
          String decimalPart = parts.length > 1 ? parts[1] : '';
    
          // Add grouping separators to integer part
          if (_numberFormat.groupSeparator.isNotEmpty && integerPart.length > 3) {
            final buffer = StringBuffer();
            for (int i = 0; i < integerPart.length; i++) {
              final posFromRight = integerPart.length - i;
              if (i > 0 && posFromRight % 3 == 0) {
                buffer.write(_numberFormat.groupSeparator);
              }
              buffer.write(integerPart[i]);
            }
            integerPart = buffer.toString();
          }
    
          // Build result
          final result = StringBuffer();
          if (isNegative) result.write('-');
          result.write(integerPart);
          if (decimalPart.isNotEmpty) {
            result.write(_numberFormat.decimalSeparator);
            result.write(decimalPart);
          } else if (rawInput.endsWith('.') || rawInput.endsWith(_numberFormat.decimalSeparator)) {
            // Preserve trailing decimal separator
            result.write(_numberFormat.decimalSeparator);
          }
    
          return result.toString();
        }

        /// Remove last digit from formatted display (handles group separators)
        String _removeLastDigit(String formatted) {
          if (formatted.length <= 1) return '0';
    
          // Strip formatting, remove last char, reformat
          final raw = _stripFormatting(formatted);
          if (raw.isEmpty) return '0';
    
          final newRaw = raw.substring(0, raw.length - 1);
          if (newRaw.isEmpty || newRaw == '-') return '0';
    
          return _formatInputLive(newRaw);
        }

        // ────────────────────────────────────────────────
        // BUILD
  // ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).shortestSide < 600;
    SystemChrome.setSystemUIOverlayStyle(
      _theme.isLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    );
    return Scaffold(
      backgroundColor: _theme.scaffoldBackground,
      body: Stack(
        children: [
          // Dynamic fluid background (tinted from the chosen theme).
          // In translucent mode the wallpaper/backdrop shows instead.
          if (!_theme.translucent)
            _DynamicFluidBackground(
              controller: _bgController,
              theme: _theme,
              lowPower: isMobile,
              animate: _animateBackground,
            ),

          // Acrylic panel (fullscreen edge-to-edge or centered card)
          if (_isFullscreen)
            _buildFullscreenLayout(isMobile: isMobile)
          else
            _buildCenteredCardLayout(isMobile: isMobile),

          // --- History overlay ---
          if (_showHistory) _buildHistoryOverlay(isMobile: isMobile),
        ],
      ),
    );
  }

  Widget _buildFullscreenLayout({required bool isMobile}) {
    final panel = Container(
      // Glass panel: fill alpha is exactly the panel opacity in
      // translucent mode (0 = no fill, wallpaper only).
      color: _theme.translucent
          ? _theme.background.withValues(alpha: _theme.panelOpacity)
          : _fg.withValues(alpha: 0.08),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final contentWidth = math.min(constraints.maxWidth, 560.0);
            final availableButtonWidth = (contentWidth - 40 - 30) / 4;
            final reservedHeight = _isScientific ? 300.0 : 220.0;
            final availableButtonHeight =
                (constraints.maxHeight - reservedHeight - 48) / 5;
            final btnSize = math.max(
              36.0,
              math.min(
                70.0,
                math.min(availableButtonWidth, availableButtonHeight),
              ),
            );
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                children: [
                  // --- Mode toggle bar ---
                  _buildModeToggle(),
                  const SizedBox(height: 8),

                  // --- Animated Mode Body ---
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.03),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: _buildActiveModeView(
                        btnSize: btnSize,
                        isFullscreen: true,
                      ),
                    ),
                  ),
                ],
              ),
                ),
              ),
            );
          },
        ),
      ),
    );

    return Positioned.fill(
      child: isMobile
          ? panel
          : ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: panel,
              ),
            ),
    );
  }

  Widget _buildCenteredCardLayout({required bool isMobile}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 20.0,
            vertical: 32.0,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(36),
            child: _optionalBackdropBlur(
              isMobile: isMobile && !_theme.translucent,
              sigma: _theme.translucent ? _theme.backdropBlur : 24,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                decoration: BoxDecoration(
                  // Fill alpha is exactly the panel opacity in translucent
                  // mode; the hairline border stays at opacity 0.
                  color: _theme.translucent
                      ? _theme.background
                          .withValues(alpha: _theme.panelOpacity)
                      : _fg.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(
                    color: _fg.withValues(alpha: 0.22),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // --- Mode toggle bar ---
                    _buildModeToggle(),
                    const SizedBox(height: 12),

                    // --- Animated Mode Body ---
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.03),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: _buildActiveModeView(
                        btnSize: 68,
                        isFullscreen: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _optionalBackdropBlur({
    required bool isMobile,
    required double sigma,
    required Widget child,
  }) {
    if (isMobile) return child;
    return _mobileAwareBackdropBlur(
      context,
      sigma: sigma,
      child: child,
    );
  }

  Widget _buildActiveModeView({
    required double btnSize,
    required bool isFullscreen,
  }) {
    switch (_calcMode) {
      case CalcMode.calculator:
        return KeyedSubtree(
          key: const ValueKey(CalcMode.calculator),
          child: Column(
            mainAxisSize: isFullscreen ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (isFullscreen)
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: SingleChildScrollView(
                      reverse: true,
                      child: _buildDisplay(),
                    ),
                  ),
                )
              else
                _buildDisplay(),
              const SizedBox(height: 10),
              _buildScientificRow(),
              const SizedBox(height: 10),
              _buildGrid(buttonSize: btnSize),
            ],
          ),
        );
      case CalcMode.converter:
        return KeyedSubtree(
          key: const ValueKey(CalcMode.converter),
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _buildConverterUI(),
            ),
          ),
        );
      case CalcMode.tip:
        return KeyedSubtree(
          key: const ValueKey(CalcMode.tip),
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _buildTipUI(),
            ),
          ),
        );
      case CalcMode.bmi:
        return KeyedSubtree(
          key: const ValueKey(CalcMode.bmi),
          child: Center(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: _buildBmiUI(),
            ),
          ),
        );
    }
  }

  // ────────────────────────────────────────────────
  // Mode toggle (Calculator, Converter, Tip, BMI) with animated sliding pill
  // ────────────────────────────────────────────────
  Widget _buildModeToggle() {
    final tabConfig = [
      (CalcMode.calculator, 'Calculator', 72.5),
      (CalcMode.converter, 'Convert', 62.0),
      (CalcMode.tip, 'Tip', 35.0),
      (CalcMode.bmi, 'BMI', 30.0),
    ];

    final activeIndex = tabConfig.indexWhere((t) => t.$1 == _calcMode);
    final validIndex = activeIndex >= 0 ? activeIndex : 0;
    double leftOffset = 0;
    for (int i = 0; i < validIndex; i++) {
      leftOffset += tabConfig[i].$3;
    }
    final activeWidth = tabConfig[validIndex].$3;
    final totalTabsWidth = tabConfig.fold<double>(0, (sum, t) => sum + t.$3);
    final isLight = _theme.isLight;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          // Mode toggle pill container with animated slider
          Container(
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: _fg.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _fg.withValues(alpha: 0.12)),
            ),
            child: SizedBox(
              width: totalTabsWidth,
              height: 34,
              child: Stack(
                children: [
                  // Smooth animated sliding indicator pill
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    left: leftOffset,
                    top: 0,
                    bottom: 0,
                    width: activeWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isLight
                            ? Colors.white.withValues(alpha: 0.85)
                            : _accentColor.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(
                          color: isLight
                              ? Colors.black.withValues(alpha: 0.08)
                              : _accentColor.withValues(alpha: 0.45),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: isLight
                                ? Colors.black.withValues(alpha: 0.10)
                                : _accentColor.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 1.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Clickable tab labels
                  Row(
                    children: tabConfig.map((tab) {
                      final isSelected = _calcMode == tab.$1;
                      return SizedBox(
                        width: tab.$3,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (_calcMode != tab.$1) {
                              HapticFeedback.selectionClick();
                              setState(() => _calcMode = tab.$1);
                            }
                          },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              style: TextStyle(
                                color: isSelected
                                    ? _fg
                                    : _fg.withValues(alpha: 0.45),
                                fontSize: 12.5,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                letterSpacing: -0.2,
                              ),
                              child: Text(tab.$2),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // History and Scientific toggle buttons (only in calculator mode, animated transition)
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: _calcMode == CalcMode.calculator
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _glassIconButton(
                        icon: Icons.history_rounded,
                        label: 'History',
                        onTap: () => setState(() => _showHistory = !_showHistory),
                        isActive: _showHistory,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: _glassIconButton(
                          icon: _isScientific
                              ? Icons.unfold_less_rounded
                              : Icons.unfold_more_rounded,
                          onTap: () => setState(() => _isScientific = !_isScientific),
                          isActive: _isScientific,
                          label: _isScientific
                              ? 'Hide scientific functions'
                              : 'Show scientific functions',
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),

          // Settings button
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _glassIconButton(
              icon: Icons.settings_rounded,
              label: 'Settings',
              onTap: _showSettings,
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassIconButton({
    required IconData icon,
    required VoidCallback onTap,
    bool isActive = false,
    String? label,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: isActive
              ? _fg.withValues(alpha: 0.22)
              : _fg.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _fg.withValues(alpha: isActive ? 0.3 : 0.12),
          ),
        ),
        child: Icon(icon, color: _fg.withValues(alpha: 0.7), size: 20),
      ),
      ),
    );
  }

  // ────────────────────────────────────────────────
  // Display
  // ────────────────────────────────────────────────
  Widget _buildDisplay() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_expressionText.isNotEmpty)
            Text(
              _expressionText,
              style: TextStyle(
                fontSize: _isFullscreen ? 20 : 16,
                color: _fg.withValues(alpha: 0.55),
                fontWeight: FontWeight.w300,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              _displayText,
              style: TextStyle(
                fontSize: _isFullscreen ? 64 : 52,
                fontWeight: FontWeight.w300,
                color: _fg,
                letterSpacing: -1,
              ),
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  // ────────────────────────────────────────────────
  // History overlay
  // ────────────────────────────────────────────────
  // History overlay
  // ────────────────────────────────────────────────
  Widget _buildHistoryOverlay({required bool isMobile}) {
    final isLight = _theme.isLight;
    final isOled = _theme.isOled;

    return GestureDetector(
      onTap: () => setState(() => _showHistory = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        color: isLight
            ? Colors.black.withValues(alpha: 0.25)
            : Colors.black.withValues(alpha: 0.55),
        child: _optionalBackdropBlur(
          isMobile: isMobile,
          sigma: 16,
          child: Center(
            child: GestureDetector(
              onTap: () {}, // Prevent taps inside modal from closing
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: _optionalBackdropBlur(
                    isMobile: isMobile,
                    sigma: 32,
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: 440,
                        maxHeight: MediaQuery.of(context).size.height * 0.78,
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                      decoration: BoxDecoration(
                        // Acrylic glass fill interacting with color mode
                        color: Color.alphaBlend(
                          _accentColor.withValues(alpha: isLight ? 0.04 : 0.08),
                          Color.alphaBlend(
                            _fg.withValues(alpha: isLight ? 0.06 : 0.12),
                            _theme.background,
                          ),
                        ).withValues(alpha: isOled ? 0.94 : (isLight ? 0.88 : 0.90)),
                        borderRadius: BorderRadius.circular(32),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isLight
                              ? [
                                  Colors.white.withValues(alpha: 0.65),
                                  Colors.white.withValues(alpha: 0.35),
                                  Color.alphaBlend(
                                    _accentColor.withValues(alpha: 0.05),
                                    Colors.white.withValues(alpha: 0.20),
                                  ),
                                ]
                              : [
                                  Colors.white.withValues(alpha: 0.12),
                                  Colors.white.withValues(alpha: 0.04),
                                  Color.alphaBlend(
                                    _accentColor.withValues(alpha: 0.08),
                                    Colors.black.withValues(alpha: 0.20),
                                  ),
                                ],
                        ),
                        border: Border.all(
                          color: isLight
                              ? Colors.white.withValues(alpha: 0.80)
                              : Color.alphaBlend(
                                  _accentColor.withValues(alpha: 0.35),
                                  Colors.white.withValues(alpha: 0.18),
                                ),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: _accentColor.withValues(alpha: isLight ? 0.12 : 0.22),
                            blurRadius: 36,
                            offset: const Offset(0, 10),
                            spreadRadius: -2,
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isLight ? 0.14 : 0.50),
                            blurRadius: 28,
                            offset: const Offset(0, 8),
                            spreadRadius: -4,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Header with acrylic badge and buttons from special mathematical function section
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _accentColor.withValues(alpha: isLight ? 0.14 : 0.22),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _accentColor.withValues(alpha: isLight ? 0.25 : 0.35),
                                    width: 1.0,
                                  ),
                                ),
                                child: Icon(
                                  Icons.history_rounded,
                                  color: _accentColor,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'History',
                                style: TextStyle(
                                  color: _fg,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.4,
                                ),
                              ),
                              if (_history.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _fg.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${_history.length}',
                                    style: TextStyle(
                                      color: _fg.withValues(alpha: 0.6),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                              const Spacer(),

                              // Clear All button in special mathematical function capsule button design
                              if (_history.isNotEmpty) ...[
                                _StadiumCapsuleButton(
                                  height: 36,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  isDark: !isLight,
                                  textColor: _fg,
                                  accentColor: _accentColor,
                                  backgroundColor: _theme.background,
                                  onTap: () {
                                    HapticFeedback.mediumImpact();
                                    _clearHistory();
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_sweep_rounded,
                                        size: 15,
                                        color: isLight ? const Color(0xFF18181A) : const Color(0xFFF2F2F7),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Clear All',
                                        style: TextStyle(
                                          color: isLight ? const Color(0xFF18181A) : const Color(0xFFF2F2F7),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],

                              // Close button in special mathematical function capsule button design
                              _StadiumCapsuleButton(
                                height: 36,
                                width: 36,
                                padding: EdgeInsets.zero,
                                isDark: !isLight,
                                textColor: _fg,
                                accentColor: _accentColor,
                                backgroundColor: _theme.background,
                                onTap: () => setState(() => _showHistory = false),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: isLight ? const Color(0xFF18181A) : const Color(0xFFF2F2F7),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Empty state or history list
                          if (_history.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 36),
                              child: Column(
                                children: [
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: _accentColor.withValues(alpha: isLight ? 0.12 : 0.18),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: _accentColor.withValues(alpha: isLight ? 0.25 : 0.35),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.history_rounded,
                                      size: 32,
                                      color: _accentColor,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'No calculations yet',
                                    style: TextStyle(
                                      color: _fg.withValues(alpha: 0.8),
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Your calculations will appear here',
                                    style: TextStyle(
                                      color: _fg.withValues(alpha: 0.4),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  _StadiumCapsuleButton(
                                    height: 38,
                                    borderRadius: 19,
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                                    isDark: !isLight,
                                    textColor: _fg,
                                    accentColor: _accentColor,
                                    backgroundColor: _theme.background,
                                    onTap: () => setState(() => _showHistory = false),
                                    label: 'Start Calculating',
                                  ),
                                ],
                              ),
                            )
                          else
                            Flexible(
                              child: ListView.separated(
                                shrinkWrap: true,
                                physics: const BouncingScrollPhysics(),
                                itemCount: _history.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (context, i) {
                                  final reverseIdx = _history.length - 1 - i;
                                  final entry = _history[reverseIdx];
                                  final opacity = 1.0 - (i * 0.45 / _history.length);
                                  return _HistoryEntryTile(
                                    entry: entry,
                                    opacity: opacity.clamp(0.35, 1.0),
                                    fg: _fg,
                                    accentColor: _accentColor,
                                    theme: _theme,
                                    onTap: () => _recallHistoryEntry(entry),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────
  // Scientific row
  // ────────────────────────────────────────────────
  Widget _buildScientificRow() {
    // Extended list of scientific functions - ordered to match scientific layout
    final List<String> scientificFunctions = [
      // Hyperbolic & Logarithmic (first, matching screenshot)
      'sinh', 'cosh', 'tanh',
      'log', 'ln', 'log2', 'log10',
      'exp', 'expm1',
      'x²', 'x³',
      // Trigonometric
      'sin', 'cos', 'tan',
      'asin', 'acos', 'atan',
      // Power & Root
      'xʸ', '√', '∛', 'ʸ√x',
      // Constants
      'π', 'e', 'φ', 'τ',
      // Factorial & Combinatorics
      'x!', 'nPr', 'nCr',
      // Other
      'abs', 'mod', '10ˣ', '2ˣ', 'eˣ',
      'round', 'floor', 'ceil',
      '1/x', '%', '±',
    ];

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: _isScientific
          ? Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top separator line matching user screenshot
                  Container(
                    height: 1,
                    margin: const EdgeInsets.only(bottom: 10),
                    color: _fg.withValues(alpha: 0.18),
                  ),
                  SizedBox(
                    height: 52,
                    child: Stack(
                      children: [
                        // Main scrollable capsule list
                        ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: scientificFunctions.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final label = scientificFunctions[index];
                            return _ScientificCapsuleButton(
                              label: label,
                              onTap: () => _buttonPressed(label),
                              isDark: !_theme.isLight,
                              textColor: _fg,
                              accentColor: _accentColor,
                            );
                          },
                        ),
                        // Left fade gradient
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: 32,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    _theme.translucent
                                        ? Colors.transparent
                                        : _theme.background,
                                    _theme.background.withValues(alpha: 0),
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Right fade gradient
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: 32,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    _theme.background.withValues(alpha: 0),
                                    _theme.translucent
                                        ? Colors.transparent
                                        : _theme.background,
                                  ],
                                  stops: const [0.0, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  // ────────────────────────────────────────────────
                      // Settings
  // ────────────────────────────────────────────────
  void _showSettings() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.25),
      builder: (context) => _SettingsSheet(
        currentFormat: _numberFormat,
        isFullscreen: _isFullscreen,
        onFormatChanged: (format) async {
          final oldFormat = _numberFormat;
          setState(() {
            // Reformat display using the OLD format to parse, NEW to print
            if (_displayText != '0') {
              final val = NumberFormatter.parse(_displayText, oldFormat);
              _displayText = NumberFormatter.format(val, option: format);
            }
            _numberFormat = format;
          });
          await _saveNumberFormat(format);
        },
        onFullscreenChanged: (fullscreen) async {
          setState(() => _isFullscreen = fullscreen);
          _applyFullscreen(fullscreen);
          await _saveFullscreen(fullscreen);
        },
      ),
    );
                      }

                      // ────────────────────────────────────────────────
                        // Calculator grid
                        // ────────────────────────────────────────────────
  Widget _buildGrid({double buttonSize = 68}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildRow([
          _btnData('AC', type: BtnType.clear),
          _btnData('√', type: BtnType.function),
          _btnData('%', type: BtnType.function),
          _btnData('÷', type: BtnType.operator),
        ], buttonSize: buttonSize),
        const SizedBox(height: 12),
        _buildRow([
          _btnData('×', type: BtnType.operator),
          _btnData('1'),
          _btnData('2'),
          _btnData('3'),
        ], buttonSize: buttonSize),
        const SizedBox(height: 12),
        _buildRow([
          _btnData('-', type: BtnType.operator),
          _btnData('4'),
          _btnData('5'),
          _btnData('6'),
        ], buttonSize: buttonSize),
        const SizedBox(height: 12),
        _buildRow([
          _btnData('+', type: BtnType.operator),
          _btnData('7'),
          _btnData('8'),
          _btnData('9'),
        ], buttonSize: buttonSize),
        const SizedBox(height: 12),

        // Bottom row: 0 | . | ⌫ | = (4 equal columns, aligned with grid above)
        _buildRow([
                  _btnData('.'),
                  _btnData('0'),
          _btnData('⌫', type: BtnType.function),
          _btnData('=', type: BtnType.equals),
        ], buttonSize: buttonSize),
      ],
    );
  }

  _ButtonData _btnData(String label, {BtnType type = BtnType.number}) =>
      _ButtonData(label: label, type: type);

  Widget _buildRow(List<_ButtonData> buttons, {double buttonSize = 68}) {
    return Row(
      children: buttons.asMap().entries.map((e) {
        final idx = e.key;
        final btn = e.value;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: idx == 0 ? 0 : 10),
            child: _GlassButton(
              text: btn.label,
              type: btn.type,
              onTap: () => _buttonPressed(btn.label),
              size: buttonSize,
              accentColor: _accentColor,
            ),
          ),
        );
      }).toList(),
    );
  }

  // ────────────────────────────────────────────────
  // Converter UI
  // ────────────────────────────────────────────────
  Widget _buildConverterUI() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Category tabs
        _buildCategoryTabs(),
        const SizedBox(height: 16),

        // From / To displays
        _buildConverterDisplay(
          label: _unitLabels[_fromUnitIndex],
          value: _converterInput,
          isInput: true,
          onUnitTap: () {
            setState(() {
              _fromUnitIndex = (_fromUnitIndex + 1) % _unitLabels.length;
              if (_fromUnitIndex == _toUnitIndex) {
                _fromUnitIndex = (_fromUnitIndex + 1) % _unitLabels.length;
              }
            });
          },
        ),
        const SizedBox(height: 8),

        // Swap button
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            _converterButtonPressed('⇄');
          },
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _fg.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _fg.withValues(alpha: 0.18)),
            ),
            child: Icon(Icons.swap_vert, color: _fg.withValues(alpha: 0.7), size: 20),
          ),
        ),
        const SizedBox(height: 8),

        _buildConverterDisplay(
          label: _unitLabels[_toUnitIndex],
          value: _conversionResult,
          isInput: false,
          onUnitTap: () {
            setState(() {
              _toUnitIndex = (_toUnitIndex + 1) % _unitLabels.length;
              if (_toUnitIndex == _fromUnitIndex) {
                _toUnitIndex = (_toUnitIndex + 1) % _unitLabels.length;
              }
            });
          },
        ),
        const SizedBox(height: 18),
        Divider(color: _fg.withValues(alpha: 0.24), thickness: 1),
        const SizedBox(height: 12),

        // Converter keypad
        _buildConverterKeypad(),
      ],
    );
  }

  Widget _buildCategoryTabs() {
    final categories = [
      (ConverterCategory.temperature, '°C', Icons.thermostat_rounded),
      (ConverterCategory.weight, 'kg', Icons.fitness_center_rounded),
      (ConverterCategory.currency, '\$', Icons.attach_money_rounded),
    ];
    return Row(
      children: categories.asMap().entries.map((e) {
        final idx = e.key;
        final cat = e.value;
        final isActive = _converterCategory == cat.$1;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: idx == 0 ? 0 : 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _converterCategory = cat.$1;
                  _converterInput = '0';
                  _fromUnitIndex = 0;
                  _toUnitIndex = 1;
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 44,
                decoration: BoxDecoration(
                  color: isActive
                      ? _fg.withValues(alpha: 0.20)
                      : _fg.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _fg.withValues(
                      alpha: isActive ? 0.25 : 0.10,
                    ),
                  ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 8,
                            offset: const Offset(2, 4),
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(cat.$3, color: _fg.withValues(alpha: 0.7), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      cat.$2,
                      style: TextStyle(
                        color: isActive
                            ? _fg
                            : _fg.withValues(alpha: 0.5),
                        fontSize: 13,
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildConverterDisplay({
    required String label,
    required String value,
    required bool isInput,
    required VoidCallback onUnitTap,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _fg.withValues(alpha: isInput ? 0.10 : 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _fg.withValues(alpha: isInput ? 0.20 : 0.12),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              onUnitTap();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _fg.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: _fg.withValues(alpha: 0.7),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _fg.withValues(alpha: 0.5),
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: isInput
                    ? _fg
                    : _fg.withValues(alpha: 0.7),
                fontSize: 28,
                fontWeight: FontWeight.w300,
                letterSpacing: -0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConverterKeypad() {
      final rows = [
        ['7', '8', '9', '⌫'],
        ['4', '5', '6', 'AC'],
        ['1', '2', '3', '.'],
        ['0', '00', '±', '⌫'],
      ];

      return Column(
        children: rows.asMap().entries.map((rowEntry) {
          final rowIdx = rowEntry.key;
          final row = rowEntry.value;
          return Padding(
            padding: EdgeInsets.only(top: rowIdx > 0 ? 12 : 0),
            child: Row(
              children: row.asMap().entries.map((e) {
                final idx = e.key;
                final btn = e.value;
                BtnType type = BtnType.number;
                if (btn == '⌫' || btn == '±') type = BtnType.function;
                if (btn == 'AC') type = BtnType.clear;
                if (btn == '00') type = BtnType.number;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: idx == 0 ? 0 : 10),
                    child: _GlassButton(
                      text: btn,
                      type: type,
                      onTap: () => _converterButtonPressed(btn),
                      size: 56,
                      accentColor: _accentColor,
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        }).toList(),
      );
    }

  // ────────────────────────────────────────────────
  // Tip Calculator UI
  // ────────────────────────────────────────────────
  Widget _buildTipUI() {
    final tipPresets = [10.0, 15.0, 18.0, 20.0, 25.0];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero Summary Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _fg.withValues(alpha: 0.16)),
          ),
          child: Column(
            children: [
              Text(
                'Per Person Total',
                style: TextStyle(
                  color: _fg.withValues(alpha: 0.6),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '\$${_tipPerPersonTotal.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: _accentColor,
                    fontSize: 42,
                    fontWeight: FontWeight.w300,
                    letterSpacing: -1,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Bill: \$${_tipBillAmount.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: _fg.withValues(alpha: 0.5),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '•  Tip: \$${_tipTotalTip.toStringAsFixed(2)} (${_tipPercent.toInt()}%)',
                    style: TextStyle(
                      color: _fg.withValues(alpha: 0.5),
                      fontSize: 12,
                    ),
                  ),
                  if (_tipSplitPeople > 1)
                    Text(
                      '•  Tip/person: \$${_tipPerPersonTip.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: _accentColor.withValues(alpha: 0.8),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Split People Row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _fg.withValues(alpha: 0.12)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.group_rounded,
                color: _fg.withValues(alpha: 0.7),
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Split Bill',
                style: TextStyle(
                  color: _fg.withValues(alpha: 0.7),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              _glassCircleButton(
                icon: Icons.remove,
                onTap: () {
                  if (_tipSplitPeople > 1) {
                    HapticFeedback.lightImpact();
                    setState(() => _tipSplitPeople--);
                  }
                },
                enabled: _tipSplitPeople > 1,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  '$_tipSplitPeople ${_tipSplitPeople == 1 ? 'person' : 'people'}',
                  style: TextStyle(
                    color: _fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _glassCircleButton(
                icon: Icons.add,
                onTap: () {
                  if (_tipSplitPeople < 50) {
                    HapticFeedback.lightImpact();
                    setState(() => _tipSplitPeople++);
                  }
                },
                enabled: _tipSplitPeople < 50,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Tip Percentage Pills
        Row(
          children: tipPresets.map((pct) {
            final isSelected = (_tipPercent - pct).abs() < 0.5;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _tipPercent = pct);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _accentColor.withValues(alpha: 0.3)
                          : _fg.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? _accentColor
                            : _fg.withValues(alpha: 0.12),
                        width: isSelected ? 1.4 : 1.0,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '${pct.toInt()}%',
                        style: TextStyle(
                          color: isSelected ? _fg : _fg.withValues(alpha: 0.6),
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),

        // Custom Tip Slider
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            activeTrackColor: _accentColor,
            inactiveTrackColor: _fg.withValues(alpha: 0.15),
            thumbColor: _accentColor,
            overlayColor: _accentColor.withValues(alpha: 0.2),
          ),
          child: Slider(
            value: _tipPercent.clamp(0.0, 50.0),
            min: 0,
            max: 50,
            onChanged: (val) {
              setState(() => _tipPercent = val.roundToDouble());
            },
          ),
        ),
        const SizedBox(height: 4),

        // Bill Input Display
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _fg.withValues(alpha: 0.12)),
          ),
          child: Row(
            children: [
              Text(
                'Bill Amount:',
                style: TextStyle(
                  color: _fg.withValues(alpha: 0.5),
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                '\$ $_tipBillInput',
                style: TextStyle(
                  color: _fg,
                  fontSize: 22,
                  fontWeight: FontWeight.w300,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Tip Keypad (Compact 4x3)
        _buildTipKeypad(),
      ],
    );
  }

  Widget _buildTipKeypad() {
    final rows = [
      ['7', '8', '9', '⌫'],
      ['4', '5', '6', 'AC'],
      ['1', '2', '3', '.'],
      ['0', '10', '20', '50'],
    ];

    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: row.map((btn) {
              final isQuickAdd = btn == '10' || btn == '20' || btn == '50';
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _GlassButton(
                    text: isQuickAdd ? '+\$$btn' : btn,
                    type: btn == 'AC'
                        ? BtnType.clear
                        : (btn == '⌫' ? BtnType.function : BtnType.number),
                    onTap: () {
                      if (isQuickAdd) {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _tipBillAmount += double.parse(btn);
                          _tipBillInput = _tipBillAmount % 1 == 0
                              ? _tipBillAmount.toInt().toString()
                              : _tipBillAmount.toStringAsFixed(2);
                        });
                      } else {
                        _tipButtonPressed(btn);
                      }
                    },
                    size: 46,
                    accentColor: _accentColor,
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  Widget _glassCircleButton({
    required IconData icon,
    required VoidCallback onTap,
    bool enabled = true,
  }) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: enabled ? 1.0 : 0.35,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: _fg.withValues(alpha: 0.18)),
          ),
          child: Icon(icon, color: _fg.withValues(alpha: 0.8), size: 16),
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────
  // BMI Calculator UI
  // ────────────────────────────────────────────────
  Widget _buildBmiUI() {
    final score = _bmiScore;
    final catColor = _bmiCategoryColor;
    final catName = _bmiCategory;

    // Healthy weight range calculation
    final hInM = _bmiIsMetric ? _bmiHeight / 100 : (_bmiHeight * 2.54) / 100;
    final minKg = 18.5 * hInM * hInM;
    final maxKg = 24.9 * hInM * hInM;
    final minDisplay = _bmiIsMetric ? minKg : minKg * 2.20462;
    final maxDisplay = _bmiIsMetric ? maxKg : maxKg * 2.20462;
    final unitStr = _bmiIsMetric ? 'kg' : 'lbs';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Unit toggle (Metric vs Imperial)
        Container(
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _fg.withValues(alpha: 0.14)),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (!_bmiIsMetric) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _bmiIsMetric = true;
                        _bmiHeight = (_bmiHeight * 2.54).clamp(100.0, 230.0);
                        _bmiWeight = (_bmiWeight / 2.20462).clamp(30.0, 180.0);
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      color: _bmiIsMetric
                          ? _fg.withValues(alpha: 0.18)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Center(
                      child: Text(
                        'Metric (cm / kg)',
                        style: TextStyle(
                          color: _bmiIsMetric ? _fg : _fg.withValues(alpha: 0.5),
                          fontSize: 12,
                          fontWeight: _bmiIsMetric ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (_bmiIsMetric) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _bmiIsMetric = false;
                        _bmiHeight = (_bmiHeight / 2.54).clamp(40.0, 90.0);
                        _bmiWeight = (_bmiWeight * 2.20462).clamp(66.0, 400.0);
                      });
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      color: !_bmiIsMetric
                          ? _fg.withValues(alpha: 0.18)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Center(
                      child: Text(
                        'Imperial (ft, in / lbs)',
                        style: TextStyle(
                          color: !_bmiIsMetric ? _fg : _fg.withValues(alpha: 0.5),
                          fontSize: 12,
                          fontWeight: !_bmiIsMetric ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Hero BMI Score Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _fg.withValues(alpha: 0.16)),
          ),
          child: Column(
            children: [
              Text(
                'Body Mass Index (BMI)',
                style: TextStyle(
                  color: _fg.withValues(alpha: 0.6),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    score > 0 ? score.toStringAsFixed(1) : '--',
                    style: TextStyle(
                      color: _fg,
                      fontSize: 48,
                      fontWeight: FontWeight.w300,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Category Pill Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: catColor.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      catName,
                      style: TextStyle(
                        color: catColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // BMI Spectrum Bar with indicator needle
              LayoutBuilder(
                builder: (context, constraints) {
                  final barWidth = constraints.maxWidth;
                  final norm = ((score - 15) / (40 - 15)).clamp(0.0, 1.0);
                  final pinLeft = (barWidth * norm - 7).clamp(0.0, barWidth - 14);

                  return Column(
                    children: [
                      Container(
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF0A84FF), // Underweight (<18.5)
                              Color(0xFF34C759), // Normal (18.5 - 25)
                              Color(0xFFFF9500), // Overweight (25 - 30)
                              Color(0xFFFF453A), // Obese (>30)
                            ],
                            stops: [0.15, 0.40, 0.65, 0.95],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      SizedBox(
                        height: 12,
                        child: Stack(
                          children: [
                            Positioned(
                              left: pinLeft,
                              child: Icon(
                                Icons.arrow_drop_up_rounded,
                                size: 16,
                                color: catColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 2),

              // Healthy Range Note
              Text(
                'Healthy weight range: ${minDisplay.toStringAsFixed(1)} - ${maxDisplay.toStringAsFixed(1)} $unitStr',
                style: TextStyle(
                  color: _fg.withValues(alpha: 0.5),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Height Stepper & Slider Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _fg.withValues(alpha: 0.12)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.height_rounded, color: _fg.withValues(alpha: 0.7), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Height',
                    style: TextStyle(
                      color: _fg.withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  _glassCircleButton(
                    icon: Icons.remove,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _bmiHeight = (_bmiHeight - 1).clamp(_bmiIsMetric ? 100.0 : 40.0, _bmiIsMetric ? 230.0 : 90.0);
                      });
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      _bmiIsMetric
                          ? '${_bmiHeight.toInt()} cm'
                          : '${_bmiHeight ~/ 12} ft ${(_bmiHeight.toInt() % 12)} in',
                      style: TextStyle(
                        color: _fg,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _glassCircleButton(
                    icon: Icons.add,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _bmiHeight = (_bmiHeight + 1).clamp(_bmiIsMetric ? 100.0 : 40.0, _bmiIsMetric ? 230.0 : 90.0);
                      });
                    },
                  ),
                ],
              ),
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  activeTrackColor: _accentColor,
                  inactiveTrackColor: _fg.withValues(alpha: 0.15),
                  thumbColor: _accentColor,
                ),
                child: Slider(
                  value: _bmiHeight.clamp(_bmiIsMetric ? 100.0 : 40.0, _bmiIsMetric ? 230.0 : 90.0),
                  min: _bmiIsMetric ? 100.0 : 40.0,
                  max: _bmiIsMetric ? 230.0 : 90.0,
                  onChanged: (val) => setState(() => _bmiHeight = val),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Weight Stepper & Slider Card
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _fg.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _fg.withValues(alpha: 0.12)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.fitness_center_rounded, color: _fg.withValues(alpha: 0.7), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Weight',
                    style: TextStyle(
                      color: _fg.withValues(alpha: 0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  _glassCircleButton(
                    icon: Icons.remove,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _bmiWeight = (_bmiWeight - 0.5).clamp(_bmiIsMetric ? 30.0 : 66.0, _bmiIsMetric ? 180.0 : 400.0);
                      });
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '${_bmiWeight.toStringAsFixed(1)} $unitStr',
                      style: TextStyle(
                        color: _fg,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _glassCircleButton(
                    icon: Icons.add,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      setState(() {
                        _bmiWeight = (_bmiWeight + 0.5).clamp(_bmiIsMetric ? 30.0 : 66.0, _bmiIsMetric ? 180.0 : 400.0);
                      });
                    },
                  ),
                ],
              ),
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  activeTrackColor: _accentColor,
                  inactiveTrackColor: _fg.withValues(alpha: 0.15),
                  thumbColor: _accentColor,
                ),
                child: Slider(
                  value: _bmiWeight.clamp(_bmiIsMetric ? 30.0 : 66.0, _bmiIsMetric ? 180.0 : 400.0),
                  min: _bmiIsMetric ? 30.0 : 66.0,
                  max: _bmiIsMetric ? 180.0 : 400.0,
                  onChanged: (val) => setState(() => _bmiWeight = val),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ────────────────────────────────────────────────
// Scientific Capsule Button (Stadium Pill with Neumorphic Depth)
// ────────────────────────────────────────────────
class _ScientificCapsuleButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final bool isDark;
  final Color textColor;
  final Color accentColor;

  const _ScientificCapsuleButton({
    required this.label,
    required this.onTap,
    required this.isDark,
    required this.textColor,
    required this.accentColor,
  });

  @override
  State<_ScientificCapsuleButton> createState() =>
      _ScientificCapsuleButtonState();
}

class _ScientificCapsuleButtonState extends State<_ScientificCapsuleButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isLight = !widget.isDark;
    // Dynamic width matching user screenshot: narrow for 2-chars, standard for 3-4, wider for 5+
    final width = widget.label.length <= 2
        ? 42.0
        : widget.label.length <= 4
            ? 52.0
            : 68.0;

    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: width,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Vertical stadium pill shape matching screenshot
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isLight
                  ? [
                      _isPressed
                          ? const Color(0xFFD4D4D6)
                          : const Color(0xFFE8E8EA),
                      _isPressed
                          ? const Color(0xFFC0C0C4)
                          : const Color(0xFFCECED2),
                      _isPressed
                          ? const Color(0xFFA5A5A9)
                          : const Color(0xFFB5B5BA),
                    ]
                  : [
                      _isPressed
                          ? const Color(0xFF2C2C2E)
                          : const Color(0xFF3C3C40),
                      _isPressed
                          ? const Color(0xFF222224)
                          : const Color(0xFF2D2D30),
                      _isPressed
                          ? const Color(0xFF161618)
                          : const Color(0xFF202022),
                    ],
            ),
            border: Border.all(
              color: isLight
                  ? Colors.white.withValues(alpha: 0.65)
                  : Colors.white.withValues(alpha: 0.14),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: isLight
                    ? Colors.black.withValues(alpha: _isPressed ? 0.08 : 0.16)
                    : Colors.black.withValues(alpha: _isPressed ? 0.25 : 0.45),
                blurRadius: _isPressed ? 2 : 4,
                offset: Offset(0, _isPressed ? 1 : 2.5),
              ),
            ],
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: isLight
                  ? const Color(0xFF18181A)
                  : const Color(0xFFF2F2F7),
              fontSize: widget.label.length >= 5 ? 12 : 13.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.2,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
          ),
        ),
      ),
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Button types
// ────────────────────────────────────────────────
enum BtnType { number, operator, function, clear, equals }

class _ButtonData {
  final String label;
  final BtnType type;
  const _ButtonData({required this.label, required this.type});
}

// ────────────────────────────────────────────────
// Glass Button with neumorphic depth + haptic
// ────────────────────────────────────────────────
class _GlassButton extends StatefulWidget {
  final String text;
  final BtnType type;
  final VoidCallback onTap;
  final double size;
  final Color accentColor;

  const _GlassButton({
    required this.text,
    required this.type,
    required this.onTap,
    required this.size,
    required this.accentColor,
  });

  @override
  State<_GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<_GlassButton> {
  bool _pressed = false;

  Color get _fg => appTheme.value.foreground;
  bool get _light => appTheme.value.isLight;

  Color get _fillColor {
    switch (widget.type) {
      case BtnType.equals:
        return widget.accentColor.withValues(alpha: 0.9);
      case BtnType.operator:
        return _fg.withValues(alpha: _light ? 0.10 : 0.14);
      case BtnType.function:
        return _fg.withValues(alpha: _light ? 0.06 : 0.08);
      case BtnType.clear:
        return _fg.withValues(alpha: _light ? 0.08 : 0.10);
      case BtnType.number:
        return _light
            ? Colors.white.withValues(alpha: 0.55)
            : _fg.withValues(alpha: 0.05);
    }
  }

  Color get _textColor {
    if (widget.type == BtnType.equals) {
      return widget.accentColor.computeLuminance() > 0.45
          ? Colors.black
          : Colors.white;
    }
    if (widget.type == BtnType.operator) return widget.accentColor;
    return _fg.withValues(alpha: 0.88);
  }

  List<BoxShadow> _shadows({required bool compact}) {
    if (compact) {
      if (_pressed) {
        return [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ];
      }
      if (widget.type == BtnType.equals) {
        return [
          BoxShadow(
            color: widget.accentColor.withValues(alpha: 0.32),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ];
      }
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: _light ? 0.12 : 0.20),
          blurRadius: 5,
          offset: const Offset(0, 2),
        ),
      ];
    }

    if (_pressed) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.25),
          blurRadius: 4,
          offset: const Offset(1, 1),
        ),
      ];
    }
    if (widget.type == BtnType.equals) {
      return [
        BoxShadow(
          color: widget.accentColor.withValues(alpha: 0.5),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.30),
          blurRadius: 10,
          offset: const Offset(3, 6),
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.15),
          blurRadius: 6,
          offset: const Offset(-2, -3),
        ),
      ];
    }
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.28),
        blurRadius: 12,
        offset: const Offset(4, 6),
      ),
      BoxShadow(
        color: Colors.white.withValues(alpha: 0.18),
        blurRadius: 8,
        offset: const Offset(-3, -4),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.size / 2);
    final compact = MediaQuery.sizeOf(context).shortestSide < 600;

    return Semantics(
      button: true,
      label: widget.text,
      child: GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
        // ── Haptic Feedback ──
        if (widget.type == BtnType.equals) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.lightImpact();
        }
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        height: widget.size,
        decoration: BoxDecoration(
          color: _fillColor,
          borderRadius: radius,
          border: Border.all(
            color: _light
                ? Colors.black.withValues(alpha: _pressed ? 0.04 : 0.08)
                : Colors.white.withValues(alpha: _pressed ? 0.08 : 0.20),
            width: 1,
          ),
          boxShadow: _shadows(compact: compact),
        ),
        child: Center(
          child: Text(
            widget.text,
            style: TextStyle(
              fontSize: widget.type == BtnType.equals ? 26 : 22,
              fontWeight:
                  widget.type == BtnType.equals ||
                      widget.type == BtnType.operator
                  ? FontWeight.w500
                  : FontWeight.w400,
              color: _textColor,
            ),
          ),
        ),
      ),
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Settings Sheet
// ────────────────────────────────────────────────

/// A ready-made accent + background combination.
class _ThemePreset {
  final String name;
  final Color background;
  final Color accent;
  final bool isDefault;
  const _ThemePreset(this.name, this.background, this.accent,
      {this.isDefault = false});
}

const List<_ThemePreset> _themePresets = [
  _ThemePreset('OLED Black', Color(0xFF000000), Color(0xFFFFFFFF),
      isDefault: true),
  _ThemePreset('White', Color(0xFFFFFFFF), Color(0xFF000000), isDefault: true),
  _ThemePreset('Midnight', Color(0xFF0B1026), Color(0xFF74B9FF)),
  _ThemePreset('Royal', Color(0xFF1A0B2E), Color(0xFFB388FF)),
  _ThemePreset('Crimson', Color(0xFF2A0508), Color(0xFFFF6B6B)),
  _ThemePreset('Forest', Color(0xFF06201A), Color(0xFF00D4AA)),
  _ThemePreset('Sunset', Color(0xFF2B1206), Color(0xFFF5A623)),
  _ThemePreset('Paper', Color(0xFFF4EFE6), Color(0xFFE17055)),
];

const List<Color> _accentSwatches = [
  Color(0xFFFFFFFF), // White (default)
  Color(0xFF000000), // Black
  Color(0xFFF5A623), // Orange
  Color(0xFF00D4AA), // Teal
  Color(0xFF6C5CE7), // Purple
  Color(0xFFE84393), // Pink
  Color(0xFF00CEC9), // Cyan
  Color(0xFFFF6B6B), // Red
  Color(0xFFFFD93D), // Yellow
  Color(0xFF74B9FF), // Blue
];

const List<Color> _backgroundSwatches = [
  Color(0xFF000000), // OLED Black (default)
  Color(0xFFFFFFFF), // White
  Color(0xFF121212), // Graphite
  Color(0xFF1A1A2E), // Dark Navy
  Color(0xFF16213E), // Midnight Blue
  Color(0xFF1A0B2E), // Deep Purple
  Color(0xFF2A0508), // Dark Red
  Color(0xFF06201A), // Forest
  Color(0xFF2D3436), // Slate
  Color(0xFFF4EFE6), // Paper
];

bool _sameColor(Color a, Color b) => a.toARGB32() == b.toARGB32();

class _SettingsSheet extends StatefulWidget {
  final NumberFormatOption currentFormat;
  final bool isFullscreen;
  final ValueChanged<NumberFormatOption> onFormatChanged;
  final ValueChanged<bool> onFullscreenChanged;

  const _SettingsSheet({
    required this.currentFormat,
    required this.isFullscreen,
    required this.onFormatChanged,
    required this.onFullscreenChanged,
  });

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late NumberFormatOption _format = widget.currentFormat;
  late bool _fullscreen = widget.isFullscreen;

  Future<void> _openCustomPicker({required bool forAccent}) async {
    final t = appTheme.value;
    final picked = await showDialog<Color>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.4),
      builder: (_) => _ColorPickerDialog(
        initial: forAccent ? t.accent : t.background,
        title: forAccent ? 'Custom Accent Color' : 'Custom Background Color',
      ),
    );
    if (picked == null) return;
    HapticFeedback.mediumImpact();
    await AppThemeController.addCustomColor(picked);
    if (forAccent) {
      await AppThemeController.setAccent(picked);
    } else {
      await AppThemeController.setBackground(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppTheme>(
      valueListenable: appTheme,
      builder: (context, t, _) {
        final fg = t.foreground;
        return DraggableScrollableSheet(
          initialChildSize: 0.86,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
              child: _mobileAwareBackdropBlur(
                context,
                sigma: t.translucent ? t.backdropBlur : 24,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  decoration: BoxDecoration(
                    color: t.translucent
                        ? t.background.withValues(alpha: t.panelOpacity)
                        : Color.alphaBlend(
                            fg.withValues(alpha: 0.06),
                            t.background,
                          ).withValues(alpha: 0.86),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border.all(
                      color: fg.withValues(alpha: 0.14),
                      width: 1.2,
                    ),
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.fromLTRB(
                      24,
                      12,
                      24,
                      32 + MediaQuery.of(context).padding.bottom,
                    ),
                    children: [
                      // Handle bar
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: fg.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Settings',
                        style: TextStyle(
                          color: fg,
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ───────── App Color ─────────
                      Row(
                        children: [
                          Icon(Icons.palette_rounded,
                              color: t.visibleAccent, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: _sectionTitle('App Color', fg)),
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: t == AppTheme.defaults ? 0.0 : 1.0,
                            child: IgnorePointer(
                              ignoring: t == AppTheme.defaults,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: fg.withValues(alpha: 0.75),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  AppThemeController.reset();
                                },
                                icon: const Icon(Icons.restart_alt_rounded,
                                    size: 18),
                                label: const Text('Reset'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _ThemePreview(theme: t),
                      const SizedBox(height: 20),

                      // Theme presets
                      _label('Themes', fg),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 96,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _themePresets.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (context, i) {
                            final p = _themePresets[i];
                            final selected = _sameColor(p.background, t.background) &&
                                _sameColor(p.accent, t.accent);
                            return _PresetCard(
                              preset: p,
                              selected: selected,
                              fg: fg,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                AppThemeController.setTheme(
                                  t.copyWith(
                                      accent: p.accent,
                                      background: p.background),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Accent color
                      _colorLabel('Accent Color', t.accent, fg),
                      const SizedBox(height: 10),
                      _swatchGrid(
                        presets: _accentSwatches,
                        selected: t.accent,
                        fg: fg,
                        onSelect: (c) => AppThemeController.setAccent(c),
                        onCustom: () => _openCustomPicker(forAccent: true),
                      ),
                      const SizedBox(height: 20),

                      // Background color
                      _colorLabel('Background Color', t.background, fg),
                      const SizedBox(height: 10),
                      _swatchGrid(
                        presets: _backgroundSwatches,
                        selected: t.background,
                        fg: fg,
                        onSelect: (c) => AppThemeController.setBackground(c),
                        onCustom: () => _openCustomPicker(forAccent: false),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tip: tap + to create any color. Long-press a custom color to remove it.',
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.4),
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // ───────── Translucent background ─────────
                      _buildToggleTile(
                        t: t,
                        title: 'Translucent background',
                        subtitle:
                            'Frosted panels over your wallpaper. Opacity 0% shows your wallpaper with no panel fill.',
                        value: t.translucent,
                        icon: Icons.wallpaper_rounded,
                        onChanged: (v) {
                          HapticFeedback.lightImpact();
                          AppThemeController.setTranslucent(v);
                        },
                      ),
                      if (t.translucent) ...[
                        const SizedBox(height: 16),
                        _label(
                            'Panel opacity  ${(t.panelOpacity * 100).round()}%',
                            fg),
                        Slider(
                          key: const ValueKey('panel-opacity-slider'),
                          value: t.panelOpacity,
                          min: 0,
                          max: 1,
                          divisions: 100,
                          label: '${(t.panelOpacity * 100).round()}%',
                          activeColor: t.visibleAccent,
                          onChanged: (v) =>
                              AppThemeController.setPanelOpacity(v),
                        ),
                        _label('Blur  ${t.backdropBlur.round()}', fg),
                        Slider(
                          key: const ValueKey('backdrop-blur-slider'),
                          value: t.backdropBlur,
                          min: 0,
                          max: 40,
                          divisions: 40,
                          label: t.backdropBlur.round().toString(),
                          activeColor: t.visibleAccent,
                          onChanged: (v) =>
                              AppThemeController.setBackdropBlur(v),
                        ),
                        Text(
                          (kIsWeb ||
                                  defaultTargetPlatform !=
                                      TargetPlatform.android)
                              ? 'Simulated backdrop on this platform. On Android, opacity 0% shows your real wallpaper; blur frosts it where supported.'
                              : 'Opacity 0% shows your wallpaper with no panel fill. Blur frosts what is behind the panels.',
                          style: TextStyle(
                            color: fg.withValues(alpha: 0.4),
                            fontSize: 11.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                      _divider(fg),

                      // ───────── Number Formatting ─────────
                      _sectionTitle('Number Formatting', fg),
                      const SizedBox(height: 12),
                      ...NumberFormatOption.values.map((option) {
                        final isSelected = option == _format;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _format = option);
                              widget.onFormatChanged(option);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 13),
                              decoration: BoxDecoration(
                                color: fg.withValues(
                                    alpha: isSelected ? 0.12 : 0.04),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected
                                      ? t.visibleAccent.withValues(alpha: 0.7)
                                      : fg.withValues(alpha: 0.10),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      option.example,
                                      style: TextStyle(
                                        color: fg.withValues(
                                            alpha: isSelected ? 1 : 0.7),
                                        fontSize: 16,
                                        fontWeight: isSelected
                                            ? FontWeight.w500
                                            : FontWeight.w400,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                  ),
                                  AnimatedScale(
                                    duration: const Duration(milliseconds: 200),
                                    scale: isSelected ? 1 : 0,
                                    child: Icon(
                                      Icons.check_circle_rounded,
                                      color: t.visibleAccent,
                                      size: 22,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      _divider(fg),

                      // ───────── Display Options ─────────
                      _sectionTitle('Display Options', fg),
                      const SizedBox(height: 12),
                      _buildToggleTile(
                        t: t,
                        title: 'Fullscreen Calculator',
                        subtitle:
                            'Display edge-to-edge in full screen and hide system bars',
                        value: _fullscreen,
                        icon: Icons.fullscreen_rounded,
                        onChanged: (v) {
                          HapticFeedback.lightImpact();
                          setState(() => _fullscreen = v);
                          widget.onFullscreenChanged(v);
                        },
                      ),
                      _divider(fg),

                      // ───────── About ─────────
                      _sectionTitle('About', fg),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              color: fg.withValues(alpha: 0.5), size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Acrylic Calculator v1.0.0\nPersistent history, number formatting & custom app colors',
                              style: TextStyle(
                                color: fg.withValues(alpha: 0.5),
                                fontSize: 13,
                                fontWeight: FontWeight.w300,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ── Small UI helpers ──
  Widget _sectionTitle(String text, Color fg) => Text(
        text,
        style: TextStyle(
          color: fg.withValues(alpha: 0.85),
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
        ),
      );

  Widget _label(String text, Color fg) => Text(
        text,
        style: TextStyle(
          color: fg.withValues(alpha: 0.55),
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.4,
        ),
      );

  Widget _colorLabel(String text, Color value, Color fg) => Row(
        children: [
          Expanded(child: _label(text, fg)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: value,
                    shape: BoxShape.circle,
                    border: Border.all(color: fg.withValues(alpha: 0.3)),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  colorToHex(value),
                  style: TextStyle(
                    color: fg.withValues(alpha: 0.6),
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _divider(Color fg) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Divider(color: fg.withValues(alpha: 0.12), thickness: 1),
      );

  Widget _swatchGrid({
    required List<Color> presets,
    required Color selected,
    required Color fg,
    required ValueChanged<Color> onSelect,
    required VoidCallback onCustom,
  }) {
    return ValueListenableBuilder<List<Color>>(
      valueListenable: AppThemeController.customColors,
      builder: (context, customs, _) {
        final customOnly = customs
            .where((c) => !presets.any((p) => _sameColor(p, c)))
            .toList();
        final isCustomSelected = !presets.any((p) => _sameColor(p, selected)) &&
            !customOnly.any((c) => _sameColor(c, selected));
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ...presets.map((c) => _ColorSwatch(
                  color: c,
                  selected: _sameColor(c, selected),
                  fg: fg,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(c);
                  },
                )),
            ...customOnly.map((c) => _ColorSwatch(
                  color: c,
                  selected: _sameColor(c, selected),
                  fg: fg,
                  isCustom: true,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(c);
                  },
                  onLongPress: () {
                    HapticFeedback.mediumImpact();
                    AppThemeController.removeCustomColor(c);
                  },
                )),
            // A selected color that isn't in any list (e.g. removed custom)
            if (isCustomSelected)
              _ColorSwatch(color: selected, selected: true, fg: fg, onTap: () {}),
            _AddColorButton(fg: fg, onTap: onCustom),
          ],
        );
      },
    );
  }

  Widget _buildToggleTile({
    required AppTheme t,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
  }) {
    final fg = t.foreground;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: fg.withValues(alpha: value ? 0.12 : 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: value
                ? t.visibleAccent.withValues(alpha: 0.6)
                : fg.withValues(alpha: 0.10),
            width: value ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: value ? fg : fg.withValues(alpha: 0.5), size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: fg.withValues(alpha: value ? 1 : 0.75),
                      fontSize: 15,
                      fontWeight: value ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: fg.withValues(alpha: 0.45),
                      fontSize: 12,
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Toggle switch
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 48,
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: value ? t.visibleAccent : fg.withValues(alpha: 0.15),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: value ? t.onAccent : Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Live mini preview of the current theme
// ────────────────────────────────────────────────
class _ThemePreview extends StatelessWidget {
  final AppTheme theme;
  const _ThemePreview({required this.theme});

  @override
  Widget build(BuildContext context) {
    final fg = theme.foreground;
    final accent = theme.visibleAccent;
    Widget miniBtn(String label, {bool isEquals = false, bool isOp = false}) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isEquals
              ? accent.withValues(alpha: 0.9)
              : fg.withValues(alpha: isOp ? 0.12 : 0.06),
          border: Border.all(color: fg.withValues(alpha: 0.12)),
          boxShadow: isEquals
              ? [BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 12)]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: isEquals
                ? (accent.computeLuminance() > 0.45 ? Colors.black : Colors.white)
                : isOp
                    ? accent
                    : fg.withValues(alpha: 0.85),
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: 124,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: fg.withValues(alpha: 0.14)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.background,
            Color.alphaBlend(accent.withValues(alpha: 0.18), theme.background),
          ],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Live preview',
                  style: TextStyle(
                    color: fg.withValues(alpha: 0.5),
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '128 × 4',
                  style: TextStyle(
                    color: fg.withValues(alpha: 0.55),
                    fontSize: 13,
                  ),
                ),
                FittedBox(
                  child: Text(
                    '512',
                    style: TextStyle(
                      color: fg,
                      fontSize: 38,
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(children: [
                miniBtn('7'),
                const SizedBox(width: 8),
                miniBtn('×', isOp: true),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                miniBtn('AC'),
                const SizedBox(width: 8),
                miniBtn('=', isEquals: true),
              ]),
            ],
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Preset card (split circle + name)
// ────────────────────────────────────────────────
class _PresetCard extends StatelessWidget {
  final _ThemePreset preset;
  final bool selected;
  final Color fg;
  final VoidCallback onTap;

  const _PresetCard({
    required this.preset,
    required this.selected,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final presetFg = preset.background.computeLuminance() > 0.45
        ? Colors.black
        : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 92,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: preset.background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? preset.accent : fg.withValues(alpha: 0.15),
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: (preset.accent.computeLuminance() > 0.9 ||
                                preset.accent.computeLuminance() < 0.02
                            ? fg
                            : preset.accent)
                        .withValues(alpha: 0.35),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: preset.accent,
                    border: Border.all(color: presetFg.withValues(alpha: 0.3)),
                  ),
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: preset.accent.computeLuminance() > 0.45
                              ? Colors.black
                              : Colors.white,
                        )
                      : null,
                ),
                const Spacer(),
                if (preset.isDefault)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: presetFg.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'DEFAULT',
                      style: TextStyle(
                        color: presetFg.withValues(alpha: 0.7),
                        fontSize: 7.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              preset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: presetFg,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Color swatch circle
// ────────────────────────────────────────────────
class _ColorSwatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final Color fg;
  final bool isCustom;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _ColorSwatch({
    required this.color,
    required this.selected,
    required this.fg,
    required this.onTap,
    this.isCustom = false,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final checkColor =
        color.computeLuminance() > 0.45 ? Colors.black : Colors.white;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 200),
        scale: selected ? 1.08 : 1.0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? fg : fg.withValues(alpha: 0.18),
              width: selected ? 2.2 : 1,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (selected)
                  Icon(Icons.check_rounded, color: checkColor, size: 20),
                if (isCustom && !selected)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: checkColor.withValues(alpha: 0.8),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rainbow "+" button that opens the custom color picker.
class _AddColorButton extends StatelessWidget {
  final Color fg;
  final VoidCallback onTap;
  const _AddColorButton({required this.fg, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: 44,
        height: 44,
        padding: const EdgeInsets.all(2.5),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: [
            Color(0xFFFF0000),
            Color(0xFFFFFF00),
            Color(0xFF00FF00),
            Color(0xFF00FFFF),
            Color(0xFF0000FF),
            Color(0xFFFF00FF),
            Color(0xFFFF0000),
          ]),
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: appTheme.value.background,
          ),
          child: Icon(Icons.add_rounded, color: fg, size: 22),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────
// Custom HSV color picker dialog (no extra packages)
// ────────────────────────────────────────────────
class _ColorPickerDialog extends StatefulWidget {
  final Color initial;
  final String title;
  const _ColorPickerDialog({required this.initial, required this.title});

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final TextEditingController _hexCtrl =
      TextEditingController(text: colorToHex(widget.initial));
  bool _hexError = false;

  Color get _color => _hsv.toColor();

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor hsv) {
    setState(() {
      _hsv = hsv;
      _hexError = false;
      _hexCtrl.text = colorToHex(hsv.toColor());
    });
  }

  void _onSvDrag(Offset local, Size size) {
    final s = (local.dx / size.width).clamp(0.0, 1.0);
    final v = 1 - (local.dy / size.height).clamp(0.0, 1.0);
    _setHsv(_hsv.withSaturation(s).withValue(v));
  }

  void _onHueDrag(Offset local, Size size) {
    final h = (local.dx / size.width).clamp(0.0, 1.0) * 360;
    _setHsv(_hsv.withHue(h.clamp(0.0, 359.999)));
  }

  @override
  Widget build(BuildContext context) {
    final t = appTheme.value;
    final fg = t.foreground;
    final pickedFg =
        _color.computeLuminance() > 0.45 ? Colors.black : Colors.white;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: _mobileAwareBackdropBlur(
          context,
          sigma: 24,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Color.alphaBlend(fg.withValues(alpha: 0.06), t.background)
                  .withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: fg.withValues(alpha: 0.14)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: TextStyle(
                      color: fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Saturation / Value square
                  AspectRatio(
                    aspectRatio: 1.35,
                    child: LayoutBuilder(builder: (context, c) {
                      final size = Size(c.maxWidth, c.maxHeight);
                      return GestureDetector(
                        onPanDown: (d) => _onSvDrag(d.localPosition, size),
                        onPanUpdate: (d) => _onSvDrag(d.localPosition, size),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _SvPainter(_hsv.hue),
                                ),
                              ),
                              Positioned(
                                left: _hsv.saturation * size.width - 12,
                                top: (1 - _hsv.value) * size.height - 12,
                                child: _thumb(_color),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),

                  // Hue slider
                  SizedBox(
                    height: 28,
                    child: LayoutBuilder(builder: (context, c) {
                      final size = Size(c.maxWidth, 28);
                      return GestureDetector(
                        onPanDown: (d) => _onHueDrag(d.localPosition, size),
                        onPanUpdate: (d) => _onHueDrag(d.localPosition, size),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: LinearGradient(
                                    colors: List.generate(
                                      7,
                                      (i) => HSVColor.fromAHSV(
                                              1, i * 60.0 % 360, 1, 1)
                                          .toColor(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: (_hsv.hue / 360) * size.width - 12,
                              top: 2,
                              child: _thumb(
                                HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),

                  // Preview + hex input
                  Row(
                    children: [
                      Container(
                        width: 64,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: fg.withValues(alpha: 0.2)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            Expanded(child: Container(color: widget.initial)),
                            Expanded(child: Container(color: _color)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _hexCtrl,
                          style: TextStyle(
                            color: fg,
                            fontFamily: 'monospace',
                            fontSize: 15,
                          ),
                          cursorColor: fg,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp(r'[#0-9a-fA-F]')),
                            LengthLimitingTextInputFormatter(7),
                          ],
                          decoration: InputDecoration(
                            isDense: true,
                            prefixIcon: Icon(Icons.tag_rounded,
                                color: fg.withValues(alpha: 0.5), size: 18),
                            hintText: '#RRGGBB',
                            hintStyle:
                                TextStyle(color: fg.withValues(alpha: 0.3)),
                            errorText: _hexError ? 'Invalid hex' : null,
                            filled: true,
                            fillColor: fg.withValues(alpha: 0.06),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                  color: fg.withValues(alpha: 0.4)),
                            ),
                          ),
                          onChanged: (txt) {
                            final c = hexToColor(txt);
                            setState(() {
                              if (c != null) {
                                _hsv = HSVColor.fromColor(c);
                                _hexError = false;
                              } else {
                                _hexError = txt.replaceAll('#', '').length >= 6;
                              }
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Actions
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: fg.withValues(alpha: 0.75),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).pop(_color),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: _color,
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: fg.withValues(alpha: 0.2)),
                              boxShadow: [
                                BoxShadow(
                                  color: _color.withValues(alpha: 0.45),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Use color',
                              style: TextStyle(
                                color: pickedFg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumb(Color c) => IgnorePointer(
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
      );
}

/// Paints the saturation (x) / value (y) square for a given hue.
class _SvPainter extends CustomPainter {
  final double hue;
  _SvPainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final hueColor = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [Colors.white, hueColor])
            .createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SvPainter old) => old.hue != hue;
}

// ────────────────────────────────────────────────
// Dynamic Fluid Background – tinted from the active theme
// ────────────────────────────────────────────────
class _DynamicFluidBackground extends StatelessWidget {
  final AnimationController controller;
  final AppTheme theme;
  final bool lowPower;
  final bool animate;

  const _DynamicFluidBackground({
    required this.controller,
    required this.theme,
    required this.lowPower,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    if (!animate) {
      return RepaintBoundary(
        child: CustomPaint(
          painter: _FluidPainter(
            animationValue: 0,
            theme: theme,
            lowPower: lowPower,
          ),
          child: const SizedBox.expand(),
        ),
      );
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _FluidPainter(
              animationValue: controller.value,
              theme: theme,
              lowPower: lowPower,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _FluidPainter extends CustomPainter {
  final double animationValue;
  final AppTheme theme;
  final bool lowPower;

  _FluidPainter({
    required this.animationValue,
    required this.theme,
    required this.lowPower,
  });

  /// Builds the wave colors from the theme:
  /// - OLED black / white (no color anywhere): a very subtle neutral sheen
  /// - colored background: hue variations of the background
  /// - neutral background + colored accent: soft glow of the accent
  List<Color> _palette() {
    final accentHsl = HSLColor.fromColor(theme.accent);
    final bgHsl = HSLColor.fromColor(theme.background);
    final accentColorful = accentHsl.saturation > 0.15 &&
        accentHsl.lightness > 0.08 &&
        accentHsl.lightness < 0.95;
    final bgColorful = !theme.isMonochrome;

    if (!accentColorful && !bgColorful) {
      final c = theme.foreground;
      return [0.05, 0.035, 0.05, 0.03, 0.04, 0.02]
          .map((a) => c.withValues(alpha: a))
          .toList();
    }

    final base = bgColorful ? bgHsl : accentHsl;
    const shifts = [-40.0, -20.0, 0.0, 20.0, 40.0, 10.0];
    final sat = base.saturation.clamp(0.35, 0.9).toDouble();
    return List.generate(shifts.length, (i) {
      final hue = (base.hue + shifts[i]) % 360;
      final light = theme.isLight
          ? 0.78 + (i % 3) * 0.05
          : 0.20 + (i % 3) * 0.08;
      double alpha;
      if (theme.isLight) {
        alpha = 0.5;
      } else if (bgColorful) {
        alpha = i == 5 ? 0.25 : 0.7;
      } else {
        // Keep OLED backgrounds mostly black – only a gentle accent glow
        alpha = i == 5 ? 0.12 : 0.32;
      }
      return HSLColor.fromAHSL(alpha, hue, sat, light).toColor();
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..color = theme.background,
    );

    if (lowPower) {
      final glowColor = theme.isMonochrome ? theme.foreground : theme.accent;
      final glowAlpha = theme.isMonochrome
          ? 0.035
          : (theme.isLight ? 0.07 : 0.12);
      final glowBounds = Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.3),
        width: size.width * 1.8,
        height: size.height,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              glowColor.withValues(alpha: glowAlpha),
              Colors.transparent,
            ],
          ).createShader(glowBounds),
      );
      return;
    }

    final c = _palette();
    final blend = theme.isLight ? BlendMode.multiply : BlendMode.screen;
    _drawWave(canvas, size, c[0], 0.1, 0.4, 1.2, 0.4, blend);
    _drawWave(canvas, size, c[1], 0.3, 0.6, 1.8, 0.6, blend);
    _drawWave(canvas, size, c[2], 0.5, 0.5, 2.2, 0.3, blend);
    _drawWave(canvas, size, c[3], 0.6, 0.4, 2.8, 0.8, blend);
    _drawWave(canvas, size, c[4], 0.8, 0.3, 1.5, 0.5, blend);
    _drawWave(canvas, size, c[5], 0.2, 0.8, 1.0, 0.2, blend);
  }

  void _drawWave(
    Canvas canvas,
    Size size,
    Color color,
    double yOffset,
    double heightFactor,
    double frequency,
    double speed,
    BlendMode blend,
  ) {
    final paint = Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 80.0)
      ..blendMode = blend;

    final path = Path();
    final h = size.height * heightFactor;
    final yBase = size.height * yOffset;

    path.moveTo(0, yBase);

    for (double x = 0; x <= size.width; x += 10) {
      final y = yBase +
          math.sin(
                (x / size.width * frequency * math.pi) +
                    (animationValue * 2 * math.pi * speed),
              ) *
              h *
              0.5;
      path.lineTo(x, y);
    }

    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_FluidPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue ||
      oldDelegate.theme != theme ||
      oldDelegate.lowPower != lowPower;
  }

  // ────────────────────────────────────────────────
  // Helper Widgets
  // ────────────────────────────────────────────────

  // ────────────────────────────────────────────────
  // Stadium Capsule Button (Special Mathematical Function Section Aesthetic)
  // ────────────────────────────────────────────────
  class _StadiumCapsuleButton extends StatefulWidget {
    final VoidCallback onTap;
    final bool isDark;
    final Color textColor;
    final Color accentColor;
    final Color? backgroundColor;
    final Widget? child;
    final String? label;
    final double height;
    final double? width;
    final EdgeInsetsGeometry padding;
    final bool isAccent;
    final double borderRadius;

    const _StadiumCapsuleButton({
      required this.onTap,
      required this.isDark,
      required this.textColor,
      required this.accentColor,
      this.backgroundColor,
      this.child,
      this.label,
      this.height = 36.0,
      this.width,
      this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      this.isAccent = false,
      this.borderRadius = 18.0,
    });

    @override
    State<_StadiumCapsuleButton> createState() => _StadiumCapsuleButtonState();
  }

  class _StadiumCapsuleButtonState extends State<_StadiumCapsuleButton> {
    bool _isPressed = false;

    @override
    Widget build(BuildContext context) {
      final isLight = !widget.isDark;
      final baseBg =
          widget.backgroundColor ?? (isLight ? Colors.white : Colors.black);

      // Multi-stop vertical gradient directly reproducing the special mathematical function capsule buttons,
      // subtly blended with current color mode (light, dark, OLED, custom HSV).
      List<Color> gradientColors;
      if (isLight) {
        if (widget.isAccent) {
          gradientColors = [
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.28 : 0.20),
              _isPressed ? const Color(0xFFD4D4D6) : const Color(0xFFE8E8EA),
            ),
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.32 : 0.24),
              _isPressed ? const Color(0xFFC0C0C4) : const Color(0xFFCECED2),
            ),
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.36 : 0.28),
              _isPressed ? const Color(0xFFA5A5A9) : const Color(0xFFB5B5BA),
            ),
          ];
        } else {
          final tint =
              Color.alphaBlend(widget.accentColor.withValues(alpha: 0.08), baseBg);
          gradientColors = [
            Color.alphaBlend(tint.withValues(alpha: 0.10),
                _isPressed ? const Color(0xFFD4D4D6) : const Color(0xFFE8E8EA)),
            Color.alphaBlend(tint.withValues(alpha: 0.10),
                _isPressed ? const Color(0xFFC0C0C4) : const Color(0xFFCECED2)),
            Color.alphaBlend(tint.withValues(alpha: 0.10),
                _isPressed ? const Color(0xFFA5A5A9) : const Color(0xFFB5B5BA)),
          ];
        }
      } else {
        if (widget.isAccent) {
          gradientColors = [
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.36 : 0.28),
              _isPressed ? const Color(0xFF2C2C2E) : const Color(0xFF3C3C40),
            ),
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.42 : 0.34),
              _isPressed ? const Color(0xFF222224) : const Color(0xFF2D2D30),
            ),
            Color.alphaBlend(
              widget.accentColor.withValues(alpha: _isPressed ? 0.48 : 0.40),
              _isPressed ? const Color(0xFF161618) : const Color(0xFF202022),
            ),
          ];
        } else {
          final tint =
              Color.alphaBlend(widget.accentColor.withValues(alpha: 0.12), baseBg);
          gradientColors = [
            Color.alphaBlend(tint.withValues(alpha: 0.14),
                _isPressed ? const Color(0xFF2C2C2E) : const Color(0xFF3C3C40)),
            Color.alphaBlend(tint.withValues(alpha: 0.14),
                _isPressed ? const Color(0xFF222224) : const Color(0xFF2D2D30)),
            Color.alphaBlend(tint.withValues(alpha: 0.14),
                _isPressed ? const Color(0xFF161618) : const Color(0xFF202022)),
          ];
        }
      }

      final borderColor = isLight
          ? (widget.isAccent
              ? Color.alphaBlend(widget.accentColor.withValues(alpha: 0.55),
                  Colors.white.withValues(alpha: 0.85))
              : Colors.white.withValues(alpha: 0.70))
          : (widget.isAccent
              ? widget.accentColor.withValues(alpha: 0.50)
              : Colors.white.withValues(alpha: 0.16));

      final shadowColor = widget.isAccent
          ? widget.accentColor.withValues(
              alpha: isLight
                  ? (_isPressed ? 0.14 : 0.24)
                  : (_isPressed ? 0.28 : 0.45))
          : Colors.black.withValues(
              alpha: isLight
                  ? (_isPressed ? 0.08 : 0.16)
                  : (_isPressed ? 0.25 : 0.45));

      return GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) {
          setState(() => _isPressed = false);
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedScale(
          scale: _isPressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Container(
            width: widget.width,
            height: widget.height,
            padding: widget.padding,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: gradientColors,
              ),
              border: Border.all(
                color: borderColor,
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: _isPressed ? 2 : 4,
                  offset: Offset(0, _isPressed ? 1 : 2.5),
                ),
              ],
            ),
            child: widget.child ??
                (widget.label != null
                    ? Text(
                        widget.label!,
                        style: TextStyle(
                          color: isLight
                              ? const Color(0xFF18181A)
                              : const Color(0xFFF2F2F7),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                      )
                    : const SizedBox.shrink()),
          ),
        ),
      );
    }
  }

  /// History entry tile with acrylic glass design and special mathematical function buttons
  class _HistoryEntryTile extends StatefulWidget {
    final HistoryEntry entry;
    final double opacity;
    final Color fg;
    final Color accentColor;
    final AppTheme theme;
    final VoidCallback onTap;

    const _HistoryEntryTile({
      required this.entry,
      required this.opacity,
      required this.fg,
      required this.accentColor,
      required this.theme,
      required this.onTap,
    });

    @override
    State<_HistoryEntryTile> createState() => _HistoryEntryTileState();
  }

  class _HistoryEntryTileState extends State<_HistoryEntryTile> {
    bool _isTilePressed = false;

    @override
    Widget build(BuildContext context) {
      final isLight = widget.theme.isLight;
      final isOled = widget.theme.isOled;

      // Acrylic tile background interacting with the app color mode
      final tileBg = Color.alphaBlend(
        widget.accentColor.withValues(alpha: isLight ? 0.03 : 0.06),
        Color.alphaBlend(
          widget.fg.withValues(alpha: isLight ? 0.04 : 0.08),
          widget.theme.background,
        ),
      ).withValues(alpha: isOled ? 0.88 : (isLight ? 0.80 : 0.84));

      final tileBorder = Border.all(
        color: isLight
            ? Colors.white.withValues(alpha: 0.70 * widget.opacity)
            : Color.alphaBlend(
                widget.accentColor.withValues(alpha: 0.25 * widget.opacity),
                Colors.white.withValues(alpha: 0.12 * widget.opacity),
              ),
        width: 1.0,
      );

      return GestureDetector(
        onTapDown: (_) => setState(() => _isTilePressed = true),
        onTapUp: (_) {
          setState(() => _isTilePressed = false);
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onTapCancel: () => setState(() => _isTilePressed = false),
        child: AnimatedScale(
          scale: _isTilePressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            decoration: BoxDecoration(
              color: tileBg,
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isLight
                    ? [
                        Colors.white.withValues(alpha: 0.50 * widget.opacity),
                        Colors.white.withValues(alpha: 0.20 * widget.opacity),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.09 * widget.opacity),
                        Colors.white.withValues(alpha: 0.02 * widget.opacity),
                      ],
              ),
              border: tileBorder,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isLight
                        ? 0.04 * widget.opacity
                        : 0.18 * widget.opacity,
                  ),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                // Expression & recall hint
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.entry.expression,
                        style: TextStyle(
                          color: widget.fg.withValues(alpha: 0.88 * widget.opacity),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.touch_app_rounded,
                            size: 11,
                            color: widget.fg
                                .withValues(alpha: 0.38 * widget.opacity),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Tap to recall',
                            style: TextStyle(
                              color: widget.fg
                                  .withValues(alpha: 0.42 * widget.opacity),
                              fontSize: 11,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Button from the special mathematical function section (displays result as capsule pill)
                _StadiumCapsuleButton(
                  height: 36,
                  borderRadius: 18,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
                  isDark: !isLight,
                  textColor: widget.fg,
                  accentColor: widget.accentColor,
                  backgroundColor: widget.theme.background,
                  isAccent: true,
                  onTap: widget.onTap,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '=',
                        style: TextStyle(
                          color: widget.accentColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.entry.formattedResult,
                        style: TextStyle(
                          color: isLight
                              ? const Color(0xFF18181A)
                              : const Color(0xFFF2F2F7),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}
