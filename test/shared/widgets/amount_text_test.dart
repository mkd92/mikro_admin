import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/widgets/amount_text.dart';

void main() {
  testWidgets('renders the amount with Indian grouping', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: AmountText(amount: 120000)),
    ));
    expect(find.text('₹1,20,000.00'), findsOneWidget);
  });
}
