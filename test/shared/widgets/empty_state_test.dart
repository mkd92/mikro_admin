import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/widgets/empty_state.dart';

void main() {
  testWidgets('renders the given message', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: EmptyState(message: 'No cheques found')),
    ));
    expect(find.text('No cheques found'), findsOneWidget);
  });
}
