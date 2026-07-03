import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/constants.dart';

void main() {
  test('status value round-trips through fromValue', () {
    for (final status in ChequeStatus.values) {
      expect(ChequeStatusX.fromValue(status.value), status);
    }
  });

  test('re_presented serializes with underscore', () {
    expect(ChequeStatus.rePresented.value, 're_presented');
  });

  test('status transitions match the business rules', () {
    expect(kStatusTransitions[ChequeStatus.received], [ChequeStatus.deposited]);
    expect(kStatusTransitions[ChequeStatus.deposited],
        [ChequeStatus.cleared, ChequeStatus.bounced]);
    expect(kStatusTransitions[ChequeStatus.bounced],
        [ChequeStatus.rePresented, ChequeStatus.replaced]);
    expect(kStatusTransitions[ChequeStatus.rePresented],
        [ChequeStatus.cleared, ChequeStatus.bounced]);
    expect(kStatusTransitions[ChequeStatus.cleared], isEmpty);
    expect(kStatusTransitions[ChequeStatus.replaced], isEmpty);
  });

  test('site constants', () {
    expect(kSiteMogappair, 1);
    expect(kSiteMedavakkam, 4);
    expect(kSiteNames[kSiteMogappair], 'Mogappair');
    expect(kSiteNames[kSiteMedavakkam], 'Medavakkam');
  });
}
