import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:daniel/main.dart';

void main() {
  testWidgets('Splash screen shows LOGIC branding', (WidgetTester tester) async {
    await tester.pumpWidget(const AcrylicCalculatorApp());
    await tester.pump(const Duration(milliseconds: 500));

    // Verify splash screen shows LOGIC branding
    expect(find.text('LOGIC'), findsNWidgets(2));

    // Tear down the widget cleanly
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
