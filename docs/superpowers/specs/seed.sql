-- Seed profiles (simulating active users)
-- In production, these are linked to auth.users.
-- We insert stub profile rows for demo consistency.
INSERT INTO profiles (id, full_name, email, preferred_site_id) VALUES
('00000000-0000-0000-0000-000000000001', 'Mogappair Admin', 'mogappair.admin@banyammikro.test', 1),
('00000000-0000-0000-0000-000000000002', 'Medavakkam Clerk', 'medavakkam.clerk@banyammikro.test', 4)
ON CONFLICT (id) DO NOTHING;

-- Seed one organization (Banyam Mikro) and both demo profiles as members —
-- the org owner is the Mogappair Admin, the Medavakkam Clerk is a plain
-- member, mirroring how a real invite would land someone.
INSERT INTO organizations (id, name, created_by) VALUES
('00000000-0000-0000-0000-000000000101', 'Banyam Mikro', '00000000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO organization_members (organization_id, user_id, role) VALUES
('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000001', 'owner'),
('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000002', 'member')
ON CONFLICT (organization_id, user_id) DO NOTHING;

-- Seed 15 scenario cheques
-- Current Date Context: Friday, 2026-07-03
-- Working days exclude Sundays, include Saturdays.

INSERT INTO cheques (
  cheque_number, bank_name, branch, amount, cheque_date,
  party_id, party_name, invoice_refs, purpose,
  received_by, received_date, deposit_date, clearing_date, bounce_date,
  bounce_reason, represented, status, site_id, notes, reconciled, reconciled_date,
  organization_id
) VALUES
-- 1. Party A: Fresh received, within 24h
('100001', 'HDFC Bank', 'Mogappair', 15000.00, '2026-07-03',
 101, 'Party A', ARRAY['SINV-2026-001'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'Received today morning', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 2. Party B: Overdue received - 3 days old (relative to Friday 2026-07-03)
-- Working days back: Thursday (1), Wednesday (2), Tuesday (3) -> 2026-06-30
('100002', 'ICICI Bank', 'Medavakkam', 42000.00, '2026-06-30',
 102, 'Party B', ARRAY['SINV-2026-002'], 'On Account',
 'Medavakkam Clerk', '2026-06-30', NULL, NULL, NULL,
 NULL, FALSE, 'received', 4, 'Stuck at counter, needs deposit', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 3. Party C: PDC - cheque_date +5 days -> 2026-07-08
('100003', 'State Bank of India', 'Anna Nagar', 80000.00, '2026-07-08',
 103, 'Party C', ARRAY['SINV-2026-003'], 'Advance payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'Post dated cheque', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 4. Party D: Fresh deposit (deposited today, received yesterday)
('100004', 'Axis Bank', 'Mogappair', 25000.00, '2026-07-02',
 104, 'Party D', ARRAY['SINV-2026-004'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-02', '2026-07-03', NULL, NULL,
 NULL, FALSE, 'deposited', 1, 'Deposited in HDFC drop box', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 5. Party E: Clearing overdue - deposited 6 working days ago (2026-06-26)
-- Working days back from Fri July 3: Thu (1), Wed (2), Tue (3), Mon (4), Sat (5), Fri June 26 (6)
('100005', 'HDFC Bank', 'Medavakkam', 120000.00, '2026-06-25',
 105, 'Party E', ARRAY['SINV-2026-005'], 'Bulk order',
 'Medavakkam Clerk', '2026-06-25', '2026-06-26', NULL, NULL,
 NULL, FALSE, 'deposited', 4, 'No clearance report yet', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 6. Party F: Normal deposit - 2 days ago (deposited July 1)
('100006', 'Canara Bank', 'Ambattur', 60000.00, '2026-06-30',
 106, 'Party F', ARRAY['SINV-2026-006'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-30', '2026-07-01', NULL, NULL,
 NULL, FALSE, 'deposited', 1, 'Standard clearing', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 7. Party G: Cleared & Reconciled
('100007', 'Axis Bank', 'Mogappair', 10000.00, '2026-06-20',
 107, 'Party G', ARRAY['SINV-2026-007'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-20', '2026-06-22', '2026-06-24', NULL,
 NULL, FALSE, 'cleared', 1, 'Reconciled with ERP', TRUE, '2026-06-25', '00000000-0000-0000-0000-000000000101'),

-- 8. Party H: Cleared & Unreconciled
('100008', 'Kotak Mahindra Bank', 'Medavakkam', 45000.00, '2026-06-22',
 108, 'Party H', ARRAY['SINV-2026-008'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-22', '2026-06-23', '2026-06-26', NULL,
 NULL, FALSE, 'cleared', 4, 'Bank statement shows cleared, need ERP sync', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 9. Party I: Cleared & Reconciled
('100009', 'HDFC Bank', 'Mogappair', 60000.00, '2026-06-20',
 109, 'Party I', ARRAY['SINV-2026-009'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-20', '2026-06-22', '2026-06-24', NULL,
 NULL, FALSE, 'cleared', 1, 'Fully reconciled', TRUE, '2026-06-25', '00000000-0000-0000-0000-000000000101'),

-- 10. Party J: First bounce — bounce SOP active
('100010', 'ICICI Bank', 'Mogappair', 30000.00, '2026-06-18',
 110, 'Party J', ARRAY['SINV-2026-010'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-18', '2026-06-19', NULL, '2026-06-22',
 'Refer to Drawer / Insufficient Funds', FALSE, 'bounced', 1, 'Party informed, checking next step', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 11. Party J: Second bounce — triggers cash-only flag (since party_id 110 now has 2 bounces)
('100011', 'ICICI Bank', 'Medavakkam', 45000.00, '2026-06-22',
 110, 'Party J', ARRAY['SINV-2026-011'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-22', '2026-06-23', NULL, '2026-06-25',
 'Insufficient Funds', FALSE, 'bounced', 4, 'Warning flagged: cash-only customer now', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 12. Party K: PDC - cheque_date +1 day -> 2026-07-04 (alert)
('100012', 'State Bank of India', 'Mogappair', 20000.00, '2026-07-04',
 111, 'Party K', ARRAY['SINV-2026-012'], 'Invoice Payment',
 'Mogappair Admin', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 1, 'PDC due tomorrow', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 13. Party L: PDC - cheque_date +3 days -> 2026-07-06
('100013', 'HDFC Bank', 'Medavakkam', 90000.00, '2026-07-06',
 112, 'Party L', ARRAY['SINV-2026-013'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-07-03', NULL, NULL, NULL,
 NULL, FALSE, 'received', 4, 'PDC due next week', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 14. Party M: Re-presented after bounce
('100014', 'Axis Bank', 'Mogappair', 15000.00, '2026-06-15',
 113, 'Party M', ARRAY['SINV-2026-014'], 'Invoice Payment',
 'Mogappair Admin', '2026-06-15', '2026-07-02', NULL, '2026-06-19',
 'Account closed (First bounce)', TRUE, 're_presented', 1, 'Re-presented yesterday', FALSE, NULL, '00000000-0000-0000-0000-000000000101'),

-- 15. Party N: Re-presented, awaiting clearing
('100015', 'Canara Bank', 'Medavakkam', 50000.00, '2026-06-16',
 114, 'Party N', ARRAY['SINV-2026-015'], 'Invoice Payment',
 'Medavakkam Clerk', '2026-06-16', '2026-07-01', NULL, '2026-06-20',
 'Refer to drawer', TRUE, 're_presented', 4, 'Awaiting clearance report', FALSE, NULL, '00000000-0000-0000-0000-000000000101');
