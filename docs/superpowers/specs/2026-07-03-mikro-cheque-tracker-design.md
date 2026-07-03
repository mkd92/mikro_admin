# mikro Cheque Tracker — Design Spec
**Date:** 2026-07-03
**Project:** Banyam Mikro Supply Platforms Pvt. Ltd.
**Scope:** Inward cheque lifecycle management (outward deferred to v2)

---

## 1. Problem Statement

Inward cheques get lost at handoffs — received but not deposited, deposited but never confirmed cleared, bounced but nobody followed up. Every cheque must have a status, an owner, and a deadline at all times.

---

## 2. Architecture

```
Flutter Web App
    │
    └── supabase_flutter (one client, one JWT auth token)
              │
              ├── Supabase DB      → cheques, profiles, cheque_status_log
              ├── Supabase Auth    → email + password, session management
              ├── Supabase Realtime→ live exception list updates
              └── Edge Functions:
                    party-search   ──► ERP DB (read-only, SSL)
                    invoice-search ──► ERP DB (read-only, SSL)
```

**Key decisions:**
- Single Supabase client — no second HTTP client in Flutter
- ERP database (parties, vouchers) accessed via Edge Functions only — never directly from Flutter
- `mikro_backend` (existing Node.js app) is untouched and not called by this app
- All cheques are inward. Outward is out of scope for v1.

---

## 3. Tech Stack

| Layer | Choice |
|---|---|
| Frontend | Flutter (latest stable), web primary, Android-ready structure |
| State management | Riverpod |
| Navigation | go_router |
| Backend | Supabase (PostgreSQL + Auth + Realtime + Edge Functions) |
| Formatting | `intl` — ₹ Indian digit grouping, `en_IN`, `dd-MM-yyyy` |
| ERP data | Supabase Edge Functions → existing PostgreSQL (read-only, SSL) |

---

## 4. Database Schema

### `profiles`
Extends `auth.users`. Auto-created by trigger on signup.

```sql
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  preferred_site_id int,   -- 1 = Mogappair, 4 = Medavakkam, null = All
  created_at timestamptz default now()
);

-- Auto-create profile on new user signup
create or replace function handle_new_user()
returns trigger as $$
begin
  insert into profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.email));
  return new;
end;
$$ language plpgsql security definer;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();
```

### `cheques`
```sql
create type inward_status as enum (
  'received', 'deposited', 'cleared', 'bounced', 're_presented', 'replaced'
);

create table cheques (
  id bigint generated always as identity primary key,
  cheque_number text not null,
  bank_name text not null,
  branch text,
  amount numeric(12,2) not null check (amount > 0),
  cheque_date date not null,           -- future date = PDC
  party_id bigint not null,            -- ERP parties.id (not FK — different DB)
  party_name text not null,            -- denormalised for display
  invoice_refs text[],                 -- SINV numbers covered
  purpose text,
  -- Lifecycle fields
  received_by text not null,           -- auto-filled from profiles.full_name
  received_date date not null,
  deposit_date date,
  clearing_date date,
  bounce_date date,
  bounce_reason text,
  represented boolean default false,
  -- Status
  status inward_status not null default 'received',
  site_id int not null,                -- 1 = Mogappair, 4 = Medavakkam
  notes text,
  -- Reconciliation
  reconciled boolean default false,
  reconciled_date date,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
```

### `cheque_status_log`
Auto-populated by trigger on any `status` change in `cheques`.

```sql
create table cheque_status_log (
  id bigint generated always as identity primary key,
  cheque_id bigint references cheques(id) on delete cascade,
  old_status text,
  new_status text not null,
  changed_by uuid references auth.users(id),
  changed_by_name text,                -- denormalised snapshot
  changed_at timestamptz default now(),
  remark text
);

-- Trigger: log status changes + update updated_at
create or replace function log_cheque_status_change()
returns trigger as $$
begin
  if old.status is distinct from new.status then
    insert into cheque_status_log (cheque_id, old_status, new_status, changed_by, changed_by_name)
    values (new.id, old.status::text, new.status::text, auth.uid(),
            (select full_name from profiles where id = auth.uid()));
  end if;
  new.updated_at = now();
  return new;
end;
$$ language plpgsql security definer;

create trigger cheque_status_change
  before update on cheques
  for each row execute function log_cheque_status_change();
```

### RLS Policies
All authenticated users have identical access (single role, v1).

```sql
alter table cheques enable row level security;
alter table cheque_status_log enable row level security;
alter table profiles enable row level security;

-- cheques: authenticated users read/write all
create policy "authenticated full access" on cheques
  for all using (auth.role() = 'authenticated');

-- cheque_status_log: authenticated users read only
create policy "authenticated read" on cheque_status_log
  for select using (auth.role() = 'authenticated');

-- profiles: users read/write their own row
create policy "own profile" on profiles
  for all using (auth.uid() = id);
```

---

## 5. Edge Functions

### `party-search`
**Trigger:** Party name autocomplete in Add/Edit Cheque form.
**Input:** `?q=<search_term>`
**Query against ERP DB:**
```sql
SELECT id, name, phone
FROM parties
WHERE organization_id = 2
  AND name ILIKE '%' || $1 || '%'
  AND party_group_id != 2
  AND name NOT ILIKE '%emp%'
ORDER BY name
LIMIT 20
```

### `invoice-search`
**Trigger:** Invoice ref multi-chip input in Add/Edit Cheque form.
**Input:** `?party_id=<id>&q=<optional_filter>`
**Query against ERP DB:**
```sql
SELECT v.voucher_number, v.transaction_date, v.total_amount, v.amount_due
FROM vouchers v
JOIN voucher_types vt ON vt.id = v.voucher_type_id
WHERE v.organization_id = 2
  AND v.party_id = $1
  AND vt.code = 'SINV'
  AND v.is_cancelled = false
  AND ($2 = '' OR v.voucher_number ILIKE '%' || $2 || '%')
ORDER BY v.transaction_date DESC
LIMIT 30
```

Both Edge Functions use a dedicated read-only connection string to the ERP DB stored as a Supabase secret (`ERP_DATABASE_URL`).

---

## 6. Flutter App Structure

```
lib/
├── main.dart
├── core/
│   ├── supabase_client.dart      # singleton, init from --dart-define
│   ├── router.dart               # go_router + auth redirect guard
│   ├── theme.dart                # brand colours, text styles, component themes
│   └── utils/
│       ├── currency.dart         # ₹ Indian digit grouping formatter
│       ├── date.dart             # dd-MM-yyyy helpers, working day calc
│       └── constants.dart        # site IDs, status transitions map
├── features/
│   ├── auth/
│   │   ├── login_screen.dart
│   │   └── auth_provider.dart
│   ├── dashboard/
│   │   ├── dashboard_screen.dart
│   │   ├── kpi_cards.dart
│   │   ├── exception_list.dart
│   │   └── dashboard_provider.dart
│   ├── inward/
│   │   ├── inward_screen.dart
│   │   ├── cheque_table.dart
│   │   ├── cheque_detail_drawer.dart
│   │   ├── status_timeline.dart
│   │   └── inward_provider.dart
│   ├── pdc_calendar/
│   │   ├── pdc_calendar_screen.dart
│   │   └── pdc_provider.dart
│   ├── add_cheque/
│   │   ├── add_cheque_screen.dart
│   │   ├── party_autocomplete.dart
│   │   ├── invoice_ref_input.dart
│   │   └── add_cheque_provider.dart
│   └── reports/
│       ├── reports_screen.dart
│       └── reports_provider.dart
└── shared/
    ├── widgets/
    │   ├── status_badge.dart      # coloured pill per status
    │   ├── amount_text.dart       # ₹ formatted with Indian grouping
    │   ├── site_filter.dart       # All/Mogappair/Medavakkam chips
    │   ├── app_shell.dart         # sidebar + top bar layout
    │   └── empty_state.dart
    ├── models/
    │   ├── cheque.dart            # fromJson/toJson, status helpers
    │   ├── profile.dart
    │   └── status_log_entry.dart
    └── providers/
        ├── site_filter_provider.dart   # global site selection
        └── profile_provider.dart       # current user profile
```

---

## 7. Screens & Navigation

### Route map
```
/login          → LoginScreen (unauthenticated only)
/               → DashboardScreen
/inward         → InwardScreen
/inward/:id     → InwardScreen (with detail drawer open)
/pdc            → PdcCalendarScreen
/cheque/new     → AddChequeScreen
/cheque/:id/edit→ AddChequeScreen (edit mode)
/reports        → ReportsScreen
```

`go_router` redirect: any route except `/login` redirects to `/login` if no active session.

### App shell
- Left sidebar: 56px collapsed / 200px expanded
- Items: Dashboard, Inward, PDC Calendar, Reports
- Active item: red `3px` left border, no background
- Top bar: site filter chips (All / Mogappair / Medavakkam) + user name + sign out

### Screen details

**Login `/login`**
Centred card, mikro logo above, email + password fields, red "Sign in" button. No register (accounts created in Supabase dashboard).

**Dashboard `/`**
- 4 KPI cards in a row: Outstanding PDC value · Cheques not yet deposited · Bounce rate % (last 90 days) · Avg days-to-clear
- Exception list below — grouped sections, each row has a red left border and a quick-action button:
  - *Overdue deposits* — received > 1 working day ago
  - *Stuck clearings* — deposited > 4 working days, no clearing date
  - *PDC due soon* — cheque_date within 2 days
  - *Active bounces* — status = bounced with no follow-up

**Inward Register `/inward`**
- Searchable, sortable table: Cheque #, Party, Bank, Amount (₹), Cheque Date, Status badge, Site, Received Date
- Filter bar: status chips, date range, site (overrides global filter)
- Click row → right-side detail drawer (400px), no page navigation:
  - Full cheque fields (read mode)
  - Status timeline (from cheque_status_log)
  - Status-advance buttons — only valid next states shown:
    - received → [Mark Deposited]
    - deposited → [Mark Cleared] [Mark Bounced]
    - bounced → [Re-present] [Mark Replaced]
  - Edit button → navigates to `/cheque/:id/edit`
  - Reconciled checkbox (cleared cheques only)

**Add/Edit Cheque `/cheque/new` and `/cheque/:id/edit`**
- Single-page form, full width with 2-column layout on desktop
- Fields: Party (autocomplete), Cheque #, Bank name, Branch, Amount, Cheque Date (PDC badge if future), Received date, Site, Invoice refs (multi-chip), Purpose, Notes
- `received_by` auto-filled from current user's `full_name`, not editable
- If party has 2+ bounced cheques: red warning banner "Cash only — 2 bounces on record"
- On cheque_date future: "This is a post-dated cheque (PDC)" info banner

**PDC Calendar `/pdc`**
- Month grid, navigate prev/next month
- Each date cell: total PDC value in small grey text if any cheques due
- Alert banner at top: PDCs due in the next 2 days with party names
- Tap a date → bottom sheet listing cheques: party, amount, status badge, quick "Mark Deposited" action

**Reports `/reports`**
- Month picker
- Summary table: received / deposited / cleared / bounced — count and ₹ value — columns: Mogappair, Medavakkam, Total
- "Export CSV" button — downloads visible data as `.csv`

---

## 8. Business Rules

All enforced in Flutter app logic.

| Rule | Trigger | Response |
|---|---|---|
| 24h deposit | received_date > 1 working day ago | Exception list entry + red row border |
| 4-day clearing | deposited_date > 4 working days, no clearing | Exception list entry |
| PDC alert | cheque_date within 2 days | Exception list + PDC calendar banner |
| Bounce SOP | Advancing to `bounced` | Modal requires bounce_reason; checklist appears in drawer |
| Cash-only flag | party_id has ≥ 2 bounced cheques | Red warning banner on add/edit form |
| Working day calc | Sundays skipped; Saturdays count | `date.dart` utility |

**Valid status transitions (inward only):**
```
received → deposited
deposited → cleared
deposited → bounced
bounced → re_presented
bounced → replaced
re_presented → cleared
re_presented → bounced
```

---

## 9. Branding & Design

| Token | Value |
|---|---|
| Primary red | `#E8312A` |
| Success green | `#3A7D44` |
| Background | `#F8F9FA` |
| Surface (cards, table rows) | `#FFFFFF` |
| Border | `#E5E7EB` |
| Text primary | `#1A1A1A` |
| Text secondary | `#6B7280` |
| Font | Inter |
| Border radius | 8px cards, 24px pills |
| Grid unit | 24px |

**Status badge colours:**
| Status | Background | Text |
|---|---|---|
| received | `#F3F4F6` | `#374151` |
| deposited | `#FEF3C7` | `#92400E` |
| cleared | `#D1FAE5` | `#065F46` |
| bounced | `#FEE2E2` | `#991B1B` |
| re_presented | `#DBEAFE` | `#1E40AF` |
| replaced | `#F3F4F6` | `#374151` |

---

## 10. Data Seeding (15 cheques for demo)

| # | Party | Amount | Status | Site | Scenario |
|---|---|---|---|---|---|
| 1 | Party A | ₹15,000 | received | Mogappair | Fresh, within 24h |
| 2 | Party B | ₹42,000 | received | Medavakkam | **Overdue — 3 days old** |
| 3 | Party C | ₹80,000 | received | Mogappair | **PDC — cheque_date +5 days** |
| 4 | Party D | ₹25,000 | deposited | Mogappair | Fresh deposit |
| 5 | Party E | ₹1,20,000 | deposited | Medavakkam | **Clearing overdue — 6 days** |
| 6 | Party F | ₹60,000 | deposited | Mogappair | Normal, 2 days |
| 7 | Party G | ₹10,000 | cleared | Mogappair | Reconciled |
| 8 | Party H | ₹45,000 | cleared | Medavakkam | Unreconciled |
| 9 | Party I | ₹60,000 | cleared | Mogappair | Reconciled |
| 10 | Party J | ₹30,000 | bounced | Mogappair | First bounce — bounce SOP active |
| 11 | Party J | ₹45,000 | bounced | Medavakkam | **Second bounce — cash-only flag** |
| 12 | Party K | ₹20,000 | received | Mogappair | **PDC — cheque_date +1 day (alert)** |
| 13 | Party L | ₹90,000 | received | Medavakkam | **PDC — cheque_date +3 days** |
| 14 | Party M | ₹15,000 | re_presented | Mogappair | After bounce, re-presented |
| 15 | Party N | ₹50,000 | re_presented | Medavakkam | Awaiting clearing |

---

## 11. Environment Configuration

```
# Flutter --dart-define
SUPABASE_URL=<your-supabase-url>
SUPABASE_ANON_KEY=<your-anon-key>

# Supabase Edge Function secrets
ERP_DATABASE_URL=<erp-postgres-connection-string>
```

Never hardcode keys. Keys injected at build time via `--dart-define` for Flutter; via Supabase dashboard secrets for Edge Functions.

---

## 12. Out of Scope (v1)

- Outward cheque management (issued, presented, stopped, stale, cheque book register)
- Role-based access control (single role for all users)
- Push notifications
- Mobile app build (code structured for it, but not built or tested)
- Integration with ERP for auto-importing received cheques
