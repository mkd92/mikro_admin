import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/constants.dart';
import '../providers/site_filter_provider.dart';

class SiteFilter extends ConsumerWidget {
  const SiteFilter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(siteFilterProvider);
    return Wrap(
      spacing: 8,
      children: [
        _chip(ref, label: 'All', value: null, selected: selected),
        _chip(ref, label: 'Mogappair', value: kSiteMogappair, selected: selected),
        _chip(ref, label: 'Medavakkam', value: kSiteMedavakkam, selected: selected),
      ],
    );
  }

  Widget _chip(
    WidgetRef ref, {
    required String label,
    required int? value,
    required int? selected,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected == value,
      onSelected: (_) => ref.read(siteFilterProvider.notifier).state = value,
    );
  }
}
