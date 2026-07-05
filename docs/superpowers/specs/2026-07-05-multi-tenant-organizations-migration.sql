-- docs/superpowers/specs/2026-07-05-multi-tenant-organizations-migration.sql
-- Converts the app from a single hardcoded workspace to a multi-tenant model:
-- organizations, per-org membership + roles, org-scoped invites, and
-- tenant-isolated cheques/cheque_status_log.
-- Apply this against the live Supabase project via the SQL Editor
-- (same manual-apply pattern used for the original schema.sql).

-- 1. organizations
create table organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz default now()
);

-- 2. organization_members (many-to-many, role is per-org-per-user)
create table organization_members (
  organization_id uuid not null references organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'admin', 'member')),
  created_at timestamptz default now(),
  primary key (organization_id, user_id)
);

-- 3. profiles gains email (needed by the Members screen; the old
--    invite-only design never stored it). Populated going forward by
--    handle_new_user(), backfilled once for any pre-existing rows.
alter table profiles add column email text;

create or replace function handle_new_user()
returns trigger as $$
begin
  insert into profiles (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.email), new.email);
  return new;
end;
$$ language plpgsql security definer;
-- trigger `on_auth_user_created` already points at this function; CREATE OR
-- REPLACE above is sufficient, no need to re-create the trigger itself.

update profiles p set email = u.email
from auth.users u where u.id = p.id and p.email is null;

-- 4. create_organization RPC — atomic org + owner-membership insert.
--    Required, not just convenient: organization_members has no client
--    INSERT policy (step 7), so this is the only way a client can create an
--    org it can subsequently read back (the SELECT policy on organizations
--    requires a membership row to already exist).
create or replace function create_organization(org_name text)
returns organizations
language plpgsql
security definer
set search_path = public
as $$
declare
  new_org organizations;
begin
  if org_name is null or length(trim(org_name)) = 0 then
    raise exception 'organization name is required';
  end if;

  insert into organizations (name, created_by)
  values (trim(org_name), auth.uid())
  returning * into new_org;

  insert into organization_members (organization_id, user_id, role)
  values (new_org.id, auth.uid(), 'owner');

  return new_org;
end;
$$;

revoke all on function create_organization(text) from public;
grant execute on function create_organization(text) to authenticated;

-- 5. find_user_id_by_email — used only by the invite-member Edge Function
--    (service_role) to detect "this email already has an account" without
--    needing PostgREST access to the auth schema. SECURITY DEFINER lets it
--    read auth.users regardless of schema exposure; execute is locked to
--    service_role only.
create or replace function find_user_id_by_email(p_email text)
returns uuid
language sql
security definer
set search_path = public, auth
as $$
  select id from auth.users where email = p_email limit 1;
$$;

revoke all on function find_user_id_by_email(text) from public, authenticated, anon;
grant execute on function find_user_id_by_email(text) to service_role;

-- 6. RLS: organizations
alter table organizations enable row level security;

create policy "members read their orgs" on organizations
  for select using (
    exists (
      select 1 from organization_members m
      where m.organization_id = organizations.id and m.user_id = auth.uid()
    )
  );
-- No insert/update/delete policy at all: creation only via
-- create_organization() (SECURITY DEFINER bypasses RLS); no rename/delete
-- feature in scope.

-- 7. RLS: organization_members
alter table organization_members enable row level security;

create policy "members read their org's membership list" on organization_members
  for select using (
    exists (
      select 1 from organization_members m2
      where m2.organization_id = organization_members.organization_id
        and m2.user_id = auth.uid()
    )
  );
-- Deliberately no insert/update/delete policy for `authenticated`: the owner
-- row is written by create_organization(); every other write (invite,
-- remove, promote/demote) goes through service_role Edge Functions, which
-- bypass RLS entirely. Unlike `profiles.role` in the superseded design, this
-- table has no self-editable column to carve out with a trigger — RLS
-- absence alone closes the gap.

-- 8. Tenant isolation: cheques / cheque_status_log
alter table cheques add column organization_id uuid references organizations(id);

-- Pre-launch demo data only (per seed.sql) — backfill via the regenerated
-- seed.sql (docs/superpowers/plans/2026-07-05-multi-tenant-organizations.md
-- Phase 9), then apply the NOT NULL constraint:
-- alter table cheques alter column organization_id set not null;

drop policy "authenticated full access" on cheques;
create policy "org members full access" on cheques
  for all using (
    exists (
      select 1 from organization_members m
      where m.organization_id = cheques.organization_id and m.user_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from organization_members m
      where m.organization_id = cheques.organization_id and m.user_id = auth.uid()
    )
  );

drop policy "authenticated read" on cheque_status_log;
create policy "org members read status log" on cheque_status_log
  for select using (
    exists (
      select 1 from cheques c
      join organization_members m on m.organization_id = c.organization_id
      where c.id = cheque_status_log.cheque_id and m.user_id = auth.uid()
    )
  );
-- cheque_status_log itself gets no organization_id column: its tenant
-- boundary is derived via the cheque_id join, and it's never queried
-- independently of a cheque.
