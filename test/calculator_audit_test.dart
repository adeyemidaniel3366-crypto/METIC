import 'dart:ui' show Size;
import 'package:daniel/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tapKeys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await tester.tap(find.text(key).last);
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HistoryManager.entries.value = [];
  });

  test('non-finite history entries survive JSON round-trip', () {
    final entry = HistoryEntry(
      expression: '1 ÷ 0 =',
      result: double.infinity,
      formattedResult: '∞',
      timestamp: DateTime.fromMillisecondsSinceEpoch(1),
    );
    final restored = HistoryEntry.fromJson(entry.toJson());
    expect(restored, isNotNull);
    expect(restored!.result, double.infinity);
  });

  test('formatter parse handles infinity, error and grouped input', () {
    expect(
      NumberFormatter.parse('∞', NumberFormatOption.commaDot),
      double.infinity,
    );
    expect(
      NumberFormatter.parse('Error', NumberFormatOption.commaDot),
      isNaN,
    );
    expect(
      NumberFormatter.parse('1,234.5', NumberFormatOption.commaDot),
      1234.5,
    );
  });

  testWidgets('chained operations evaluate left to right', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const AcrylicCalculatorApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 700));
    await tapKeys(tester, ['2', '+', '3', '+', '4', '=']);
    expect(find.text('9'), findsWidgets);
    expect(HistoryManager.entries.value.last.result, 9);
  });

  testWidgets('divide by zero shows Error and writes no history',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const AcrylicCalculatorApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 700));
    await tapKeys(tester, ['8', '÷', '0', '=']);
    expect(find.text('Error'), findsOneWidget);
    expect(HistoryManager.entries.value, isEmpty);
    // A digit after Error starts a fresh entry.
    await tapKeys(tester, ['5']);
    expect(find.text('Error'), findsNothing);
  });

  testWidgets('percent is contextual for addition', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const AcrylicCalculatorApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 700));
    await tapKeys(tester, ['2', '0', '0', '+', '1', '0', '%', '=']);
    expect(HistoryManager.entries.value.last.result, 220);
  });

  testWidgets('equals with no pending operation is a no-op', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const AcrylicCalculatorApp());
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 700));
    await tapKeys(tester, ['7', '=']);
    expect(HistoryManager.entries.value, isEmpty);
  });

  for (final size in [const Size(800, 360), const Size(1280, 900), const Size(320, 568)]) {
    testWidgets('calculator layout fits $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const AcrylicCalculatorApp());
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);
      expect(find.text('Calculator'), findsWidgets);
    });
  }

  test('scientific formatter handles large magnitudes', () {
    expect(NumberFormatter.format(1e15, option: NumberFormatOption.commaDot),
        '1e+15');
    expect(NumberFormatter.format(1e100, option: NumberFormatOption.commaDot),
        '1e+100');
    expect(
        NumberFormatter.format(2.5e-7, option: NumberFormatOption.dotComma),
        '2,5e-7');
  });
}
