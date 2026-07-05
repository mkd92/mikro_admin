import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/constants.dart';
import 'package:mikro_admin/shared/models/cheque.dart';

Map<String, dynamic> _baseJson({
  String status = 'received',
  String chequeDate = '2026-07-03',
  String receivedDate = '2026-07-03',
  String? depositDate,
}) => {
      'id': 1,
      'cheque_number': '100001',
      'bank_name': 'HDFC Bank',
      'branch': 'Mogappair',
      'amount': 15000.00,
      'cheque_date': chequeDate,
      'party_id': 101,
      'party_name': 'Party A',
      'invoice_refs': ['SINV-2026-001'],
      'purpose': 'Invoice Payment',
      'received_by': 'Mogappair Admin',
      'received_date': receivedDate,
      'deposit_date': depositDate,
      'clearing_date': null,
      'bounce_date': null,
      'bounce_reason': null,
      'represented': false,
      'status': status,
      'site_id': 1,
      'notes': 'Received today morning',
      'reconciled': false,
      'reconciled_date': null,
      'organization_id': 'org-1',
      'created_at': '2026-07-03T08:00:00.000Z',
      'updated_at': '2026-07-03T08:00:00.000Z',
    };

void main() {
  test('Cheque.fromJson parses required and nullable fields', () {
    final cheque = Cheque.fromJson(_baseJson());
    expect(cheque.id, 1);
    expect(cheque.chequeNumber, '100001');
    expect(cheque.amount, 15000.00);
    expect(cheque.invoiceRefs, ['SINV-2026-001']);
    expect(cheque.status, ChequeStatus.received);
    expect(cheque.depositDate, isNull);
    expect(cheque.isPdc, false);
  });

  test('Cheque.isPdc is true when cheque_date is after received_date', () {
    final cheque = Cheque.fromJson(_baseJson(
      chequeDate: '2026-07-08',
      receivedDate: '2026-07-03',
    ));
    expect(cheque.isPdc, true);
  });

  test('Cheque.toJson round-trips status as its string value', () {
    final cheque = Cheque.fromJson(_baseJson(status: 'bounced'));
    expect(cheque.toJson()['status'], 'bounced');
  });
}
