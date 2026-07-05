-- 1. Create Enums
CREATE TYPE inward_status AS ENUM (
  'received', 'deposited', 'cleared', 'bounced', 're_presented', 'replaced'
);

-- 2. Create profiles table
CREATE TABLE profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  email TEXT,
  preferred_site_id INT,   -- 1 = Mogappair, 4 = Medavakkam, null = All
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2a. Organizations (multi-tenant: a user may belong to more than one)
CREATE TABLE organizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  created_by UUID NOT NULL REFERENCES auth.users(id),
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2b. Organization membership (many-to-many; role is per-org-per-user)
CREATE TABLE organization_members (
  organization_id UUID NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('owner', 'admin', 'member')),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  PRIMARY KEY (organization_id, user_id)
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
  organization_id UUID NOT NULL REFERENCES organizations(id),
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
  INSERT INTO profiles (id, full_name, email)
  VALUES (new.id, COALESCE(new.raw_user_meta_data->>'full_name', new.email), new.email);
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- 5a. RPC: create an organization and its owner membership row atomically.
-- Required (not just convenient): organization_members has no client INSERT
-- policy (see RLS below), so this SECURITY DEFINER function is the only way
-- a client can create an org it can subsequently read back.
CREATE OR REPLACE FUNCTION create_organization(org_name TEXT)
RETURNS organizations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  new_org organizations;
BEGIN
  IF org_name IS NULL OR length(trim(org_name)) = 0 THEN
    RAISE EXCEPTION 'organization name is required';
  END IF;

  INSERT INTO organizations (name, created_by)
  VALUES (trim(org_name), auth.uid())
  RETURNING * INTO new_org;

  INSERT INTO organization_members (organization_id, user_id, role)
  VALUES (new_org.id, auth.uid(), 'owner');

  RETURN new_org;
END;
$$;

REVOKE ALL ON FUNCTION create_organization(TEXT) FROM public;
GRANT EXECUTE ON FUNCTION create_organization(TEXT) TO authenticated;

-- 5b. RPC: look up a user id by email, service_role only. Used by the
-- invite-member Edge Function to detect an existing account without
-- needing PostgREST access to the auth schema.
CREATE OR REPLACE FUNCTION find_user_id_by_email(p_email TEXT)
RETURNS UUID
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT id FROM auth.users WHERE email = p_email LIMIT 1;
$$;

REVOKE ALL ON FUNCTION find_user_id_by_email(TEXT) FROM public, authenticated, anon;
GRANT EXECUTE ON FUNCTION find_user_id_by_email(TEXT) TO service_role;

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
ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE organization_members ENABLE ROW LEVEL SECURITY;

-- Tenant isolation: only members of a cheque's organization may see/act on it.
CREATE POLICY "org members full access" ON cheques
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM organization_members m
      WHERE m.organization_id = cheques.organization_id AND m.user_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM organization_members m
      WHERE m.organization_id = cheques.organization_id AND m.user_id = auth.uid()
    )
  );

-- cheque_status_log has no organization_id column of its own; its tenant
-- boundary is derived via the cheque_id join (it's never queried
-- independently of a cheque).
CREATE POLICY "org members read status log" ON cheque_status_log
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM cheques c
      JOIN organization_members m ON m.organization_id = c.organization_id
      WHERE c.id = cheque_status_log.cheque_id AND m.user_id = auth.uid()
    )
  );

CREATE POLICY "own profile" ON profiles
  FOR ALL USING (auth.uid() = id);

-- organizations: read-only via RLS. Creation only via create_organization()
-- (SECURITY DEFINER bypasses RLS); no rename/delete feature in scope.
CREATE POLICY "members read their orgs" ON organizations
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM organization_members m
      WHERE m.organization_id = organizations.id AND m.user_id = auth.uid()
    )
  );

-- organization_members: read-only via RLS. The owner row is written by
-- create_organization(); every other write (invite, remove, promote/demote)
-- goes through service_role Edge Functions, which bypass RLS entirely.
-- Deliberately no INSERT/UPDATE/DELETE policy for `authenticated` — unlike
-- profiles.full_name there's no self-editable column here to carve out
-- with a trigger, so RLS absence alone closes the gap.
CREATE POLICY "members read their org's membership list" ON organization_members
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM organization_members m2
      WHERE m2.organization_id = organization_members.organization_id
        AND m2.user_id = auth.uid()
    )
  );
