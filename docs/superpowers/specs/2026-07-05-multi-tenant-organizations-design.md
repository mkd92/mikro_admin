# Multi-Tenant Organizations — Design Spec
**Date:** 2026-07-05
**Project:** Banyam Mikro Supply Platforms Pvt. Ltd. — mikro Cheque Tracker
**Supersedes:** `2026-07-05-team-members-design.md` (single-tenant, invite-only, no signup — rejected in favor of the model below)

---

## 1. Problem Statement

The app has no self-service signup and no concept of an organization — it is hardcoded to a single company (Banyam Mikro) with two hardcoded sites. The user needs: a signup option, the ability to create an organization, and the ability to add people who can access that organization. A person can belong to more than one organization and switch between them.

**Explicitly out of scope:** billing, org rename/delete, per-org-configurable sites (Mogappair/Medavakkam constants unchanged), demoting an owner, realtime push when an existing user is added to a new org (they see it on next login/refresh).

---

## 2. Architecture

```
Flutter Web App
    │
    └── supabase_flutter (unchanged: one client, one JWT auth token)
              │
              ├── Supabase DB      → organizations, organization_members (NEW),
              │                      profiles (+email), cheques (+organization_id),
              │                      cheque_status_log
              ├── Supabase Auth    → email + password, self-service signUp (NEW),
              │                      session management, admin invite API
              ├── Supabase Realtime→ unchanged
              └── Edge Functions:
                    party-search      ──► ERP DB (unchanged)
                    invoice-search    ──► ERP DB (unchanged)
                    invite-member     ──► auth.admin.inviteUserByEmail (NEW, per-org)
                    remove-member     ──► deletes organization_members row (NEW, per-org)
                    set-member-role   ──► promotes/demotes within an org (NEW, per-org)
```

**Key decisions:**
- `organizations` and `organization_members` are first-class tables — a genuine multi-tenant model, not a `profiles.role` column. A user's role is per-org-per-membership, not global.
- `create_organization(name)` is a `SECURITY DEFINER` Postgres RPC, not two client-side inserts. `organization_members` has no client-facing INSERT policy, so a client could otherwise create an `organizations` row it could never read back (the SELECT policy on `organizations` requires an existing membership row). The RPC inserts both rows atomically.
- `organization_members` has **no INSERT/UPDATE/DELETE policy for `authenticated` at all** — every write is either the owner row from `create_organization()` or a `service_role` Edge Function call (invite/remove/promote). Unlike the superseded design's `profiles.role`, there's no self-editable column on this table to carve out with a trigger, so plain RLS absence is sufficient.
- Self-signup users start with **zero** organizations — org creation is a deliberate act, not automatic. A widget-level `OrgGate` shows a "create your first organization" screen until the user has at least one membership.
- Invite handles two branches: the invited email may belong to an **existing** self-signup user (not possible in the superseded invite-only design, but now the norm) — in that case they're added to `organization_members` directly, no invite email sent. A genuinely new email goes through `auth.admin.inviteUserByEmail`.
- `cheques`/`cheque_status_log` become tenant-isolated: `cheques.organization_id` + RLS scoped to the caller's org memberships, closing today's gap where any authenticated user reads every cheque regardless of company.

---

## 3. Database Schema Changes

### New tables

```sql
create table organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz default now()
);

create table organization_members (
  organization_id uuid not null references organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'admin', 'member')),
  created_at timestamptz default now(),
  primary key (organization_id, user_id)
);
```

### `profiles` — add `email`

```sql
alter table profiles add column email text;
```
Closes a gap the superseded design left: the Members screen needs to show an email column, and `profiles` never stored one. `handle_new_user()` is updated to populate it from `auth.users.email` going forward; existing rows are backfilled once.

### RPCs

```sql
create or replace function create_organization(org_name text)
returns organizations
language plpgsql security definer set search_path = public
as $$
declare new_org organizations;
begin
  if org_name is null or length(trim(org_name)) = 0 then
    raise exception 'organization name is required';
  end if;
  insert into organizations (name, created_by) values (trim(org_name), auth.uid())
    returning * into new_org;
  insert into organization_members (organization_id, user_id, role)
    values (new_org.id, auth.uid(), 'owner');
  return new_org;
end;
$$;
revoke all on function create_organization(text) from public;
grant execute on function create_organization(text) to authenticated;

create or replace function find_user_id_by_email(p_email text)
returns uuid
language sql security definer set search_path = public, auth
as $$ select id from auth.users where email = p_email limit 1; $$;
revoke all on function find_user_id_by_email(text) from public, authenticated, anon;
grant execute on function find_user_id_by_email(text) to service_role;
```

`find_user_id_by_email` exists solely so the `invite-member` Edge Function (running as `service_role`) can detect an existing account without needing PostgREST access to the `auth` schema.

### RLS

```sql
alter table organizations enable row level security;
create policy "members read their orgs" on organizations
  for select using (
    exists (select 1 from organization_members m
            where m.organization_id = organizations.id and m.user_id = auth.uid())
  );
-- No insert/update/delete policy: creation only via create_organization().

alter table organization_members enable row level security;
create policy "members read their org's membership list" on organization_members
  for select using (
    exists (select 1 from organization_members m2
            where m2.organization_id = organization_members.organization_id
              and m2.user_id = auth.uid())
  );
-- No insert/update/delete policy: owner row via the RPC, everything else via
-- service_role Edge Functions.
```

### Tenant isolation for `cheques` / `cheque_status_log`

```sql
alter table cheques add column organization_id uuid references organizations(id);
-- (seed data backfilled, then:)
alter table cheques alter column organization_id set not null;

drop policy "authenticated full access" on cheques;
create policy "org members full access" on cheques
  for all using (
    exists (select 1 from organization_members m
            where m.organization_id = cheques.organization_id and m.user_id = auth.uid())
  )
  with check (
    exists (select 1 from organization_members m
            where m.organization_id = cheques.organization_id and m.user_id = auth.uid())
  );

drop policy "authenticated read" on cheque_status_log;
create policy "org members read status log" on cheque_status_log
  for select using (
    exists (select 1 from cheques c
            join organization_members m on m.organization_id = c.organization_id
            where c.id = cheque_status_log.cheque_id and m.user_id = auth.uid())
  );
```
`cheque_status_log` gets no denormalized `organization_id` column — its tenant boundary is read-only via the `cheque_id` join, and it's never queried independently of a cheque.

---

## 4. Edge Functions

### `invite-member`
- **Input:** `{ organizationId, email, role }` (`role` defaults to `'member'`; `'owner'` is rejected).
- **Auth check:** caller must have an `organization_members` row for `organizationId` with role `owner` or `admin`.
- **Branch on `find_user_id_by_email(email)`:**
  - Existing user → reject if already a member of *this* org ("This person is already a member"); otherwise insert `organization_members` directly. No email is sent — they already have credentials and will see the new org next time `myOrganizationsProvider` refetches.
  - No existing user → `auth.admin.inviteUserByEmail(email, { redirectTo: '<APP_URL>/accept-invite' })`, then insert their `organization_members` row using the returned user id.
- **Errors surfaced:** readable messages only, no raw stack traces.

### `remove-member`
- **Input:** `{ organizationId, userId }`.
- **Auth check:** caller must be `owner`/`admin` of that org, `userId != caller`, and the target row's role must not be `owner` (owners are permanent — no ownership-transfer feature in scope).
- **Action:** `delete from organization_members where organization_id = $1 and user_id = $2`. Does **not** call `auth.admin.deleteUser` — that would delete the person's entire account, which is wrong now that a user can belong to multiple orgs. Removal only revokes access to *this* org.

### `set-member-role`
- **Input:** `{ organizationId, userId, role }`, `role ∈ {'admin', 'member'}` only (never `'owner'`).
- **Auth check:** caller must be `owner`/`admin`; reject self; reject touching a row whose current role is `owner`.
- **Action:** `update organization_members set role = $3 where organization_id = $1 and user_id = $2`.

---

## 5. Flutter App Changes

### New screens
- `lib/features/auth/signup_screen.dart` — full name / email / password / confirm password; link to `/login`.
- `lib/features/auth/accept_invite_screen.dart` — single "set your password" form; session already established from the invite link's URL fragment; navigates to `/` on success.
- `lib/features/organizations/create_organization_screen.dart` — single name field; shown automatically by `OrgGate` when the signed-in user has zero memberships, or reachable directly at `/organizations/new`.
- `lib/features/members/members_screen.dart` — scoped to the current org; non-owner/admin sees an empty state and the repository is never called; owner/admin sees a member table with invite/remove/promote actions.

### New providers
- `myOrganizationsProvider` (`FutureProvider<List<OrganizationMembership>>`) — the caller's memberships across all orgs.
- `selectedOrganizationIdProvider` (`StateProvider<String?>`, mirrors `siteFilterProvider`) + `currentOrganizationIdProvider` (falls back to the first membership when nothing is explicitly selected). In-memory only — no persistence across sessions in this pass.
- `myRoleInCurrentOrgProvider` — the caller's role within `currentOrganizationIdProvider`.

### Model changes
- `Organization`, `OrganizationMembership` (with `OrgRole` enum) — new, in `lib/shared/models/`.
- `Profile` — **unchanged**, no `role` field (role is per-org now, not global — this is the key structural difference from the superseded design).
- `Cheque` — gains `organizationId`.

### Router
- `/signup`, `/accept-invite` — standalone, no `AppShell` (same pattern as `/login`).
- `/organizations/new`, `/members` — wrapped in `AppShell` + `OrgGate`.
- `authRedirect()` changes minimally: `/login` **or** `/signup` are the "public while logged out" routes (signature unchanged, still a pure function).
- Org-zero-state handling is a widget-level gate (`OrgGate`), not a change to `authRedirect` — org membership is an async, per-user concern that doesn't fit that function's pure `(isLoggedIn, location) -> location?` shape.

### AppShell
- `_TopBar` gains an org switcher reading `myOrganizationsProvider`/`currentOrganizationIdProvider`, writing `selectedOrganizationIdProvider`, with a "+ Create organization" entry.
- `_Sidebar`/`kNavItems` unchanged; "Members" is a conditional extra item gated on `myRoleInCurrentOrgProvider != OrgRole.member`.

---

## 6. Error Handling & Edge Cases

| Case | Behavior |
|---|---|
| Invite an email with an existing account (different org) | Added directly to `organization_members`, no email sent, no error |
| Invite an email already a member of *this* org | Edge Function rejects: "This person is already a member" |
| Admin attempts to remove their own membership | Blocked in UI and in the Edge Function |
| Attempt to remove/demote an `owner` | Blocked in the Edge Function regardless of UI state |
| Self-signup user with zero orgs | `OrgGate` renders the create-organization screen, not the dashboard |
| Network / Edge Function failure | Error shown inline in the dialog; dialog stays open for retry |

---

## 7. Testing Approach

Same conventions as the rest of the codebase: hand-rolled `Fake*Repository` per test file (no mocking library), `ProviderContainer(overrides: [...])` for provider tests, `Key(...)` + `find.byKey` for widget tests, Deno tests per Edge Function with a fake admin client. RLS itself has no automated harness in this project (pre-existing gap) — new/changed policies are called out for manual verification, same as the original schema.

---

## 8. What's Next

See `docs/superpowers/plans/2026-07-05-multi-tenant-organizations.md` for the phased implementation plan.
