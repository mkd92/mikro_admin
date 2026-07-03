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
