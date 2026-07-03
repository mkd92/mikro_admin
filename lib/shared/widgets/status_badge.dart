import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/utils/constants.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final ChequeStatus status;

  static const _labels = {
    ChequeStatus.received: 'Received',
    ChequeStatus.deposited: 'Deposited',
    ChequeStatus.cleared: 'Cleared',
    ChequeStatus.bounced: 'Bounced',
    ChequeStatus.rePresented: 'Re-presented',
    ChequeStatus.replaced: 'Replaced',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: StatusColors.background[status],
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(
        _labels[status]!,
        style: TextStyle(
          color: StatusColors.text[status],
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}
