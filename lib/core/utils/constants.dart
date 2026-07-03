enum ChequeStatus { received, deposited, cleared, bounced, rePresented, replaced }

extension ChequeStatusX on ChequeStatus {
  String get value => switch (this) {
        ChequeStatus.received => 'received',
        ChequeStatus.deposited => 'deposited',
        ChequeStatus.cleared => 'cleared',
        ChequeStatus.bounced => 'bounced',
        ChequeStatus.rePresented => 're_presented',
        ChequeStatus.replaced => 'replaced',
      };

  static ChequeStatus fromValue(String value) =>
      ChequeStatus.values.firstWhere((s) => s.value == value);
}

const Map<ChequeStatus, List<ChequeStatus>> kStatusTransitions = {
  ChequeStatus.received: [ChequeStatus.deposited],
  ChequeStatus.deposited: [ChequeStatus.cleared, ChequeStatus.bounced],
  ChequeStatus.bounced: [ChequeStatus.rePresented, ChequeStatus.replaced],
  ChequeStatus.rePresented: [ChequeStatus.cleared, ChequeStatus.bounced],
  ChequeStatus.cleared: [],
  ChequeStatus.replaced: [],
};

const int kSiteMogappair = 1;
const int kSiteMedavakkam = 4;

const Map<int, String> kSiteNames = {
  kSiteMogappair: 'Mogappair',
  kSiteMedavakkam: 'Medavakkam',
};
