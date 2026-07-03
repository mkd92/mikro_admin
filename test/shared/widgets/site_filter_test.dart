import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/constants.dart';
import 'package:mikro_admin/shared/providers/site_filter_provider.dart';
import 'package:mikro_admin/shared/widgets/site_filter.dart';

void main() {
  testWidgets('defaults to All selected', (tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: SiteFilter())),
    ));
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'All'),
    );
    expect(chip.selected, true);
  });

  testWidgets('tapping Mogappair updates siteFilterProvider', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: SiteFilter())),
    ));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Mogappair'));
    await tester.pump();

    expect(container.read(siteFilterProvider), kSiteMogappair);
  });
}
