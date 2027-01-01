import 'dart:math' as math;
import 'package:flutter/material.dart' show Icons, Size;

import 'package:daniel/calculator_engine.dart';
import 'package:daniel/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tapKeys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await tester.tap(find.text(key).last);
    await tester.pump();
  }
}

Future<void> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const AcrylicCalculatorApp());
  await tester.pump(const Duration(milliseconds: 2600));
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final engine = CalculatorEngine();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HistoryManager.entries.value = [];
  });

  group('precedence and accumulation', () {
    test('user example: 2×2+4 = 8, expression kept whole', () {
      expect(engine.evaluate('2×2+4'), 8);
      expect(engine.preview('2×2+'), 4);
      expect(engine.preview('2×2+4'), 8);
    });
    test('multiplication before addition', () {
      expect(engine.evaluate('2+2×3'), 8);
      expect(engine.evaluate('2+3×4-6÷2'), 11);
      expect(engine.evaluate('10-2-3'), 5);
      expect(engine.evaluate('100÷10÷2'), 5);
    });
    test('parentheses and implicit multiplication', () {
      expect(engine.evaluate('(2+3)×4'), 20);
      expect(engine.evaluate('3(4+1)'), 15);
      expect(engine.evaluate('(1+2)(3+4)'), 21);
      expect(engine.evaluate('2π'), closeTo(2 * math.pi, 1e-12));
      expect(engine.evaluate('2sin(30)'), closeTo(1, 1e-12));
    });
    test('unary minus', () {
      expect(engine.evaluate('-5+3'), -2);
      expect(engine.evaluate('2×-3'), -6);
      expect(engine.evaluate('2--3'), 5);
      expect(engine.evaluate('-(2+3)'), -5);
    });
    test('power is right-associative and binds tighter than ×', () {
      expect(engine.evaluate('2^3^2'), 512);
      expect(engine.evaluate('2×3^2'), 18);
      expect(engine.evaluate('-2^2'), -4);
    });
    test('precision: 1÷3×3 is 1, not 0.9999999999', () {
      expect(engine.evaluate('1÷3×3'), closeTo(1, 1e-12));
    });
  });

  group('percent', () {
    test('contextual in addition/subtraction', () {
      expect(engine.evaluate('200+10%'), 220);
      expect(engine.evaluate('200-10%'), 180);
    });
    test('plain elsewhere', () {
      expect(engine.evaluate('200×10%'), 20);
      expect(engine.evaluate('50%'), 0.5);
      expect(engine.evaluate('50%+50%'), closeTo(0.75, 1e-12));
    });
  });

  group('scientific / special characters', () {
    test('trig degrees default, radians switchable', () {
      expect(engine.evaluate('sin(30)'), closeTo(0.5, 1e-12));
      expect(engine.evaluate('cos(60)'), closeTo(0.5, 1e-12));
      expect(engine.evaluate('asin(0.5)'), closeTo(30, 1e-9));
      final rad = CalculatorEngine(degrees: false);
      expect(rad.evaluate('sin(π÷2)'), closeTo(1, 1e-12));
      expect(rad.evaluate('asin(1)'), closeTo(math.pi / 2, 1e-12));
    });
    test('logs and exponentials', () {
      expect(engine.evaluate('log(1000)'), closeTo(3, 1e-12));
      expect(engine.evaluate('log10(100)'), closeTo(2, 1e-12));
      expect(engine.evaluate('log2(8)'), closeTo(3, 1e-12));
      expect(engine.evaluate('ln(e)'), closeTo(1, 1e-12));
      expect(engine.evaluate('exp(0)'), 1);
      expect(engine.evaluate('10^(2)'), 100);
    });
    test('roots, powers, postfix', () {
      expect(engine.evaluate('√(9)'), 3);
      expect(engine.evaluate('∛(-8)'), closeTo(-2, 1e-12));
      expect(engine.evaluate('8ʸ√3'), closeTo(2, 1e-12));
      expect(engine.evaluate('-8ʸ√3'), closeTo(-2, 1e-12));
      expect(engine.evaluate('3²+4²'), 25);
      expect(engine.evaluate('2³'), 8);
      expect(engine.evaluate('5!'), 120);
      expect(engine.evaluate('1÷(4)'), 0.25);
    });
    test('combinatorics and mod', () {
      expect(engine.evaluate('5nPr2'), 20);
      expect(engine.evaluate('5nCr2'), 10);
      expect(engine.evaluate('10mod3'), 1);
    });
    test('constants mid-expression', () {
      expect(engine.evaluate('π×2'), closeTo(2 * math.pi, 1e-12));
      expect(engine.evaluate('e^0'), 1);
      expect(engine.evaluate('φ+1'), closeTo(2.618, 0.001));
      expect(engine.evaluate('τ÷2'), closeTo(math.pi, 1e-12));
    });
    test('hyperbolic and rounding', () {
      expect(engine.evaluate('tanh(400)'), 1);
      expect(engine.evaluate('abs(-3)'), 3);
      expect(engine.evaluate('floor(2.7)'), 2);
      expect(engine.evaluate('ceil(2.1)'), 3);
      expect(engine.evaluate('round(2.5)'), 3);
    });
  });

  group('errors', () {
    test('domain errors throw', () {
      for (final expr in [
        '1÷0',
        '√(-1)',
        'log(0)',
        'ln(-1)',
        'asin(2)',
        'tan(90)',
        '(-1)!',
        '2.5!',
        '5nCr7',
        '10mod0',
        '0^0-1÷0',
      ]) {
        expect(
          () => engine.evaluate(expr),
          throwsFormatException,
          reason: expr,
        );
      }
    });
    test('malformed throws, preview is null', () {
      expect(() => engine.evaluate('2++'), throwsFormatException);
      expect(engine.preview(''), isNull);
      expect(engine.preview('5'), isNull);
      expect(engine.preview('sin('), isNull);
      expect(engine.preview('2×(3+'), 6);
    });
  });

  testWidgets('user sequence: 2×2+4 stays whole, = 8', (tester) async {
    await pumpApp(tester);
    await tapKeys(tester, ['2', '×', '2', '+', '4']);
    expect(find.text('2×2+4'), findsOneWidget);
    expect(find.text('= 8'), findsOneWidget);
    await tapKeys(tester, ['=']);
    expect(find.text('8'), findsWidgets);
    expect(HistoryManager.entries.value.last.expression, '2×2+4 =');
    expect(HistoryManager.entries.value.last.result, 8);
    // Operator after = continues from result; digit starts fresh.
    await tapKeys(tester, ['+', '2', '=']);
    expect(HistoryManager.entries.value.last.result, 10);
    await tapKeys(tester, ['5']);
    expect(find.text('5'), findsWidgets);
    expect(find.text('8+2 ='), findsNothing);
  });

  testWidgets('precedence in UI: 2+2×3 = 8', (tester) async {
    await pumpApp(tester);
    await tapKeys(tester, ['2', '+', '2', '×', '3', '=']);
    expect(HistoryManager.entries.value.last.result, 8);
  });

  testWidgets('backspace deletes token by token', (tester) async {
    await pumpApp(tester);
    await tapKeys(tester, ['2', '×', '2', '+', '4', '⌫']);
    expect(find.text('2×2+'), findsOneWidget);
    await tapKeys(tester, ['⌫', '⌫']);
    expect(find.text('2×'), findsOneWidget);
  });

  testWidgets('scientific row has parentheses and DEG, root works', (
    tester,
  ) async {
    await pumpApp(tester);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.tap(find.byIcon(Icons.unfold_more_rounded));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('('), findsWidgets);
    expect(find.text('DEG'), findsOneWidget);
    await tapKeys(tester, ['(', '2', '+', '3', ')', '×', '4', '=']);
    expect(HistoryManager.entries.value.last.result, 20);
    await tapKeys(tester, ['AC', '√', '9', ')', '=']);
    expect(HistoryManager.entries.value.last.result, 3);
  });
}
