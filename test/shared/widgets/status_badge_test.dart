import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/constants.dart';
import 'package:mikro_admin/shared/widgets/status_badge.dart';

void main() {
  testWidgets('shows the human-readable label for bounced', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: StatusBadge(status: ChequeStatus.bounced)),
    ));
    expect(find.text('Bounced'), findsOneWidget);
  });

  testWidgets('shows the human-readable label for re_presented', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: StatusBadge(status: ChequeStatus.rePresented)),
    ));
    expect(find.text('Re-presented'), findsOneWidget);
  });
}
