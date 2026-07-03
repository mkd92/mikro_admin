# Supabase Database Schema, RLS, and Seeding Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create the PostgreSQL database schema, triggers, row-level security (RLS) policies, and seed 15 scenario cheques for the mikro Cheque Tracker application.

**Architecture:** 
- Database hosted on Supabase (PostgreSQL).
- Triggers automate:
  - User profile creation on auth signup (`handle_new_user()`).
  - Auditing status modifications in `cheque_status_log` and updating the `updated_at` timestamps on `cheques` (`log_cheque_status_change()`).
- Row-Level Security (RLS) ensures that only authenticated users can access cheques and status logs, while users can only read/edit their own profile.

---

## File Map

| File | Action | Purpose |
|---|---|---|
| `docs/superpowers/specs/schema.sql` | Create | Full DDL for tables, enums, triggers, and RLS policies |
| `docs/superpowers/specs/seed.sql` | Create | DML containing the 15 seeded demo cheques matching relative business day scenarios |

---

### Task 1: Setup Supabase Database Schema & Triggers

**Files:**
- Create: `docs/superpowers/specs/schema.sql`

**Interfaces:**
- Table: `profiles`
- Table: `cheques`
- Table: `cheque_status_log`
- Enum: `inward_status` ('received', 'deposited', 'cleared', 'bounced', 're_presented', 'replaced')
- Trigger functions: `handle_new_user()`, `log_cheque_status_change()`

- [ ] **Step 1: Create the schema.sql file**

Write the database definition and RLS policies into `d:\mikro_admin\docs\superpowers\specs\schema.sql`:

```sql
-- 1. Create Enums
CREATE TYPE inward_status AS ENUM (
  'received', 'deposited', 'cleared', 'bounced', 're_presented', 'replaced'
);

-- 2. Create profiles table
CREATE TABLE profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  preferred_site_id INT,   -- 1 = Mogappair, 4 = Medavakkam, null = All
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Create cheques table
CREATE TABLE cheques (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  cheque_number TEXT NOT NULL,
  bank_name TEXT NOT NULL,
  branch TEXT,
  amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
  cheque_date DATE NOT NULL,
  party_id BIGINT NOT NULL,
  party_name TEXT NOT NULL,
  invoice_refs TEXT[],
  purpose TEXT,
  received_by TEXT NOT NULL,
  received_date DATE NOT NULL,
  deposit_date DATE,
  clearing_date DATE,
  bounce_date DATE,
  bounce_reason TEXT,
  represented BOOLEAN DEFAULT FALSE,
  status inward_status NOT NULL DEFAULT 'received',
  site_id INT NOT NULL,  -- 1 = Mogappair, 4 = Medavakkam
  notes TEXT,
  reconciled BOOLEAN DEFAULT FALSE,
  reconciled_date DATE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Create cheque_status_log table
CREATE TABLE cheque_status_log (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  cheque_id BIGINT REFERENCES cheques(id) ON DELETE CASCADE,
  old_status TEXT,
  new_status TEXT NOT NULL,
  changed_by UUID REFERENCES auth.users(id),
  changed_by_name TEXT,
  changed_at TIMESTAMPTZ DEFAULT NOW(),
  remark TEXT
);

-- 5. Trigger: Auto-create profile on signup
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, full_name)
  VALUES (new.id, COALESCE(new.raw_user_meta_data->>'full_name', new.email));
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- 6. Trigger: Log status changes + update updated_at
CREATE OR REPLACE FUNCTION log_cheque_status_change()
RETURNS TRIGGER AS $$
BEGIN
  IF old.status IS DISTINCT FROM new.status THEN
    INSERT INTO cheque_status_log (cheque_id, old_status, new_status, changed_by, changed_by_name)
    VALUES (new.id, old.status::text, new.status::text, auth.uid(),
            (SELECT full_name FROM profiles WHERE id = auth.uid()));
  END IF;
  new.updated_at = NOW();
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE TRIGGER cheque_status_change
  BEFORE UPDATE ON cheques
  FOR EACH ROW EXECUTE FUNCTION log_cheque_status_change();

-- 7. Row-Level Security (RLS)
ALTER TABLE cheques ENABLE ROW LEVEL SECURITY;
ALTER TABLE cheque_status_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "authenticated full access" ON cheques
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "authenticated read" ON cheque_status_log
  FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "own profile" ON profiles
  FOR ALL USING (auth.uid() = id);
```

---

### Task 2: Create Data Seeding Script (15 Demo Cheques)

**Files:**
- Create: `docs/superpowers/specs/seed.sql`

**Interfaces:**
- Seed data relative to the current date reference: **Friday, 2026-07-03**.

- [ ] **Step 1: Write the seed.sql file**

Write the seed insert scripts to `d:\mikro_admin\docs\superpowers\specs\seed.sql`:

```sql
-- Seed profiles (simulating active users)
-- In production, these are linked to auth.users. 
-- We insert stub profile rows for demo consistency.
INSERT INTO profiles (id, full_name, preferred_site_id) VALUES
('00000000-0000-0000-0000-000000000001', 'Mogappair Admin', 1),
('00000000-0000-0000-0000-000000000002', 'Medavakkam Clerk', 4)
ON CONFLICT (id) DO NOTHING;

-- Seed 15 scenario cheques
-- Current Date Context: Friday, 2026-07-03
-- Working days exclude Sundays, include Saturdays.

INSERT INTO cheques (
  cheque_number, bank_name, branch, amount, cheque_date, 
  party_id, party_name, invoice_refs, purpose, 
  received_by, received_date, deposit_date, clearing_date, bounce_date, 
  bounce_reason, represented, status, site_id, notes, reconciled, reconciled_date
) VALUES
-- 1. Party A: Fresh received, within 24h
('100001', 'HDFC Bank', 'Mogappair', 15000.00, '2026-07-03',
 101, 'Party A', ARRAY['SINV-2026-001'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'Received today morning', FALSE, NULL),

-- 2. Party B: Overdue received - 3 days old (relative to Friday 2026-07-03)
-- Working days back: Thursday (1), Wednesday (2), Tuesday (3) -> 2026-06-30
('100002', 'ICICI Bank', 'Medavakkam', 42000.00, '2026-06-30',
 102, 'Party B', ARRAY['SINV-2026-002'], 'On Account',
 'Medavakkam Clerk', '2026-06-30', NULL, NULL, NULL,
 NULL, FALSE, 'received', 4, 'Stuck at counter, needs deposit', FALSE, NULL),

-- 3. Party C: PDC - cheque_date +5 days -> 2026-07-08
('100003', 'State Bank of India', 'Anna Nagar', 80000.00, '2026-07-08',
 103, 'Party C', ARRAY['SINV-2026-003'], 'Advance payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'Post dated cheque', FALSE, NULL),

-- 4. Party D: Fresh deposit (deposited today, received yesterday)
('100004', 'Axis Bank', 'Mogappair', 25000.00, '2026-07-02',
 104, 'Party D', ARRAY['SINV-2026-004'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-02', '2026-07-03', NULL, NULL,
 NULL, FALSE, 'deposited', 1, 'Deposited in HDFC drop box', FALSE, NULL),

-- 5. Party E: Clearing overdue - deposited 6 working days ago (2026-06-26)
-- Working days back from Fri July 3: Thu (1), Wed (2), Tue (3), Mon (4), Sat (5), Fri June 26 (6)
('100005', 'HDFC Bank', 'Medavakkam', 120000.00, '2026-06-25',
 105, 'Party E', ARRAY['SINV-2026-005'], 'Bulk order',
 'Medavakkam Clerk', '2026-06-25', '2026-06-26', NULL, NULL,
 NULL, FALSE, 'deposited', 4, 'No clearance report yet', FALSE, NULL),

-- 6. Party F: Normal deposit - 2 days ago (deposited July 1)
('100006', 'Canara Bank', 'Ambattur', 60000.00, '2026-06-30',
 106, 'Party F', ARRAY['SINV-2026-006'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-30', '2026-07-01', NULL, NULL,
 NULL, FALSE, 'deposited', 1, 'Standard clearing', FALSE, NULL),

-- 7. Party G: Cleared & Reconciled
('100007', 'Axis Bank', 'Mogappair', 10000.00, '2026-06-20',
 107, 'Party G', ARRAY['SINV-2026-007'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-20', '2026-06-22', '2026-06-24', NULL,
 NULL, FALSE, 'cleared', 1, 'Reconciled with ERP', TRUE, '2026-06-25'),

-- 8. Party H: Cleared & Unreconciled
('100008', 'Kotak Mahindra Bank', 'Medavakkam', 45000.00, '2026-06-22',
 108, 'Party H', ARRAY['SINV-2026-008'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-22', '2026-06-23', '2026-06-26', NULL,
 NULL, FALSE, 'cleared', 4, 'Bank statement shows cleared, need ERP sync', FALSE, NULL),

-- 9. Party I: Cleared & Reconciled
('100009', 'HDFC Bank', 'Mogappair', 60000.00, '2026-06-20',
 109, 'Party I', ARRAY['SINV-2026-009'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-20', '2026-06-22', '2026-06-24', NULL,
 NULL, FALSE, 'cleared', 1, 'Fully reconciled', TRUE, '2026-06-25'),

-- 10. Party J: First bounce — bounce SOP active
('100010', 'ICICI Bank', 'Mogappair', 30000.00, '2026-06-18',
 110, 'Party J', ARRAY['SINV-2026-010'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-18', '2026-06-19', NULL, '2026-06-22',
 'Refer to Drawer / Insufficient Funds', FALSE, 'bounced', 1, 'Party informed, checking next step', FALSE, NULL),

-- 11. Party J: Second bounce — triggers cash-only flag (since party_id 110 now has 2 bounces)
('100011', 'ICICI Bank', 'Medavakkam', 45000.00, '2026-06-22',
 110, 'Party J', ARRAY['SINV-2026-011'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-22', '2026-06-23', NULL, '2026-06-25',
 'Insufficient Funds', FALSE, 'bounced', 4, 'Warning flagged: cash-only customer now', FALSE, NULL),

-- 12. Party K: PDC - cheque_date +1 day -> 2026-07-04 (alert)
('100012', 'State Bank of India', 'Mogappair', 20000.00, '2026-07-04',
 111, 'Party K', ARRAY['SINV-2026-012'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'PDC due tomorrow', FALSE, NULL),

-- 13. Party L: PDC - cheque_date +3 days -> 2026-07-06
('100013', 'HDFC Bank', 'Medavakkam', 90000.00, '2026-07-06',
 112, 'Party L', ARRAY['SINV-2026-013'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 4, 'PDC due next week', FALSE, NULL),

-- 14. Party M: Re-presented after bounce
('100014', 'Axis Bank', 'Mogappair', 15000.00, '2026-06-15',
 113, 'Party M', ARRAY['SINV-2026-014'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-15', '2026-07-02', NULL, '2026-06-19',
 'Account closed (First bounce)', TRUE, 're_presented', 1, 'Re-presented yesterday', FALSE, NULL),

-- 15. Party N: Re-presented, awaiting clearing
('100015', 'Canara Bank', 'Medavakkam', 50000.00, '2026-06-16',
 114, 'Party N', ARRAY['SINV-2026-015'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-16', '2026-07-01', NULL, '2026-06-20',
 'Refer to drawer', TRUE, 're_presented', 4, 'Awaiting clearance report', FALSE, NULL);
```

---

### Task 3: Commit files to git

- [ ] **Step 1: Commit schema and seed files to git**

Run the following commands in powershell under `D:\mikro_admin`:

```powershell
git add docs/superpowers/plans/2026-07-03-supabase-schema-and-seeding.md
git add docs/superpowers/specs/schema.sql
git add docs/superpowers/specs/seed.sql
git commit -m "docs: add database schema, triggers, RLS, and 15 seeded demo cheques"
```
