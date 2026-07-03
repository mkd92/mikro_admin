import 'package:flutter/material.dart';
import '../../core/utils/currency.dart';

class AmountText extends StatelessWidget {
  const AmountText({super.key, required this.amount, this.style});

  final num amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(formatInr(amount), style: style);
}
