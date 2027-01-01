import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:daniel/main.dart';

void main() {
  group('Translucent background', () {
    test('opacity reaches true 0 and stays 0', () {
      const theme = AppTheme(
        accent: Colors.white,
        background: Colors.black,
        translucent: true,
      );
      expect(theme.copyWith(panelOpacity: 0).panelOpacity, 0);
      expect(theme.copyWith(panelOpacity: -1).panelOpacity, 0);
      expect(theme.copyWith(panelOpacity: 2).panelOpacity, 1);
      expect(theme.copyWith(backdropBlur: 99).backdropBlur, 40);
      expect(theme.copyWith(backdropBlur: -5).backdropBlur, 0);
      expect(theme.scaffoldBackground, Colors.transparent);
    });

    test('opacity 0 persists across reload', () async {
      SharedPreferences.setMockInitialValues({});
      await AppThemeController.setTheme(
        const AppTheme(
          accent: Colors.white,
          background: Colors.black,
          translucent: true,
          panelOpacity: 0,
          backdropBlur: 18,
        ),
      );
      appTheme.value = AppTheme.defaults;
      await AppThemeController.load();
      expect(appTheme.value.translucent, isTrue);
      expect(appTheme.value.panelOpacity, 0);
      expect(appTheme.value.backdropBlur, 18);
    });

    test('corrupt stored values fall back to defaults', () async {
      SharedPreferences.setMockInitialValues({
        'panel_opacity': 7.5,
        'backdrop_blur': -3.0,
      });
      await AppThemeController.load();
      expect(appTheme.value.panelOpacity, 1); // clamped, never above 1
      expect(appTheme.value.backdropBlur, 0); // clamped, never below 0
    });

    testWidgets('backdrop tint alpha is 0 at opacity 0', (tester) async {
      const theme = AppTheme(
        accent: Colors.white,
        background: Colors.black,
        translucent: true,
        panelOpacity: 0,
        backdropBlur: 18,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: TranslucentBackdrop(theme: theme, child: Text('hi')),
        ),
      );
      final tint = tester.widget<ColoredBox>(
        find.byKey(const ValueKey('translucent-tint')),
      );
      expect(tint.color.a, 0);
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('backdrop is absent when translucent is off', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: TranslucentBackdrop(
            theme: AppTheme.defaults,
            child: Text('hi'),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('translucent-tint')), findsNothing);
    });
  });
}
