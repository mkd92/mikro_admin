# Team Members (Invite-Only Access) — Design Spec

> **SUPERSEDED (2026-07-05):** Replaced by the multi-tenant organizations design — see `docs/superpowers/specs/2026-07-05-multi-tenant-organizations-design.md` and `docs/superpowers/plans/2026-07-05-multi-tenant-organizations.md`. Kept for historical reference; do not implement.

**Date:** 2026-07-05
**Project:** Banyam Mikro Supply Platforms Pvt. Ltd. — mikro Cheque Tracker
**Scope:** Replace "accounts created manually in Supabase dashboard" with an in-app, invite-based team access model. Single workspace only — not multi-tenant.

---

## 1. Problem Statement

Today, every user account must be created manually in the Supabase dashboard by whoever has database access. There is no way for an admin to invite a teammate from within the app, no visibility into who has access, and no way to revoke access without going back to the dashboard. This spec adds an in-app Members screen with email-based invites and two roles (Admin/Member), while deliberately staying single-tenant — there is one workspace (Banyam Mikro), not multiple organizations.

**Explicitly out of scope:**
- Multi-tenant organizations (multiple isolated companies/workspaces). This app serves one company; "org" here means the implicit single workspace, not a first-class data entity.
- Public self-service signup. The only way to get an account is to be invited by an existing Admin.
- Demoting an Admin back to Member. To undo an accidental promotion, remove the account and re-invite as a Member.
- Soft-disable / re-enable of removed members. Removal is permanent; a removed person needs a fresh invite to return.
- Per-org configurable sites. Mogappair/Medavakkam remain hardcoded constants (`lib/core/utils/constants.dart`), unchanged by this spec.

---

## 2. Architecture

Builds on the existing architecture (see `2026-07-03-mikro-cheque-tracker-design.md`) — no new subsystems, two new Edge Functions following the existing `party-search`/`invoice-search` pattern (privileged operations never run in the Flutter client):

```
Flutter Web App
    │
    └── supabase_flutter (unchanged: one client, one JWT auth token)
              │
              ├── Supabase DB      → cheques, profiles (+role column), cheque_status_log
              ├── Supabase Auth    → email + password, session management, admin invite API
              ├── Supabase Realtime→ unchanged
              └── Edge Functions:
                    party-search    ──► ERP DB (unchanged)
                    invoice-search  ──► ERP DB (unchanged)
                    invite-member   ──► auth.admin.inviteUserByEmail (NEW)
                    remove-member   ──► auth.admin.deleteUser (NEW)
```

**Key decisions:**
- No `organizations` table. A `role` column on the existing `profiles` table is sufficient for a confirmed single-workspace app — adding a full org entity now would be speculative complexity for a multi-tenant future that was explicitly ruled out.
- `invite-member` and `remove-member` are Edge Functions because both require the Supabase `service_role` key (admin API), which must never be exposed to the Flutter client — same constraint that already governs the ERP-DB Edge Functions.
- The existing `authRedirect()` / `GoRouterRefreshStream` router logic is untouched. The new `/accept-invite` route needs no special-casing: `authRedirect` only redirects logged-in users away from `/login`; any other route (including `/accept-invite`) passes through unchanged for a logged-in user, and an invite link establishes a session before the app's first redirect check runs.

---

## 3. Database Schema Changes

### `profiles` — add `role`

```sql
alter table profiles add column role text not null default 'member'
  check (role in ('admin', 'member'));
```

New profiles (created by the existing `handle_new_user()` trigger, unchanged) default to `'member'`. The first Admin account is created manually, once, via a one-time operational step (see Section 7) — not app logic.

### RLS policy addition

The existing `profiles` policy (`auth.uid() = id` — users read/write only their own row) is joined by a second, additive policy so Admins can list everyone for the Members screen:

```sql
create policy "admins read all profiles" on profiles
  for select using (
    exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'admin')
  );
```

**Security gap caught during self-review, fixed here:** the existing "own profile" policy is `for all using (auth.uid() = id)` — RLS controls row visibility, not which *columns* a row-owner may change. As written, a Member could call `update profiles set role = 'admin' where id = auth.uid()` directly via the Supabase client and self-promote, completely bypassing the admin-gated invite/promote flow. RLS alone cannot restrict this to specific columns, so a trigger is needed:

```sql
create or replace function prevent_self_role_change()
returns trigger as $$
begin
  -- service_role (used by the invite-member/set-member-role Edge Functions)
  -- bypasses RLS but NOT triggers, so it must be explicitly exempted here.
  if auth.role() = 'service_role' then
    return new;
  end if;
  if new.role is distinct from old.role then
    raise exception 'role cannot be self-modified';
  end if;
  return new;
end;
$$ language plpgsql security definer;

create trigger no_self_role_change
  before update on profiles
  for each row execute function prevent_self_role_change();
```

The existing "own profile" policy is otherwise unchanged (still governs self read/write of every other column, e.g. `full_name`). No changes to `cheques` or `cheque_status_log` RLS — both remain "any authenticated user," which was already the case and is unaffected by roles.

### No changes to `cheque_status_log`

It already stores `changed_by_name` as a denormalized text snapshot at write time, so a deleted member's history remains fully intact and readable — no dangling references, no schema change needed.

---

## 4. Edge Functions

### `invite-member`

- **Input:** `{ email: string }`, invoked with the caller's JWT (passed automatically by the Supabase client).
- **Auth check:** looks up the caller's `profiles.role`; rejects with 403 if not `'admin'`.
- **Action:** `auth.admin.inviteUserByEmail(email, { redirectTo: '<APP_URL>/accept-invite' })` using the `service_role` key (new Supabase secret, same pattern as `ERP_DATABASE_URL`).
- **New Supabase secret required:** `APP_URL` — the deployed app URL (e.g. `https://mikroadmin-nine.vercel.app`), used to build the invite's `redirectTo`.
- **Errors surfaced to the caller:** "This email is already a member" (Supabase errors if the user already exists) and any other admin-API error, passed through as a readable message — no raw stack traces.
- The invited user's `profiles` row is auto-created by the existing `handle_new_user()` trigger the moment their `auth.users` row is created (which happens at invite time, not at password-set time), defaulting to `role = 'member'`.

### `remove-member`

- **Input:** `{ userId: string }`.
- **Auth check:** caller must be `'admin'` (same check as above), **and** `userId != caller's own id` — an admin can never remove their own account, via this server-side check regardless of UI state. Since self-removal is always blocked (not conditionally on being "the last admin"), the system can never reach zero admins through normal use — no separate last-admin guard is needed.
- **Action:** `auth.admin.deleteUser(userId)` using the `service_role` key. The `profiles` row cascades via the existing `on delete cascade` FK.
- **Errors surfaced to the caller:** "You cannot remove your own account" (if somehow triggered despite the UI hiding this), plus any admin-API error.

### `set-member-role` (promote only)

- **Input:** `{ userId: string, role: 'admin' }` — this endpoint only ever promotes; there is no demote path (see Section 1, out of scope).
- **Auth check:** caller must be `'admin'`.
- **Action:** `update profiles set role = 'admin' where id = $userId`, executed with the `service_role` key. This is required, not just for consistency with the other two functions: the `no_self_role_change` trigger (Section 3) blocks any role change performed as the acting user, and explicitly exempts only `service_role` — so promotion must go through this Edge Function rather than a direct client-side update, by design.

---

## 5. Flutter App Changes

### New screens

**`lib/features/members/members_screen.dart` — `MembersScreen`**
- First checks the current user's role via `profileProvider`. If not `'admin'`, renders `EmptyState(message: "You don't have access to this page")` and returns immediately — the members list is never fetched for a non-admin, so there's no reliance on RLS alone to hide data from the UI.
- If admin: renders a table of all members — name, email, role — each row with:
  - `[Make Admin]` — shown only for Member rows.
  - `[Remove]` — shown for every row except the signed-in admin's own (client-side guard; the Edge Function enforces the same rule server-side as defense in depth).
  - Confirmation dialog before Remove ("Permanently delete <name>'s account?").
- `[+ Invite member]` button opens a dialog with an email field; submits to `invite-member`; shows inline errors on failure, closes on success.

**`lib/features/auth/accept_invite_screen.dart` — `AcceptInviteScreen`**
- A single "Set your password" form (password + confirm password fields).
- On submit: `supabase.auth.updateUser(password: ...)`, then navigate to `/`.
- Assumes a session already exists (established automatically by `supabase_flutter` from the invite link's URL fragment before this screen builds) — no special session-detection logic needed.

### New providers

**`lib/features/members/members_provider.dart`**
- `membersListProvider = FutureProvider<List<Profile>>` — fetches all profiles via a repository method; RLS restricts this to Admins, but (per the screen-level check above) a non-admin never triggers the call.
- `inviteMember(email)`, `removeMember(userId)`, `promoteMember(userId)` — each calls the corresponding Edge Function via `supabase.functions.invoke(...)`.

### Model change

**`lib/shared/models/profile.dart`** gains a `role` field (`String`, values `'admin'`/`'member'`), with `fromJson`/`toJson`/`==`/`hashCode` updated to include it — following the same pattern already established when `==`/`hashCode` were added in the foundation phase.

### Router

Two new routes added to `main.dart`'s `routerProvider`:
- `/members` — wrapped in `AppShell`, same pattern as `/`.
- `/accept-invite` — standalone, no `AppShell`, same pattern as `/login`.

No changes to `authRedirect()` or `GoRouterRefreshStream`.

### AppShell sidebar

The "Members" nav item is conditionally rendered — shown only when `profileProvider`'s role is `'admin'`, hidden entirely otherwise (not just disabled/greyed out). `kNavItems` (the existing const list: Dashboard, Inward, PDC Calendar, Reports) is unchanged; "Members" is layered on top as an extra conditional item in `_Sidebar`.

---

## 6. Error Handling & Edge Cases

| Case | Behavior |
|---|---|
| Invite to an already-registered email | Edge Function catches Supabase's error, returns "This email is already a member" |
| Re-invite a pending (not yet accepted) invite | Passed through as whatever the Supabase admin API returns; not specially handled |
| Admin attempts to remove their own account | Blocked in the UI (no Remove button on own row) and in the Edge Function (server-side check) |
| Network / Edge Function failure on invite or remove | Error shown inline in the dialog; dialog stays open for retry |
| Reaching zero admins | Structurally impossible — self-removal is always blocked and there is no demote path, so the invariant "at least one admin exists" holds without a dedicated check |

---

## 7. Operational Step (One-Time, Outside the App)

Before this feature is useful, the very first Admin account must be created manually:

1. Supabase dashboard → Authentication → Add user (your own email).
2. Run `update profiles set role = 'admin' where id = '<your-uuid>';`.

After this one-time step, every subsequent account is created via the in-app invite flow — no further manual dashboard steps are needed. This is a deliberate scope decision (see Section 1): building "first signup auto-becomes-admin" logic into the app was considered and rejected as unnecessary complexity for a one-time bootstrap action.

---

## 8. Testing Approach

Following the existing TDD pattern:
- **Edge Functions** (`invite-member`, `remove-member`, `set-member-role`): Deno tests covering the admin-check rejection path and the success path, with a fake/mocked Supabase admin client.
- **`membersProvider`**: Riverpod tests using a `FakeMembersRepository` (same pattern as `FakeAuthRepository`/`FakeProfileRepository`), verifying invite/remove/promote call through correctly.
- **`MembersScreen`**: widget tests verifying the non-admin empty-state path never calls the repository, and the admin path renders rows with correct action visibility (no Remove on own row, Make Admin only on Member rows).
- **`AcceptInviteScreen`**: widget test keyed the same way `LoginScreen`'s fields are, verifying the set-password submit path.
- **RLS policy**: no automated test harness exists for RLS in this project yet (the original schema/RLS was hand-verified). The new admin-read policy is called out as a manual verification step in the implementation plan, not new SQL test infrastructure.

---

## 9. What's Next

Once this spec is approved, the next step is a `superpowers:writing-plans` implementation plan covering: the schema migration, the two/three Edge Functions, the Profile model change, the two new screens, the two new routes, and the AppShell sidebar change — executed the same way the Flutter Foundation phase was (subagent-driven development, task-by-task with review gates).
