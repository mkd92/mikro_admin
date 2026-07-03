# Flutter Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stand up the Flutter project skeleton for the mikro Cheque Tracker — project scaffold, currency/date utilities, data models, theme, shared widgets, Supabase client wiring, auth (login + redirect guard), and the app shell (sidebar + top bar) — so later phases (Dashboard, Inward Register, Add/Edit Cheque, PDC Calendar, Reports) can be built on top of a working, tested base.

**Architecture:** Flutter web-first app using Riverpod for state, go_router for navigation, and supabase_flutter for auth/data. Business logic (redirect rules, config resolution, formatters) is extracted into pure functions so it's unit-testable without touching Supabase's platform channels; repositories are hidden behind small interfaces so Riverpod tests can override them with fakes instead of hitting a network.

**Tech Stack:** Flutter (stable channel, currently 3.44.4) · flutter_riverpod · go_router · supabase_flutter · intl · flutter_lints (dev)

## Global Constraints

- Formatting: `intl` package, `en_IN` locale, ₹ symbol with Indian digit grouping (e.g. `₹1,20,000.00`), dates as `dd-MM-yyyy`.
- Working day calculation: Sundays skipped, Saturdays count as working days.
- Branding tokens (exact hex from spec):
  - Primary red `#E8312A`, Success green `#3A7D44`
  - Background `#F8F9FA`, Surface `#FFFFFF`, Border `#E5E7EB`
  - Text primary `#1A1A1A`, Text secondary `#6B7280`
  - Font `Inter`, border radius 8px (cards) / 24px (pills)
- Status badge colours (background / text hex):
  - received `#F3F4F6` / `#374151`
  - deposited `#FEF3C7` / `#92400E`
  - cleared `#D1FAE5` / `#065F46`
  - bounced `#FEE2E2` / `#991B1B`
  - re_presented `#DBEAFE` / `#1E40AF`
  - replaced `#F3F4F6` / `#374151`
- Valid status transitions: `received→deposited`, `deposited→cleared`, `deposited→bounced`, `bounced→re_presented`, `bounced→replaced`, `re_presented→cleared`, `re_presented→bounced`.
- Never hardcode Supabase keys — read from `--dart-define` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`).
- Single Supabase client for the whole app — no second HTTP client.

---

## File Map

| File | Action | Purpose |
|---|---|---|
| `pubspec.yaml` | Create (via `flutter create`) then modify | Dependencies |
| `lib/core/utils/currency.dart` | Create | ₹ Indian-grouped currency formatting |
| `lib/core/utils/date.dart` | Create | `dd-MM-yyyy` formatting + working-day math |
| `lib/core/utils/constants.dart` | Create | `ChequeStatus` enum, transitions map, site IDs |
| `lib/shared/models/profile.dart` | Create | `Profile` model |
| `lib/shared/models/status_log_entry.dart` | Create | `StatusLogEntry` model |
| `lib/shared/models/cheque.dart` | Create | `Cheque` model |
| `lib/core/theme.dart` | Create | `AppColors`, `StatusColors`, `buildAppTheme()` |
| `lib/shared/widgets/status_badge.dart` | Create | Coloured status pill |
| `lib/shared/widgets/amount_text.dart` | Create | ₹-formatted text widget |
| `lib/shared/providers/site_filter_provider.dart` | Create | Global site selection state |
| `lib/shared/widgets/site_filter.dart` | Create | All/Mogappair/Medavakkam chip row |
| `lib/shared/widgets/empty_state.dart` | Create | Empty-list placeholder |
| `lib/core/supabase_client.dart` | Create | Config resolution + Supabase singleton |
| `lib/features/auth/auth_repository.dart` | Create | `AuthRepository` interface + Supabase impl |
| `lib/features/auth/auth_provider.dart` | Create | Riverpod providers/controller for auth |
| `lib/features/auth/login_screen.dart` | Create | Login UI |
| `lib/core/router.dart` | Create | `authRedirect()` pure function + `GoRouterRefreshStream` |
| `lib/shared/providers/profile_provider.dart` | Create | `ProfileRepository` + `profileProvider` |
| `lib/shared/widgets/app_shell.dart` | Create | Sidebar + top bar layout |
| `lib/main.dart` | Modify | Wire everything, build `GoRouter`, run app |

---

### Task 1: Scaffold the Flutter project

**Files:**
- Create: entire default Flutter project at repo root (`D:\mikro_admin`)
- Modify: `pubspec.yaml`

**Interfaces:**
- Produces: a buildable Flutter project with `flutter_riverpod`, `go_router`, `supabase_flutter`, `intl` as dependencies, `flutter_lints` as dev dependency.

- [ ] **Step 1: Create the Flutter project in place**

Run in `D:\mikro_admin`:

```powershell
flutter create --platforms=web,android --org com.banyam.mikro --project-name mikro_admin .
```

This adds `lib/`, `pubspec.yaml`, `analysis_options.yaml`, `web/`, `android/`, `test/` etc. without touching `docs/` or `.claude/`.

- [ ] **Step 2: Add dependencies**

Run:

```powershell
flutter pub add flutter_riverpod go_router supabase_flutter intl
```

- [ ] **Step 3: Verify the default template builds and analyzes clean**

Run:

```powershell
flutter analyze
flutter test
```

Expected: `flutter analyze` reports "No issues found!" and `flutter test` passes the default `widget_test.dart` (delete `test/widget_test.dart` first — it tests the default counter app, which no longer applies once we replace `main.dart` later; deleting now avoids a stale failing test).

```powershell
Remove-Item test/widget_test.dart
```

- [ ] **Step 4: Commit**

```powershell
git add -A
git commit -m "chore: scaffold Flutter project with core dependencies"
```

---

### Task 2: Currency formatting utility

**Files:**
- Create: `lib/core/utils/currency.dart`
- Test: `test/core/utils/currency_test.dart`

**Interfaces:**
- Produces: `String formatInr(num amount)`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/utils/currency_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/currency.dart';

void main() {
  group('formatInr', () {
    test('formats small amounts with two decimals', () {
      expect(formatInr(15000), '₹15,000.00');
    });

    test('applies Indian digit grouping for lakhs', () {
      expect(formatInr(120000), '₹1,20,000.00');
    });

    test('applies Indian digit grouping for higher values', () {
      expect(formatInr(1234567.89), '₹12,34,567.89');
    });

    test('formats zero', () {
      expect(formatInr(0), '₹0.00');
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/utils/currency_test.dart`
Expected: FAIL — `currency.dart` doesn't exist / `formatInr` undefined.

- [ ] **Step 3: Implement**

```dart
// lib/core/utils/currency.dart
import 'package:intl/intl.dart';

final _inrFormatter = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

String formatInr(num amount) => _inrFormatter.format(amount);
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/utils/currency_test.dart`
Expected: PASS (4/4)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/utils/currency.dart test/core/utils/currency_test.dart
git commit -m "feat: add INR currency formatter"
```

---

### Task 3: Date utilities (formatting + working-day math)

**Files:**
- Create: `lib/core/utils/date.dart`
- Test: `test/core/utils/date_test.dart`

**Interfaces:**
- Produces: `String formatDdMmYyyy(DateTime date)`, `bool isWorkingDay(DateTime date)`, `int workingDaysBetween(DateTime from, DateTime to)`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/utils/date_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/date.dart';

void main() {
  group('formatDdMmYyyy', () {
    test('formats date as dd-MM-yyyy', () {
      expect(formatDdMmYyyy(DateTime(2026, 7, 3)), '03-07-2026');
    });
  });

  group('isWorkingDay', () {
    test('Sunday is not a working day', () {
      expect(isWorkingDay(DateTime(2026, 6, 28)), false); // Sunday
    });

    test('Saturday counts as a working day', () {
      expect(isWorkingDay(DateTime(2026, 6, 27)), true); // Saturday
    });

    test('weekday counts as a working day', () {
      expect(isWorkingDay(DateTime(2026, 7, 3)), true); // Friday
    });
  });

  group('workingDaysBetween', () {
    test('3 working days between Tue 2026-06-30 and Fri 2026-07-03', () {
      // Received Tue, "today" Fri -> Wed, Thu, Fri = 3 working days old
      expect(
        workingDaysBetween(DateTime(2026, 6, 30), DateTime(2026, 7, 3)),
        3,
      );
    });

    test('6 working days between Fri 2026-06-26 and Fri 2026-07-03, Sunday excluded', () {
      // Sat(1) Sun(skip) Mon(2) Tue(3) Wed(4) Thu(5) Fri(6)
      expect(
        workingDaysBetween(DateTime(2026, 6, 26), DateTime(2026, 7, 3)),
        6,
      );
    });

    test('same day is 0 working days apart', () {
      expect(
        workingDaysBetween(DateTime(2026, 7, 3), DateTime(2026, 7, 3)),
        0,
      );
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/utils/date_test.dart`
Expected: FAIL — `date.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/core/utils/date.dart
import 'package:intl/intl.dart';

final _ddMmYyyy = DateFormat('dd-MM-yyyy');

String formatDdMmYyyy(DateTime date) => _ddMmYyyy.format(date);

bool isWorkingDay(DateTime date) => date.weekday != DateTime.sunday;

/// Number of working days strictly after [from] up to and including [to].
/// Assumes [to] is on or after [from]. Sundays are skipped; Saturdays count.
int workingDaysBetween(DateTime from, DateTime to) {
  var cursor = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day);
  var count = 0;
  while (cursor.isBefore(end)) {
    cursor = cursor.add(const Duration(days: 1));
    if (isWorkingDay(cursor)) count++;
  }
  return count;
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/utils/date_test.dart`
Expected: PASS (7/7)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/utils/date.dart test/core/utils/date_test.dart
git commit -m "feat: add date formatting and working-day utilities"
```

---

### Task 4: Status enum, transitions map, site constants

**Files:**
- Create: `lib/core/utils/constants.dart`
- Test: `test/core/utils/constants_test.dart`

**Interfaces:**
- Produces: `enum ChequeStatus`, `extension ChequeStatusX` (`.value` getter, `ChequeStatusX.fromValue(String)`), `const Map<ChequeStatus, List<ChequeStatus>> kStatusTransitions`, `const int kSiteMogappair = 1`, `const int kSiteMedavakkam = 4`, `const Map<int, String> kSiteNames`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/utils/constants_test.dart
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/utils/constants_test.dart`
Expected: FAIL — `constants.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/core/utils/constants.dart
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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/utils/constants_test.dart`
Expected: PASS (4/4)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/utils/constants.dart test/core/utils/constants_test.dart
git commit -m "feat: add cheque status enum, transitions map, and site constants"
```

---

### Task 5: Data models — Profile, StatusLogEntry, Cheque

**Files:**
- Create: `lib/shared/models/profile.dart`
- Create: `lib/shared/models/status_log_entry.dart`
- Create: `lib/shared/models/cheque.dart`
- Test: `test/shared/models/profile_test.dart`
- Test: `test/shared/models/status_log_entry_test.dart`
- Test: `test/shared/models/cheque_test.dart`

**Interfaces:**
- Consumes: `ChequeStatus`, `ChequeStatusX` from Task 4 (`lib/core/utils/constants.dart`)
- Produces: `Profile.fromJson`/`toJson`, `StatusLogEntry.fromJson`, `Cheque.fromJson`/`toJson`, `Cheque.isPdc` getter

- [ ] **Step 1: Write the failing tests**

```dart
// test/shared/models/profile_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/profile.dart';

void main() {
  test('Profile round-trips through fromJson/toJson', () {
    final json = {
      'id': '00000000-0000-0000-0000-000000000001',
      'full_name': 'Mogappair Admin',
      'preferred_site_id': 1,
    };
    final profile = Profile.fromJson(json);
    expect(profile.id, '00000000-0000-0000-0000-000000000001');
    expect(profile.fullName, 'Mogappair Admin');
    expect(profile.preferredSiteId, 1);
    expect(profile.toJson(), json);
  });

  test('Profile handles null preferredSiteId (All sites)', () {
    final profile = Profile.fromJson({
      'id': 'u1',
      'full_name': 'Someone',
      'preferred_site_id': null,
    });
    expect(profile.preferredSiteId, isNull);
  });
}
```

```dart
// test/shared/models/status_log_entry_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/status_log_entry.dart';

void main() {
  test('StatusLogEntry.fromJson parses all fields', () {
    final entry = StatusLogEntry.fromJson({
      'id': 1,
      'cheque_id': 100010,
      'old_status': 'deposited',
      'new_status': 'bounced',
      'changed_by': 'user-1',
      'changed_by_name': 'Mogappair Admin',
      'changed_at': '2026-06-22T10:00:00.000Z',
      'remark': null,
    });
    expect(entry.id, 1);
    expect(entry.chequeId, 100010);
    expect(entry.oldStatus, 'deposited');
    expect(entry.newStatus, 'bounced');
    expect(entry.changedByName, 'Mogappair Admin');
    expect(entry.changedAt, DateTime.parse('2026-06-22T10:00:00.000Z'));
    expect(entry.remark, isNull);
  });

  test('StatusLogEntry.fromJson handles null old_status (first status)', () {
    final entry = StatusLogEntry.fromJson({
      'id': 2,
      'cheque_id': 100001,
      'old_status': null,
      'new_status': 'received',
      'changed_by': null,
      'changed_by_name': null,
      'changed_at': '2026-07-03T08:00:00.000Z',
      'remark': null,
    });
    expect(entry.oldStatus, isNull);
  });
}
```

```dart
// test/shared/models/cheque_test.dart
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/shared/models/`
Expected: FAIL — none of the model files exist yet.

- [ ] **Step 3: Implement Profile**

```dart
// lib/shared/models/profile.dart
class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.preferredSiteId,
  });

  final String id;
  final String fullName;
  final int? preferredSiteId;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'] as String,
        fullName: json['full_name'] as String,
        preferredSiteId: json['preferred_site_id'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'preferred_site_id': preferredSiteId,
      };
}
```

- [ ] **Step 4: Implement StatusLogEntry**

```dart
// lib/shared/models/status_log_entry.dart
class StatusLogEntry {
  const StatusLogEntry({
    required this.id,
    required this.chequeId,
    this.oldStatus,
    required this.newStatus,
    this.changedBy,
    this.changedByName,
    required this.changedAt,
    this.remark,
  });

  final int id;
  final int chequeId;
  final String? oldStatus;
  final String newStatus;
  final String? changedBy;
  final String? changedByName;
  final DateTime changedAt;
  final String? remark;

  factory StatusLogEntry.fromJson(Map<String, dynamic> json) => StatusLogEntry(
        id: json['id'] as int,
        chequeId: json['cheque_id'] as int,
        oldStatus: json['old_status'] as String?,
        newStatus: json['new_status'] as String,
        changedBy: json['changed_by'] as String?,
        changedByName: json['changed_by_name'] as String?,
        changedAt: DateTime.parse(json['changed_at'] as String),
        remark: json['remark'] as String?,
      );
}
```

- [ ] **Step 5: Implement Cheque**

```dart
// lib/shared/models/cheque.dart
import '../../core/utils/constants.dart';

class Cheque {
  const Cheque({
    required this.id,
    required this.chequeNumber,
    required this.bankName,
    this.branch,
    required this.amount,
    required this.chequeDate,
    required this.partyId,
    required this.partyName,
    this.invoiceRefs = const [],
    this.purpose,
    required this.receivedBy,
    required this.receivedDate,
    this.depositDate,
    this.clearingDate,
    this.bounceDate,
    this.bounceReason,
    this.represented = false,
    required this.status,
    required this.siteId,
    this.notes,
    this.reconciled = false,
    this.reconciledDate,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String chequeNumber;
  final String bankName;
  final String? branch;
  final double amount;
  final DateTime chequeDate;
  final int partyId;
  final String partyName;
  final List<String> invoiceRefs;
  final String? purpose;
  final String receivedBy;
  final DateTime receivedDate;
  final DateTime? depositDate;
  final DateTime? clearingDate;
  final DateTime? bounceDate;
  final String? bounceReason;
  final bool represented;
  final ChequeStatus status;
  final int siteId;
  final String? notes;
  final bool reconciled;
  final DateTime? reconciledDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPdc => chequeDate.isAfter(receivedDate);

  static DateTime? _parseNullableDate(dynamic value) =>
      value == null ? null : DateTime.parse(value as String);

  factory Cheque.fromJson(Map<String, dynamic> json) => Cheque(
        id: json['id'] as int,
        chequeNumber: json['cheque_number'] as String,
        bankName: json['bank_name'] as String,
        branch: json['branch'] as String?,
        amount: (json['amount'] as num).toDouble(),
        chequeDate: DateTime.parse(json['cheque_date'] as String),
        partyId: json['party_id'] as int,
        partyName: json['party_name'] as String,
        invoiceRefs: (json['invoice_refs'] as List?)
                ?.map((e) => e as String)
                .toList() ??
            const [],
        purpose: json['purpose'] as String?,
        receivedBy: json['received_by'] as String,
        receivedDate: DateTime.parse(json['received_date'] as String),
        depositDate: _parseNullableDate(json['deposit_date']),
        clearingDate: _parseNullableDate(json['clearing_date']),
        bounceDate: _parseNullableDate(json['bounce_date']),
        bounceReason: json['bounce_reason'] as String?,
        represented: json['represented'] as bool? ?? false,
        status: ChequeStatusX.fromValue(json['status'] as String),
        siteId: json['site_id'] as int,
        notes: json['notes'] as String?,
        reconciled: json['reconciled'] as bool? ?? false,
        reconciledDate: _parseNullableDate(json['reconciled_date']),
        createdAt: DateTime.parse(json['created_at'] as String),
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cheque_number': chequeNumber,
        'bank_name': bankName,
        'branch': branch,
        'amount': amount,
        'cheque_date': chequeDate.toIso8601String().split('T').first,
        'party_id': partyId,
        'party_name': partyName,
        'invoice_refs': invoiceRefs,
        'purpose': purpose,
        'received_by': receivedBy,
        'received_date': receivedDate.toIso8601String().split('T').first,
        'deposit_date': depositDate?.toIso8601String().split('T').first,
        'clearing_date': clearingDate?.toIso8601String().split('T').first,
        'bounce_date': bounceDate?.toIso8601String().split('T').first,
        'bounce_reason': bounceReason,
        'represented': represented,
        'status': status.value,
        'site_id': siteId,
        'notes': notes,
        'reconciled': reconciled,
        'reconciled_date': reconciledDate?.toIso8601String().split('T').first,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}
```

- [ ] **Step 6: Run tests to verify they pass**

Run: `flutter test test/shared/models/`
Expected: PASS (7/7)

- [ ] **Step 7: Commit**

```powershell
git add lib/shared/models test/shared/models
git commit -m "feat: add Profile, StatusLogEntry, and Cheque models"
```

---

### Task 6: App theme (colors, status colors, ThemeData)

**Files:**
- Create: `lib/core/theme.dart`
- Test: `test/core/theme_test.dart`

**Interfaces:**
- Consumes: `ChequeStatus` from Task 4
- Produces: `class AppColors` (static Color constants), `class StatusColors` (`background`/`text` maps keyed by `ChequeStatus`), `ThemeData buildAppTheme()`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/theme_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/theme.dart';
import 'package:mikro_admin/core/utils/constants.dart';

void main() {
  test('AppColors match the brand tokens', () {
    expect(AppColors.primaryRed, const Color(0xFFE8312A));
    expect(AppColors.successGreen, const Color(0xFF3A7D44));
    expect(AppColors.background, const Color(0xFFF8F9FA));
    expect(AppColors.surface, const Color(0xFFFFFFFF));
    expect(AppColors.border, const Color(0xFFE5E7EB));
    expect(AppColors.textPrimary, const Color(0xFF1A1A1A));
    expect(AppColors.textSecondary, const Color(0xFF6B7280));
  });

  test('StatusColors cover every status with correct hex', () {
    expect(StatusColors.background[ChequeStatus.received], const Color(0xFFF3F4F6));
    expect(StatusColors.text[ChequeStatus.received], const Color(0xFF374151));
    expect(StatusColors.background[ChequeStatus.deposited], const Color(0xFFFEF3C7));
    expect(StatusColors.text[ChequeStatus.deposited], const Color(0xFF92400E));
    expect(StatusColors.background[ChequeStatus.cleared], const Color(0xFFD1FAE5));
    expect(StatusColors.text[ChequeStatus.cleared], const Color(0xFF065F46));
    expect(StatusColors.background[ChequeStatus.bounced], const Color(0xFFFEE2E2));
    expect(StatusColors.text[ChequeStatus.bounced], const Color(0xFF991B1B));
    expect(StatusColors.background[ChequeStatus.rePresented], const Color(0xFFDBEAFE));
    expect(StatusColors.text[ChequeStatus.rePresented], const Color(0xFF1E40AF));
    expect(StatusColors.background[ChequeStatus.replaced], const Color(0xFFF3F4F6));
    expect(StatusColors.text[ChequeStatus.replaced], const Color(0xFF374151));
  });

  test('buildAppTheme uses brand primary and background', () {
    final theme = buildAppTheme();
    expect(theme.colorScheme.primary, AppColors.primaryRed);
    expect(theme.scaffoldBackgroundColor, AppColors.background);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/theme_test.dart`
Expected: FAIL — `theme.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/core/theme.dart
import 'package:flutter/material.dart';
import 'utils/constants.dart';

class AppColors {
  static const primaryRed = Color(0xFFE8312A);
  static const successGreen = Color(0xFF3A7D44);
  static const background = Color(0xFFF8F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE5E7EB);
  static const textPrimary = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B7280);
}

class StatusColors {
  static const Map<ChequeStatus, Color> background = {
    ChequeStatus.received: Color(0xFFF3F4F6),
    ChequeStatus.deposited: Color(0xFFFEF3C7),
    ChequeStatus.cleared: Color(0xFFD1FAE5),
    ChequeStatus.bounced: Color(0xFFFEE2E2),
    ChequeStatus.rePresented: Color(0xFFDBEAFE),
    ChequeStatus.replaced: Color(0xFFF3F4F6),
  };

  static const Map<ChequeStatus, Color> text = {
    ChequeStatus.received: Color(0xFF374151),
    ChequeStatus.deposited: Color(0xFF92400E),
    ChequeStatus.cleared: Color(0xFF065F46),
    ChequeStatus.bounced: Color(0xFF991B1B),
    ChequeStatus.rePresented: Color(0xFF1E40AF),
    ChequeStatus.replaced: Color(0xFF374151),
  };
}

ThemeData buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.primaryRed,
    primary: AppColors.primaryRed,
    surface: AppColors.surface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'Inter',
    cardTheme: CardThemeData(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/theme_test.dart`
Expected: PASS (3/3)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/theme.dart test/core/theme_test.dart
git commit -m "feat: add app theme with brand colors and status colors"
```

---

### Task 7: Shared widgets — StatusBadge, AmountText, EmptyState

**Files:**
- Create: `lib/shared/widgets/status_badge.dart`
- Create: `lib/shared/widgets/amount_text.dart`
- Create: `lib/shared/widgets/empty_state.dart`
- Test: `test/shared/widgets/status_badge_test.dart`
- Test: `test/shared/widgets/amount_text_test.dart`
- Test: `test/shared/widgets/empty_state_test.dart`

**Interfaces:**
- Consumes: `ChequeStatus` (Task 4), `StatusColors` (Task 6), `formatInr` (Task 2), `AppColors` (Task 6)
- Produces: `StatusBadge({required ChequeStatus status})`, `AmountText({required num amount, TextStyle? style})`, `EmptyState({required String message, IconData icon})`

- [ ] **Step 1: Write the failing tests**

```dart
// test/shared/widgets/status_badge_test.dart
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
```

```dart
// test/shared/widgets/amount_text_test.dart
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
```

```dart
// test/shared/widgets/empty_state_test.dart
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/shared/widgets/status_badge_test.dart test/shared/widgets/amount_text_test.dart test/shared/widgets/empty_state_test.dart`
Expected: FAIL — none of the widget files exist yet.

- [ ] **Step 3: Implement StatusBadge**

```dart
// lib/shared/widgets/status_badge.dart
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
```

- [ ] **Step 4: Implement AmountText**

```dart
// lib/shared/widgets/amount_text.dart
import 'package:flutter/material.dart';
import '../../core/utils/currency.dart';

class AmountText extends StatelessWidget {
  const AmountText({super.key, required this.amount, this.style});

  final num amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(formatInr(amount), style: style);
}
```

- [ ] **Step 5: Implement EmptyState**

```dart
// lib/shared/widgets/empty_state.dart
import 'package:flutter/material.dart';
import '../../core/theme.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.textSecondary),
          const SizedBox(height: 12),
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: Run tests to verify they pass**

Run: `flutter test test/shared/widgets/status_badge_test.dart test/shared/widgets/amount_text_test.dart test/shared/widgets/empty_state_test.dart`
Expected: PASS (3/3)

- [ ] **Step 7: Commit**

```powershell
git add lib/shared/widgets/status_badge.dart lib/shared/widgets/amount_text.dart lib/shared/widgets/empty_state.dart test/shared/widgets/status_badge_test.dart test/shared/widgets/amount_text_test.dart test/shared/widgets/empty_state_test.dart
git commit -m "feat: add StatusBadge, AmountText, and EmptyState widgets"
```

---

### Task 8: Site filter provider + widget

**Files:**
- Create: `lib/shared/providers/site_filter_provider.dart`
- Create: `lib/shared/widgets/site_filter.dart`
- Test: `test/shared/widgets/site_filter_test.dart`

**Interfaces:**
- Consumes: `kSiteMogappair`, `kSiteMedavakkam` (Task 4)
- Produces: `final siteFilterProvider = StateProvider<int?>(...)`, `class SiteFilter extends ConsumerWidget`

- [ ] **Step 1: Write the failing test**

```dart
// test/shared/widgets/site_filter_test.dart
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/shared/widgets/site_filter_test.dart`
Expected: FAIL — files don't exist.

- [ ] **Step 3: Implement the provider**

```dart
// lib/shared/providers/site_filter_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// null = "All sites"
final siteFilterProvider = StateProvider<int?>((ref) => null);
```

- [ ] **Step 4: Implement the widget**

```dart
// lib/shared/widgets/site_filter.dart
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
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/shared/widgets/site_filter_test.dart`
Expected: PASS (2/2)

- [ ] **Step 6: Commit**

```powershell
git add lib/shared/providers/site_filter_provider.dart lib/shared/widgets/site_filter.dart test/shared/widgets/site_filter_test.dart
git commit -m "feat: add site filter provider and chip widget"
```

---

### Task 9: Supabase client config resolution + singleton

**Files:**
- Create: `lib/core/supabase_client.dart`
- Test: `test/core/supabase_client_test.dart`

**Interfaces:**
- Produces: `class SupabaseConfig { final String url; final String anonKey; }`, `SupabaseConfig resolveSupabaseConfig({required String url, required String anonKey})`, `class AppSupabase { static Future<void> init(); static SupabaseClient get client; }`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/supabase_client_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/supabase_client.dart';

void main() {
  group('resolveSupabaseConfig', () {
    test('returns a config when both values are provided', () {
      final config = resolveSupabaseConfig(
        url: 'https://example.supabase.co',
        anonKey: 'anon-key-123',
      );
      expect(config.url, 'https://example.supabase.co');
      expect(config.anonKey, 'anon-key-123');
    });

    test('throws when url is empty', () {
      expect(
        () => resolveSupabaseConfig(url: '', anonKey: 'anon-key-123'),
        throwsArgumentError,
      );
    });

    test('throws when anonKey is empty', () {
      expect(
        () => resolveSupabaseConfig(url: 'https://example.supabase.co', anonKey: ''),
        throwsArgumentError,
      );
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/supabase_client_test.dart`
Expected: FAIL — `supabase_client.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/core/supabase_client.dart
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.anonKey});

  final String url;
  final String anonKey;
}

SupabaseConfig resolveSupabaseConfig({
  required String url,
  required String anonKey,
}) {
  if (url.isEmpty || anonKey.isEmpty) {
    throw ArgumentError(
      'SUPABASE_URL and SUPABASE_ANON_KEY must be provided via --dart-define',
    );
  }
  return SupabaseConfig(url: url, anonKey: anonKey);
}

class AppSupabase {
  static Future<void> init() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    final config = resolveSupabaseConfig(url: url, anonKey: anonKey);
    await Supabase.initialize(url: config.url, anonKey: config.anonKey);
  }

  static SupabaseClient get client => Supabase.instance.client;
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/supabase_client_test.dart`
Expected: PASS (3/3)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/supabase_client.dart test/core/supabase_client_test.dart
git commit -m "feat: add Supabase config resolution and client singleton"
```

---

### Task 10: Auth repository + Riverpod auth providers

**Files:**
- Create: `lib/features/auth/auth_repository.dart`
- Create: `lib/features/auth/auth_provider.dart`
- Test: `test/features/auth/auth_provider_test.dart`

**Interfaces:**
- Consumes: `AppSupabase.client` (Task 9)
- Produces: `abstract class AuthRepository { Stream<bool> get isSignedInChanges; bool get isSignedIn; Future<String?> signIn({required String email, required String password}); Future<void> signOut(); }`, `class SupabaseAuthRepository implements AuthRepository`, `final authRepositoryProvider = Provider<AuthRepository>(...)`, `final authStateProvider = StreamProvider<bool>(...)`, `class AuthController extends StateNotifier<AsyncValue<void>>` with `Future<void> signIn({required String email, required String password})`, `final authControllerProvider = StateNotifierProvider<AuthController, AsyncValue<void>>(...)`

- [ ] **Step 1: Write the failing test**

```dart
// test/features/auth/auth_provider_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  String? errorToReturn;
  String? lastEmail;
  String? lastPassword;

  @override
  Stream<bool> get isSignedInChanges => const Stream.empty();

  @override
  bool get isSignedIn => false;

  @override
  Future<String?> signIn({required String email, required String password}) async {
    lastEmail = email;
    lastPassword = password;
    return errorToReturn;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  test('signIn success sets state to data(null)', () async {
    final fake = FakeAuthRepository();
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signIn(
          email: 'admin@mikro.test',
          password: 'password123',
        );

    expect(container.read(authControllerProvider), const AsyncValue<void>.data(null));
    expect(fake.lastEmail, 'admin@mikro.test');
    expect(fake.lastPassword, 'password123');
  });

  test('signIn failure sets state to error with the repository message', () async {
    final fake = FakeAuthRepository()..errorToReturn = 'Invalid login credentials';
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signIn(
          email: 'admin@mikro.test',
          password: 'wrong',
        );

    final state = container.read(authControllerProvider);
    expect(state.hasError, true);
    expect(state.error, 'Invalid login credentials');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/auth/auth_provider_test.dart`
Expected: FAIL — files don't exist.

- [ ] **Step 3: Implement the repository**

```dart
// lib/features/auth/auth_repository.dart
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRepository {
  Stream<bool> get isSignedInChanges;
  bool get isSignedIn;
  Future<String?> signIn({required String email, required String password});
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<bool> get isSignedInChanges =>
      _client.auth.onAuthStateChange.map((state) => state.session != null);

  @override
  bool get isSignedIn => _client.auth.currentSession != null;

  @override
  Future<String?> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
```

- [ ] **Step 4: Implement the providers/controller**

```dart
// lib/features/auth/auth_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/supabase_client.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(AppSupabase.client);
});

final authStateProvider = StreamProvider<bool>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.isSignedInChanges;
});

class AuthController extends StateNotifier<AsyncValue<void>> {
  AuthController(this._repo) : super(const AsyncValue.data(null));

  final AuthRepository _repo;

  Future<void> signIn({required String email, required String password}) async {
    state = const AsyncValue.loading();
    final error = await _repo.signIn(email: email, password: password);
    state = error == null
        ? const AsyncValue.data(null)
        : AsyncValue.error(error, StackTrace.current);
  }

  Future<void> signOut() => _repo.signOut();
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<void>>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/features/auth/auth_provider_test.dart`
Expected: PASS (2/2)

- [ ] **Step 6: Commit**

```powershell
git add lib/features/auth/auth_repository.dart lib/features/auth/auth_provider.dart test/features/auth/auth_provider_test.dart
git commit -m "feat: add auth repository and Riverpod auth providers"
```

---

### Task 11: Login screen

**Files:**
- Create: `lib/features/auth/login_screen.dart`
- Test: `test/features/auth/login_screen_test.dart`

**Interfaces:**
- Consumes: `authControllerProvider`, `authRepositoryProvider` (Task 10), `AppColors` (Task 6)
- Produces: `class LoginScreen extends ConsumerStatefulWidget`

- [ ] **Step 1: Write the failing test**

```dart
// test/features/auth/login_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';
import 'package:mikro_admin/features/auth/login_screen.dart';

class FakeAuthRepository implements AuthRepository {
  String? errorToReturn;
  String? lastEmail;
  String? lastPassword;

  @override
  Stream<bool> get isSignedInChanges => const Stream.empty();

  @override
  bool get isSignedIn => false;

  @override
  Future<String?> signIn({required String email, required String password}) async {
    lastEmail = email;
    lastPassword = password;
    return errorToReturn;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('submitting valid credentials calls signIn with entered values',
      (tester) async {
    final fake = FakeAuthRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: LoginScreen()),
    ));

    await tester.enterText(find.byKey(const Key('login_email_field')), 'admin@mikro.test');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'password123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(fake.lastEmail, 'admin@mikro.test');
    expect(fake.lastPassword, 'password123');
  });

  testWidgets('shows the repository error message on failed sign-in', (tester) async {
    final fake = FakeAuthRepository()..errorToReturn = 'Invalid login credentials';
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: LoginScreen()),
    ));

    await tester.enterText(find.byKey(const Key('login_email_field')), 'admin@mikro.test');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'wrong');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid login credentials'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/auth/login_screen_test.dart`
Expected: FAIL — `login_screen.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/features/auth/login_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import 'auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'mikro',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryRed,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    key: const Key('login_email_field'),
                    controller: _emailController,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('login_password_field'),
                    controller: _passwordController,
                    decoration: const InputDecoration(labelText: 'Password'),
                    obscureText: true,
                  ),
                  const SizedBox(height: 20),
                  if (authState.hasError)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        authState.error.toString(),
                        style: const TextStyle(color: AppColors.primaryRed),
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: authState.isLoading ? null : _submit,
                      child: authState.isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Sign in'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _submit() {
    ref.read(authControllerProvider.notifier).signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/auth/login_screen_test.dart`
Expected: PASS (2/2)

- [ ] **Step 5: Commit**

```powershell
git add lib/features/auth/login_screen.dart test/features/auth/login_screen_test.dart
git commit -m "feat: add login screen"
```

---

### Task 12: Router redirect logic + refresh stream

**Files:**
- Create: `lib/core/router.dart`
- Test: `test/core/router_test.dart`

**Interfaces:**
- Produces: `String? authRedirect({required bool isLoggedIn, required String location})`, `class GoRouterRefreshStream extends ChangeNotifier`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/router_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/router.dart';

void main() {
  group('authRedirect', () {
    test('redirects to /login when not logged in and not already there', () {
      expect(
        authRedirect(isLoggedIn: false, location: '/inward'),
        '/login',
      );
    });

    test('does not redirect when not logged in and already on /login', () {
      expect(authRedirect(isLoggedIn: false, location: '/login'), isNull);
    });

    test('redirects logged-in users away from /login to /', () {
      expect(authRedirect(isLoggedIn: true, location: '/login'), '/');
    });

    test('does not redirect logged-in users on other routes', () {
      expect(authRedirect(isLoggedIn: true, location: '/inward'), isNull);
    });
  });

  group('GoRouterRefreshStream', () {
    test('notifies listeners once immediately and again on each stream event', () async {
      final controller = StreamController<bool>();
      final notifications = <void>[];
      final refresh = GoRouterRefreshStream(controller.stream);
      refresh.addListener(() => notifications.add(null));

      // The immediate notification happens synchronously in the constructor,
      // before the listener above was attached, so we only assert on stream events.
      controller.add(true);
      await Future<void>.delayed(Duration.zero);
      controller.add(false);
      await Future<void>.delayed(Duration.zero);

      expect(notifications.length, 2);

      await controller.close();
      refresh.dispose();
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/router_test.dart`
Expected: FAIL — `router.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/core/router.dart
import 'dart:async';

import 'package:flutter/foundation.dart';

/// Returns the path to redirect to, or null if [location] is already valid.
String? authRedirect({required bool isLoggedIn, required String location}) {
  final isLoggingIn = location == '/login';
  if (!isLoggedIn && !isLoggingIn) return '/login';
  if (isLoggedIn && isLoggingIn) return '/';
  return null;
}

/// Bridges a Stream into a Listenable so GoRouter can refresh its redirect
/// logic whenever auth state changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/router_test.dart`
Expected: PASS (5/5)

- [ ] **Step 5: Commit**

```powershell
git add lib/core/router.dart test/core/router_test.dart
git commit -m "feat: add auth redirect logic and router refresh stream"
```

---

### Task 13: Profile repository + provider

**Files:**
- Create: `lib/shared/providers/profile_provider.dart`
- Test: `test/shared/providers/profile_provider_test.dart`

**Interfaces:**
- Consumes: `Profile` (Task 5), `AppSupabase.client` (Task 9)
- Produces: `abstract class ProfileRepository { Future<Profile> fetchProfile(String userId); }`, `class SupabaseProfileRepository implements ProfileRepository`, `final profileRepositoryProvider = Provider<ProfileRepository>(...)`, `final currentUserIdProvider = Provider<String?>(...)`, `final profileProvider = FutureProvider<Profile?>(...)`

- [ ] **Step 1: Write the failing test**

```dart
// test/shared/providers/profile_provider_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.profile);
  final Profile profile;

  @override
  Future<Profile> fetchProfile(String userId) async => profile;
}

void main() {
  test('returns null when there is no signed-in user', () async {
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue(null),
    ]);
    addTearDown(container.dispose);

    final profile = await container.read(profileProvider.future);
    expect(profile, isNull);
  });

  test('fetches the profile for the signed-in user', () async {
    const expected = Profile(id: 'u1', fullName: 'Mogappair Admin', preferredSiteId: 1);
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository(expected)),
    ]);
    addTearDown(container.dispose);

    final profile = await container.read(profileProvider.future);
    expect(profile, expected);
  });
}
```

Note: this test requires `Profile` to support value equality. Add `==`/`hashCode` to `Profile` (Task 5's model) if not already present.

- [ ] **Step 2: Add equality to Profile**

Modify `lib/shared/models/profile.dart` — add after the constructor body:

```dart
  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.fullName == fullName &&
      other.preferredSiteId == preferredSiteId;

  @override
  int get hashCode => Object.hash(id, fullName, preferredSiteId);
```

- [ ] **Step 3: Run test to verify it fails**

Run: `flutter test test/shared/providers/profile_provider_test.dart`
Expected: FAIL — `profile_provider.dart` doesn't exist.

- [ ] **Step 4: Implement**

```dart
// lib/shared/providers/profile_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/supabase_client.dart';
import '../models/profile.dart';

abstract class ProfileRepository {
  Future<Profile> fetchProfile(String userId);
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final dynamic _client; // SupabaseClient, kept dynamic to avoid importing supabase types here

  @override
  Future<Profile> fetchProfile(String userId) async {
    final row = await _client.from('profiles').select().eq('id', userId).single();
    return Profile.fromJson(row as Map<String, dynamic>);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return SupabaseProfileRepository(AppSupabase.client);
});

final currentUserIdProvider = Provider<String?>((ref) {
  return AppSupabase.client.auth.currentUser?.id;
});

final profileProvider = FutureProvider<Profile?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  return ref.watch(profileRepositoryProvider).fetchProfile(userId);
});
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/shared/providers/profile_provider_test.dart`
Expected: PASS (2/2)

- [ ] **Step 6: Commit**

```powershell
git add lib/shared/providers/profile_provider.dart lib/shared/models/profile.dart test/shared/providers/profile_provider_test.dart
git commit -m "feat: add profile repository and provider"
```

---

### Task 14: App shell (sidebar + top bar)

**Files:**
- Create: `lib/shared/widgets/app_shell.dart`
- Test: `test/shared/widgets/app_shell_test.dart`

**Interfaces:**
- Consumes: `profileProvider` (Task 13), `SiteFilter` (Task 8), `AppColors` (Task 6), `Profile` (Task 5)
- Produces: `const kNavItems` (List of `NavItem { label, icon, path }`), `class AppShell extends ConsumerWidget` with constructor `AppShell({required String currentPath, required Widget child, required void Function(String path) onNavigate, required VoidCallback onSignOut})`

- [ ] **Step 1: Write the failing test**

```dart
// test/shared/widgets/app_shell_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';
import 'package:mikro_admin/shared/widgets/app_shell.dart';

void main() {
  testWidgets('renders nav items and highlights the current path', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Inward'), findsOneWidget);
    expect(find.text('PDC Calendar'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
  });

  testWidgets('tapping a nav item calls onNavigate with its path', (tester) async {
    String? navigatedTo;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (path) => navigatedTo = path,
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Inward'));
    await tester.pump();

    expect(navigatedTo, '/inward');
  });

  testWidgets('tapping sign out calls onSignOut', (tester) async {
    var signedOut = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () => signedOut = true,
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Sign out'));
    await tester.pump();

    expect(signedOut, true);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/shared/widgets/app_shell_test.dart`
Expected: FAIL — `app_shell.dart` doesn't exist.

- [ ] **Step 3: Implement**

```dart
// lib/shared/widgets/app_shell.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../providers/profile_provider.dart';
import 'site_filter.dart';

class NavItem {
  const NavItem({required this.label, required this.icon, required this.path});
  final String label;
  final IconData icon;
  final String path;
}

const kNavItems = [
  NavItem(label: 'Dashboard', icon: Icons.dashboard_outlined, path: '/'),
  NavItem(label: 'Inward', icon: Icons.inbox_outlined, path: '/inward'),
  NavItem(label: 'PDC Calendar', icon: Icons.calendar_month_outlined, path: '/pdc'),
  NavItem(label: 'Reports', icon: Icons.bar_chart_outlined, path: '/reports'),
];

class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.currentPath,
    required this.child,
    required this.onNavigate,
    required this.onSignOut,
  });

  final String currentPath;
  final Widget child;
  final void Function(String path) onNavigate;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(currentPath: currentPath, onNavigate: onNavigate),
          Expanded(
            child: Column(
              children: [
                _TopBar(profileAsync: profileAsync, onSignOut: onSignOut),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.currentPath, required this.onNavigate});

  final String currentPath;
  final void Function(String path) onNavigate;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 200,
      color: AppColors.surface,
      child: ListView(
        children: kNavItems.map((item) {
          final active = item.path == currentPath;
          return Container(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: active ? AppColors.primaryRed : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: ListTile(
              leading: Icon(item.icon),
              title: Text(item.label),
              onTap: () => onNavigate(item.path),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.profileAsync, required this.onSignOut});

  final AsyncValue<dynamic> profileAsync;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const SiteFilter(),
          const Spacer(),
          Text(profileAsync.value?.fullName ?? ''),
          const SizedBox(width: 16),
          TextButton(onPressed: onSignOut, child: const Text('Sign out')),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/shared/widgets/app_shell_test.dart`
Expected: PASS (3/3)

- [ ] **Step 5: Commit**

```powershell
git add lib/shared/widgets/app_shell.dart test/shared/widgets/app_shell_test.dart
git commit -m "feat: add app shell with sidebar and top bar"
```

---

### Task 15: Wire main.dart (GoRouter + ProviderScope + Supabase init)

**Files:**
- Modify: `lib/main.dart`
- Test: `test/main_smoke_test.dart`

**Interfaces:**
- Consumes: everything from Tasks 1–14
- Produces: a running app that shows `LoginScreen` when signed out and a Dashboard placeholder inside `AppShell` when signed in

- [ ] **Step 1: Write the failing smoke test**

This test builds the router directly (bypassing `AppSupabase.init`) by overriding `authStateProvider`, so it doesn't need network/platform channels.

```dart
// test/main_smoke_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mikro_admin/core/router.dart';
import 'package:mikro_admin/core/theme.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/login_screen.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';
import 'package:mikro_admin/shared/widgets/app_shell.dart';

void main() {
  testWidgets('shows LoginScreen when signed out', (tester) async {
    final router = GoRouter(
      initialLocation: '/login',
      redirect: (context, state) =>
          authRedirect(isLoggedIn: false, location: state.matchedLocation),
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
        GoRoute(
          path: '/',
          builder: (context, state) => AppShell(
            currentPath: '/',
            onNavigate: (path) => context.go(path),
            onSignOut: () {},
            child: const Center(child: Text('Dashboard')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('mikro'), findsOneWidget);
  });

  testWidgets('shows Dashboard placeholder when signed in', (tester) async {
    final router = GoRouter(
      initialLocation: '/',
      redirect: (context, state) =>
          authRedirect(isLoggedIn: true, location: state.matchedLocation),
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
        GoRoute(
          path: '/',
          builder: (context, state) => AppShell(
            currentPath: '/',
            onNavigate: (path) => context.go(path),
            onSignOut: () {},
            child: const Center(child: Text('Dashboard')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue('u1')],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/main_smoke_test.dart`
Expected: FAIL — `authRedirect`/widgets exist already from prior tasks, but this specific composition hasn't been exercised; if it unexpectedly passes, skip to Step 4 (this can happen since all the pieces already work individually — that's fine, it means integration already holds).

- [ ] **Step 3: Wire main.dart**

Note the router is built exactly once via a `Provider` (not inside a widget's `build()`), and its `redirect` callback reads auth state fresh via `ref.read` at navigation time. If the router were rebuilt on every widget `build()` instead, each auth-state change would tear down and recreate the `GoRouter` — dropping its `GoRouterRefreshStream` subscription and any in-flight navigation state.

```dart
// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/router.dart';
import 'core/supabase_client.dart';
import 'core/theme.dart';
import 'features/auth/auth_provider.dart';
import 'features/auth/login_screen.dart';
import 'shared/widgets/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSupabase.init();
  runApp(const ProviderScope(child: MikroApp()));
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: GoRouterRefreshStream(ref.watch(authStateProvider.stream)),
    redirect: (context, state) {
      final isLoggedIn = ref.read(authStateProvider).valueOrNull ?? false;
      return authRedirect(isLoggedIn: isLoggedIn, location: state.matchedLocation);
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) => AppShell(
            currentPath: '/',
            onNavigate: (path) => context.go(path),
            onSignOut: () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Center(child: Text('Dashboard — coming in the next phase')),
          ),
        ),
      ),
    ],
  );
});

class MikroApp extends ConsumerWidget {
  const MikroApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'mikro Cheque Tracker',
      theme: buildAppTheme(),
      routerConfig: router,
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/main_smoke_test.dart`
Expected: PASS (2/2)

- [ ] **Step 5: Run the full test suite and analyzer**

Run:

```powershell
flutter analyze
flutter test
```

Expected: `flutter analyze` reports "No issues found!"; all tests pass.

- [ ] **Step 6: Commit**

```powershell
git add lib/main.dart test/main_smoke_test.dart
git commit -m "feat: wire main.dart with router, theme, and Supabase init"
```

---

### Task 16: Manual verification in browser

**Files:** none (manual check only)

- [ ] **Step 1: Run the app with placeholder Supabase credentials**

Since there's no live Supabase project yet, use dummy values just to exercise the UI shell (auth calls will fail against these, which is expected — this step only confirms the shell renders):

```powershell
flutter run -d chrome --dart-define=SUPABASE_URL=https://placeholder.supabase.co --dart-define=SUPABASE_ANON_KEY=placeholder-anon-key
```

Expected: Chrome opens showing the Login screen — mikro logo, Email/Password fields, red "Sign in" button, centered card on a light-grey background.

- [ ] **Step 2: Confirm with the user**

Report back what you see (or any error) before closing out this phase. Real Supabase credentials are needed to get past login — that's the entry point for Phase 2 (Dashboard).

---

## What's next

Once this phase is verified, write a follow-up plan for **Phase 2: Dashboard** (`docs/superpowers/plans/<date>-flutter-dashboard.md`) covering KPI cards and the exception list, followed by Inward Register, Add/Edit Cheque, PDC Calendar, and Reports as their own phase plans.
