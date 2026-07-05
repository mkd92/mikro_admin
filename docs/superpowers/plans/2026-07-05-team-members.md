# Team Members (Invite-Only Access) Implementation Plan

> **SUPERSEDED (2026-07-05):** Replaced by the multi-tenant organizations design — see `docs/superpowers/specs/2026-07-05-multi-tenant-organizations-design.md` and `docs/superpowers/plans/2026-07-05-multi-tenant-organizations.md`. Kept for historical reference; do not implement.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace manual Supabase-dashboard account creation with an in-app, invite-only team access model: Admins invite teammates by email from a new Members screen; invited users set their password via a dedicated accept-invite screen; two roles (Admin/Member) gate who can manage membership.

**Architecture:** One new `role` column on the existing `profiles` table (no `organizations` table — confirmed single-workspace). Two privileged operations (invite, remove) plus one role-change operation are implemented as Supabase Edge Functions using the `service_role` key, since that key must never reach the Flutter client. A Postgres trigger blocks self-service role changes at the database level, closing a privilege-escalation gap the design review caught. The Flutter side adds a Members screen, an Accept Invite screen, two router entries, and a conditional sidebar item — no changes to existing auth/router logic.

**Tech Stack:** Same as the Flutter Foundation phase (Flutter/Riverpod/go_router/Supabase), plus Deno (Supabase Edge Functions runtime) and the Supabase CLI for Edge Function deployment. PostgreSQL (local, via `scoop`-installed `pg_ctl`/`initdb`) is used to test the schema migration's trigger logic in isolation, without touching the live Supabase database.

## Global Constraints

- No `organizations` table — the workspace is implicit; `profiles.role` (`'admin'` or `'member'`) is the only new schema surface for permissions.
- No public signup route. The only way to get an account is an Admin invite.
- Role changes are promote-only. There is no demote action; undoing an accidental promotion means removing and re-inviting the account as a Member.
- Removing a member permanently deletes their `auth.users` row (cascades to `profiles`). No soft-disable/re-enable.
- An Admin can never remove or demote their own account — enforced both in the UI (no button shown) and server-side in the Edge Function.
- `invite-member`, `remove-member`, and `set-member-role` all require the `service_role` key and must run as Supabase Edge Functions — never callable from the Flutter client directly.
- The `no_self_role_change` trigger blocks any `role` UPDATE performed as the acting user; it explicitly exempts `service_role` so the Edge Functions can still write.
- Never hardcode Supabase keys (existing constraint, unchanged) — `--dart-define` for the Flutter client, Supabase secrets for Edge Functions.
- Single Supabase client for the whole Flutter app (existing constraint, unchanged).
- New Supabase secret required: `APP_URL` (the deployed app's base URL), used to build the invite email's `redirectTo`.
- Existing router logic (`authRedirect()`, `GoRouterRefreshStream` in `lib/core/router.dart`) is not modified by this plan — the new `/accept-invite` route relies on the existing behavior that any non-`/login` route passes through unchanged for a logged-in user.

---

## File Map

| File | Responsibility |
|---|---|
| `docs/superpowers/specs/2026-07-05-team-members-migration.sql` | New migration: `profiles.role` column, admin-read RLS policy, `no_self_role_change` trigger |
| `supabase/functions/_shared/admin_guard.ts` | Shared caller-is-admin check + JSON response helper, used by all three Edge Functions |
| `supabase/functions/invite-member/index.ts` | Edge Function: admin-only, invites a new member by email |
| `supabase/functions/invite-member/index.test.ts` | Deno tests for `invite-member` |
| `supabase/functions/remove-member/index.ts` | Edge Function: admin-only, permanently deletes a member (not self) |
| `supabase/functions/remove-member/index.test.ts` | Deno tests for `remove-member` |
| `supabase/functions/set-member-role/index.ts` | Edge Function: admin-only, promotes a member to admin |
| `supabase/functions/set-member-role/index.test.ts` | Deno tests for `set-member-role` |
| `lib/shared/models/profile.dart` | Modify: add `role` field to existing `Profile` model |
| `lib/features/members/members_repository.dart` | `MembersRepository` interface + Supabase implementation (list all profiles, invite/remove/promote via Edge Functions) |
| `lib/features/members/members_provider.dart` | Riverpod providers wrapping `MembersRepository` |
| `lib/features/members/members_screen.dart` | `MembersScreen` — admin gate, member table, invite dialog, remove confirmation |
| `lib/features/auth/accept_invite_screen.dart` | `AcceptInviteScreen` — set-password form after clicking an invite link |
| `lib/main.dart` | Modify: add `/members` and `/accept-invite` routes to `routerProvider` |
| `lib/shared/widgets/app_shell.dart` | Modify: conditionally render a "Members" nav item for admins |

---

### Task 1: Database migration — `role` column, admin-read RLS policy, self-role-change trigger

**Files:**
- Create: `docs/superpowers/specs/2026-07-05-team-members-migration.sql`

**Interfaces:**
- Produces: `profiles.role` column (`text`, default `'member'`, check constraint `'admin'`/`'member'`), RLS policy `"admins read all profiles"`, trigger function `prevent_self_role_change()` + trigger `no_self_role_change` on `profiles`.

This task tests the trigger's behavior against a throwaway local PostgreSQL cluster (via the `pg_ctl`/`initdb` binaries already available on this machine) — it never touches the live Supabase database. RLS policy behavior itself is not automated here (faithfully simulating Supabase's session-based `auth.uid()` locally is out of proportion for one policy); it's called out as a manual verification step in Task 12 instead, consistent with how RLS was verified in the original schema/seeding phase.

- [ ] **Step 1: Write the failing test**

Create a scratch script (not committed — it's a throwaway test harness you run directly) at a temp path of your choosing, e.g. `/tmp/test_role_trigger.sh`. This script has two phases, each against its own fresh, disposable local Postgres cluster: a RED phase (no trigger exists yet — self-role-change should be blocked by the test's expectations but isn't, so the assertion fails) and a GREEN phase (full migration applied — self-role-change is blocked, `service_role` bypass still works).

```bash
#!/usr/bin/env bash
set -euo pipefail

start_cluster() {
  local pgdata
  pgdata=$(mktemp -d)
  initdb -D "$pgdata" -U postgres --auth=trust --no-locale --encoding=UTF8 >/dev/null
  pg_ctl -D "$pgdata" -o "-p $1" -l "$pgdata/log.txt" start >/dev/null
  echo "$pgdata"
}

stop_cluster() {
  pg_ctl -D "$1" -o "-p $2" stop -m immediate >/dev/null 2>&1 || true
  rm -rf "$1"
}

BASE_SETUP_SQL='
create schema auth;
create table auth.users (id uuid primary key);
create or replace function auth.role() returns text as $$
  select coalesce(current_setting('"'"'test.role'"'"', true), '"'"'authenticated'"'"');
$$ language sql stable;

create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  preferred_site_id int,
  created_at timestamptz default now()
);

insert into auth.users (id) values ('"'"'11111111-1111-1111-1111-111111111111'"'"');
insert into profiles (id, full_name) values
  ('"'"'11111111-1111-1111-1111-111111111111'"'"', '"'"'Test User'"'"');
'

UPDATE_ROLE_SQL="set test.role = 'authenticated'; update profiles set role = 'admin' where id = '11111111-1111-1111-1111-111111111111';"

echo "=== RED phase: no trigger yet ==="
RED_PGDATA=$(start_cluster 5544)
PSQL_RED="psql -h 127.0.0.1 -p 5544 -U postgres -d postgres -v ON_ERROR_STOP=1"
$PSQL_RED -c "$BASE_SETUP_SQL"
$PSQL_RED -c "alter table profiles add column role text not null default 'member' check (role in ('admin', 'member'));"

set +e
$PSQL_RED -c "$UPDATE_ROLE_SQL" 2>&1
RED_RESULT=$?
set -e
stop_cluster "$RED_PGDATA" 5544

if [ "$RED_RESULT" -eq 0 ]; then
  echo "RED CONFIRMED: self-role-change succeeded because no trigger exists yet (this is the bug being fixed)"
else
  echo "UNEXPECTED: update failed even without the trigger — investigate before proceeding"
  exit 1
fi
```

Run it: `bash /tmp/test_role_trigger.sh`

- [ ] **Step 2: Run test to verify it fails (RED)**

Run: `bash /tmp/test_role_trigger.sh`
Expected output ends with: `RED CONFIRMED: self-role-change succeeded because no trigger exists yet (this is the bug being fixed)` — demonstrating that, absent the trigger, a member can update their own `role` column directly, which is the vulnerability this migration closes.

- [ ] **Step 3: Write the migration SQL**

```sql
-- docs/superpowers/specs/2026-07-05-team-members-migration.sql
-- Adds Admin/Member roles for in-app invite-based team access.
-- Apply this against the live Supabase project via the SQL Editor
-- (same manual-apply pattern used for the original schema.sql).

-- 1. Add the role column
alter table profiles add column role text not null default 'member'
  check (role in ('admin', 'member'));

-- 2. Let admins list all profiles (existing "own profile" policy is
--    additive with this one, not replaced)
create policy "admins read all profiles" on profiles
  for select using (
    exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'admin')
  );

-- 3. Block self-service role changes. RLS controls row visibility, not
--    which columns a row-owner may change, so a trigger is required:
--    without this, a Member could call
--    `update profiles set role = 'admin' where id = auth.uid()` directly
--    via the Supabase client and self-promote.
create or replace function prevent_self_role_change()
returns trigger as $$
begin
  -- service_role (used by the invite-member/set-member-role Edge
  -- Functions) bypasses RLS but NOT triggers, so it must be explicitly
  -- exempted here — this is the only path a role change can take.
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

- [ ] **Step 4: Run test to verify it passes (GREEN)**

Append this GREEN phase to the same script, after the RED phase. It starts a **fresh** cluster (the RED cluster was already torn down in Step 1) and applies the full migration file — including its own `alter table ... add column role` — in one shot, so there is no column-already-exists conflict with the RED phase:

```bash
echo "=== GREEN phase: full migration applied ==="
GREEN_PGDATA=$(start_cluster 5545)
PSQL_GREEN="psql -h 127.0.0.1 -p 5545 -U postgres -d postgres -v ON_ERROR_STOP=1"
$PSQL_GREEN -c "$BASE_SETUP_SQL"
$PSQL_GREEN -f docs/superpowers/specs/2026-07-05-team-members-migration.sql

set +e
$PSQL_GREEN -c "$UPDATE_ROLE_SQL" 2>&1
GREEN_BLOCKED_RESULT=$?
set -e

if [ "$GREEN_BLOCKED_RESULT" -ne 0 ]; then
  echo "GREEN CONFIRMED: self-role-change is now blocked"
else
  echo "FAILURE: self-role-change still succeeded — trigger is not working"
  stop_cluster "$GREEN_PGDATA" 5545
  exit 1
fi

echo "--- GREEN: service_role bypass still works ---"
$PSQL_GREEN -c "set test.role = 'service_role'; update profiles set role = 'admin' where id = '11111111-1111-1111-1111-111111111111';"
$PSQL_GREEN -c "select role from profiles where id = '11111111-1111-1111-1111-111111111111';"
# Expected: role = admin, no error

stop_cluster "$GREEN_PGDATA" 5545
```

Expected final output: `GREEN CONFIRMED: self-role-change is now blocked`, followed by the `select role ...` query showing `admin` with no error.

- [ ] **Step 5: Commit**

```bash
git add docs/superpowers/specs/2026-07-05-team-members-migration.sql
git commit -m "feat: add role column, admin-read policy, and self-role-change trigger"
```

---

### Task 2: Edge Functions scaffold — Deno setup + shared admin-guard helper

**Files:**
- Create: `supabase/functions/_shared/admin_guard.ts`
- Test: `supabase/functions/_shared/admin_guard.test.ts`

**Interfaces:**
- Produces: `interface AdminCheckResult { ok: boolean; callerId?: string; errorResponse?: Response; }`, `async function requireAdmin(req: Request, adminClient: SupabaseAdminClient): Promise<AdminCheckResult>`, `function jsonResponse(body: unknown, status?: number): Response`, `interface SupabaseAdminClient` (the minimal shape this helper needs: `auth.getUser(jwt)` and `from(table).select(cols).eq(col, val).single()`).

This is the first Edge Function code in the project — no existing Deno tooling exists yet, so this task installs it.

- [ ] **Step 1: Install Deno**

Run (Windows PowerShell):
```powershell
irm https://deno.land/install.ps1 | iex
```

Verify:
```bash
deno --version
```
Expected: prints a Deno version (e.g. `deno 2.x.x`). If the `deno` command isn't found after install, the installer typically updates `PATH` in a new shell — open a fresh terminal/shell session and retry `deno --version` before proceeding. If it's still not found, report BLOCKED with the exact installer output rather than guessing at a workaround.

- [ ] **Step 2: Write the failing test**

```typescript
// supabase/functions/_shared/admin_guard.test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { requireAdmin, jsonResponse } from "./admin_guard.ts";

interface FakeProfileRow {
  role: string;
}

class FakeAdminClient {
  constructor(
    private user: { id: string } | null,
    private profile: FakeProfileRow | null,
  ) {}

  auth = {
    getUser: async (_jwt: string) => {
      if (!this.user) return { data: { user: null }, error: { message: "invalid token" } };
      return { data: { user: this.user }, error: null };
    },
  };

  from(_table: string) {
    const profile = this.profile;
    return {
      select: (_cols: string) => ({
        eq: (_col: string, _val: string) => ({
          single: async () => {
            if (!profile) return { data: null, error: { message: "not found" } };
            return { data: profile, error: null };
          },
        }),
      }),
    };
  }
}

Deno.test("requireAdmin rejects a request with no Authorization header", async () => {
  const client = new FakeAdminClient({ id: "u1" }, { role: "admin" });
  const req = new Request("https://example.com", { method: "POST" });
  const result = await requireAdmin(req, client as unknown as never);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 401);
});

Deno.test("requireAdmin rejects an invalid session", async () => {
  const client = new FakeAdminClient(null, null);
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer bad-token" },
  });
  const result = await requireAdmin(req, client as unknown as never);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 401);
});

Deno.test("requireAdmin rejects a valid session that is not an admin", async () => {
  const client = new FakeAdminClient({ id: "u1" }, { role: "member" });
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
  });
  const result = await requireAdmin(req, client as unknown as never);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 403);
});

Deno.test("requireAdmin accepts a valid admin session", async () => {
  const client = new FakeAdminClient({ id: "u1" }, { role: "admin" });
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
  });
  const result = await requireAdmin(req, client as unknown as never);
  assertEquals(result.ok, true);
  assertEquals(result.callerId, "u1");
});

Deno.test("jsonResponse sets status and content-type", () => {
  const res = jsonResponse({ ok: true }, 201);
  assertEquals(res.status, 201);
  assertEquals(res.headers.get("Content-Type"), "application/json");
});
```

- [ ] **Step 2b: Run test to verify it fails**

Run: `deno test --allow-net supabase/functions/_shared/admin_guard.test.ts`
Expected: FAIL — `admin_guard.ts` does not exist (module not found error).

- [ ] **Step 3: Implement**

```typescript
// supabase/functions/_shared/admin_guard.ts
export interface AdminCheckResult {
  ok: boolean;
  callerId?: string;
  errorResponse?: Response;
}

// The minimal shape this helper needs from a Supabase admin client —
// kept narrow and structural so tests can pass a hand-written fake
// instead of a real `SupabaseClient`.
export interface SupabaseAdminClient {
  auth: {
    getUser(jwt: string): Promise<{
      data: { user: { id: string } | null };
      error: { message: string } | null;
    }>;
  };
  from(table: string): {
    select(columns: string): {
      eq(column: string, value: string): {
        single(): Promise<{
          data: { role: string } | null;
          error: { message: string } | null;
        }>;
      };
    };
  };
}

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export async function requireAdmin(
  req: Request,
  adminClient: SupabaseAdminClient,
): Promise<AdminCheckResult> {
  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return { ok: false, errorResponse: jsonResponse({ error: "Missing Authorization header" }, 401) };
  }
  const jwt = authHeader.replace("Bearer ", "");

  const { data: userData, error: userError } = await adminClient.auth.getUser(jwt);
  if (userError || !userData.user) {
    return { ok: false, errorResponse: jsonResponse({ error: "Invalid session" }, 401) };
  }
  const callerId = userData.user.id;

  const { data: profile, error: profileError } = await adminClient
    .from("profiles")
    .select("role")
    .eq("id", callerId)
    .single();

  if (profileError || !profile || profile.role !== "admin") {
    return { ok: false, errorResponse: jsonResponse({ error: "Admin access required" }, 403) };
  }

  return { ok: true, callerId };
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test --allow-net supabase/functions/_shared/admin_guard.test.ts`
Expected: PASS (5/5)

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/_shared/admin_guard.ts supabase/functions/_shared/admin_guard.test.ts
git commit -m "feat: add Deno Edge Functions scaffold with shared admin-guard helper"
```

---

### Task 3: `invite-member` Edge Function

**Files:**
- Create: `supabase/functions/invite-member/index.ts`
- Test: `supabase/functions/invite-member/index.test.ts`

**Interfaces:**
- Consumes: `requireAdmin`, `jsonResponse` from `../_shared/admin_guard.ts` (Task 2)
- Produces: `async function handleInvite(req: Request, adminClient: InviteAdminClient, appUrl: string): Promise<Response>` (exported for testing; wired to `Deno.serve` only when this module is the entry point)

- [ ] **Step 1: Write the failing test**

```typescript
// supabase/functions/invite-member/index.test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { handleInvite } from "./index.ts";

class FakeInviteAdminClient {
  public invitedEmail: string | null = null;
  public invitedOptions: { redirectTo?: string } | null = null;

  constructor(
    private callerProfile: { role: string } | null,
    private inviteError: { message: string } | null = null,
  ) {}

  auth = {
    getUser: async (_jwt: string) => ({ data: { user: { id: "admin-1" } }, error: null }),
    admin: {
      inviteUserByEmail: async (email: string, options: { redirectTo?: string }) => {
        this.invitedEmail = email;
        this.invitedOptions = options;
        if (this.inviteError) return { data: null, error: this.inviteError };
        return { data: { user: { id: "new-user-1" } }, error: null };
      },
    },
  };

  from(_table: string) {
    const profile = this.callerProfile;
    return {
      select: (_cols: string) => ({
        eq: (_col: string, _val: string) => ({
          single: async () => {
            if (!profile) return { data: null, error: { message: "not found" } };
            return { data: profile, error: null };
          },
        }),
      }),
    };
  }
}

function reqWith(body: unknown): Request {
  return new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("handleInvite rejects a non-admin caller", async () => {
  const client = new FakeInviteAdminClient({ role: "member" });
  const res = await handleInvite(reqWith({ email: "new@example.com" }), client as unknown as never, "https://app.example.com");
  assertEquals(res.status, 403);
  assertEquals(client.invitedEmail, null);
});

Deno.test("handleInvite rejects a missing email", async () => {
  const client = new FakeInviteAdminClient({ role: "admin" });
  const res = await handleInvite(reqWith({}), client as unknown as never, "https://app.example.com");
  assertEquals(res.status, 400);
});

Deno.test("handleInvite invites the email with the correct redirectTo", async () => {
  const client = new FakeInviteAdminClient({ role: "admin" });
  const res = await handleInvite(
    reqWith({ email: "new@example.com" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 200);
  assertEquals(client.invitedEmail, "new@example.com");
  assertEquals(client.invitedOptions?.redirectTo, "https://app.example.com/accept-invite");
});

Deno.test("handleInvite returns a friendly error when the email is already registered", async () => {
  const client = new FakeInviteAdminClient(
    { role: "admin" },
    { message: "A user with this email address has already been registered" },
  );
  const res = await handleInvite(reqWith({ email: "existing@example.com" }), client as unknown as never, "https://app.example.com");
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "This email is already a member");
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `deno test --allow-net supabase/functions/invite-member/index.test.ts`
Expected: FAIL — `index.ts` does not exist.

- [ ] **Step 3: Implement**

```typescript
// supabase/functions/invite-member/index.ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireAdmin, jsonResponse, type SupabaseAdminClient } from "../_shared/admin_guard.ts";

export interface InviteAdminClient extends SupabaseAdminClient {
  auth: SupabaseAdminClient["auth"] & {
    admin: {
      inviteUserByEmail(
        email: string,
        options: { redirectTo?: string },
      ): Promise<{ data: unknown; error: { message: string } | null }>;
    };
  };
}

export async function handleInvite(
  req: Request,
  adminClient: InviteAdminClient,
  appUrl: string,
): Promise<Response> {
  const check = await requireAdmin(req, adminClient);
  if (!check.ok) return check.errorResponse!;

  let email: unknown;
  try {
    const body = await req.json();
    email = body.email;
  } catch {
    return jsonResponse({ error: "Invalid request body" }, 400);
  }
  if (typeof email !== "string" || email.length === 0) {
    return jsonResponse({ error: "email is required" }, 400);
  }

  const { error } = await adminClient.auth.admin.inviteUserByEmail(email, {
    redirectTo: `${appUrl}/accept-invite`,
  });

  if (error) {
    const message = error.message.includes("already been registered")
      ? "This email is already a member"
      : error.message;
    return jsonResponse({ error: message }, 400);
  }

  return jsonResponse({ ok: true });
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    const adminClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    const appUrl = Deno.env.get("APP_URL")!;
    return handleInvite(req, adminClient as unknown as InviteAdminClient, appUrl);
  });
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test --allow-net supabase/functions/invite-member/index.test.ts`
Expected: PASS (4/4)

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/invite-member/index.ts supabase/functions/invite-member/index.test.ts
git commit -m "feat: add invite-member Edge Function"
```

---

### Task 4: `remove-member` Edge Function

**Files:**
- Create: `supabase/functions/remove-member/index.ts`
- Test: `supabase/functions/remove-member/index.test.ts`

**Interfaces:**
- Consumes: `requireAdmin`, `jsonResponse` from `../_shared/admin_guard.ts` (Task 2)
- Produces: `async function handleRemove(req: Request, adminClient: RemoveAdminClient): Promise<Response>`

- [ ] **Step 1: Write the failing test**

```typescript
// supabase/functions/remove-member/index.test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { handleRemove } from "./index.ts";

class FakeRemoveAdminClient {
  public deletedUserId: string | null = null;

  constructor(
    private callerId: string,
    private callerProfile: { role: string } | null,
  ) {}

  auth = {
    getUser: async (_jwt: string) => ({ data: { user: { id: this.callerId } }, error: null }),
    admin: {
      deleteUser: async (userId: string) => {
        this.deletedUserId = userId;
        return { data: {}, error: null };
      },
    },
  };

  from(_table: string) {
    const profile = this.callerProfile;
    return {
      select: (_cols: string) => ({
        eq: (_col: string, _val: string) => ({
          single: async () => {
            if (!profile) return { data: null, error: { message: "not found" } };
            return { data: profile, error: null };
          },
        }),
      }),
    };
  }
}

function reqWith(body: unknown): Request {
  return new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("handleRemove rejects a non-admin caller", async () => {
  const client = new FakeRemoveAdminClient("admin-1", { role: "member" });
  const res = await handleRemove(reqWith({ userId: "other-user" }), client as unknown as never);
  assertEquals(res.status, 403);
  assertEquals(client.deletedUserId, null);
});

Deno.test("handleRemove rejects removing your own account", async () => {
  const client = new FakeRemoveAdminClient("admin-1", { role: "admin" });
  const res = await handleRemove(reqWith({ userId: "admin-1" }), client as unknown as never);
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "You cannot remove your own account");
  assertEquals(client.deletedUserId, null);
});

Deno.test("handleRemove deletes a different user's account", async () => {
  const client = new FakeRemoveAdminClient("admin-1", { role: "admin" });
  const res = await handleRemove(reqWith({ userId: "other-user" }), client as unknown as never);
  assertEquals(res.status, 200);
  assertEquals(client.deletedUserId, "other-user");
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `deno test --allow-net supabase/functions/remove-member/index.test.ts`
Expected: FAIL — `index.ts` does not exist.

- [ ] **Step 3: Implement**

```typescript
// supabase/functions/remove-member/index.ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireAdmin, jsonResponse, type SupabaseAdminClient } from "../_shared/admin_guard.ts";

export interface RemoveAdminClient extends SupabaseAdminClient {
  auth: SupabaseAdminClient["auth"] & {
    admin: {
      deleteUser(userId: string): Promise<{ data: unknown; error: { message: string } | null }>;
    };
  };
}

export async function handleRemove(
  req: Request,
  adminClient: RemoveAdminClient,
): Promise<Response> {
  const check = await requireAdmin(req, adminClient);
  if (!check.ok) return check.errorResponse!;

  let userId: unknown;
  try {
    const body = await req.json();
    userId = body.userId;
  } catch {
    return jsonResponse({ error: "Invalid request body" }, 400);
  }
  if (typeof userId !== "string" || userId.length === 0) {
    return jsonResponse({ error: "userId is required" }, 400);
  }
  if (userId === check.callerId) {
    return jsonResponse({ error: "You cannot remove your own account" }, 400);
  }

  const { error } = await adminClient.auth.admin.deleteUser(userId);
  if (error) {
    return jsonResponse({ error: error.message }, 400);
  }

  return jsonResponse({ ok: true });
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    const adminClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    return handleRemove(req, adminClient as unknown as RemoveAdminClient);
  });
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test --allow-net supabase/functions/remove-member/index.test.ts`
Expected: PASS (3/3)

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/remove-member/index.ts supabase/functions/remove-member/index.test.ts
git commit -m "feat: add remove-member Edge Function"
```

---

### Task 5: `set-member-role` Edge Function

**Files:**
- Create: `supabase/functions/set-member-role/index.ts`
- Test: `supabase/functions/set-member-role/index.test.ts`

**Interfaces:**
- Consumes: `requireAdmin`, `jsonResponse` from `../_shared/admin_guard.ts` (Task 2)
- Produces: `async function handleSetRole(req: Request, adminClient: SetRoleAdminClient): Promise<Response>`

- [ ] **Step 1: Write the failing test**

```typescript
// supabase/functions/set-member-role/index.test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { handleSetRole } from "./index.ts";

class FakeSetRoleAdminClient {
  public updatedUserId: string | null = null;
  public updatedRole: string | null = null;

  constructor(private callerProfile: { role: string } | null) {}

  auth = {
    getUser: async (_jwt: string) => ({ data: { user: { id: "admin-1" } }, error: null }),
  };

  from(_table: string) {
    const self = this;
    const profile = this.callerProfile;
    return {
      select: (_cols: string) => ({
        eq: (_col: string, _val: string) => ({
          single: async () => {
            if (!profile) return { data: null, error: { message: "not found" } };
            return { data: profile, error: null };
          },
        }),
      }),
      update: (values: { role: string }) => ({
        eq: async (_col: string, val: string) => {
          self.updatedUserId = val;
          self.updatedRole = values.role;
          return { error: null };
        },
      }),
    };
  }
}

function reqWith(body: unknown): Request {
  return new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("handleSetRole rejects a non-admin caller", async () => {
  const client = new FakeSetRoleAdminClient({ role: "member" });
  const res = await handleSetRole(reqWith({ userId: "member-1", role: "admin" }), client as unknown as never);
  assertEquals(res.status, 403);
  assertEquals(client.updatedUserId, null);
});

Deno.test("handleSetRole rejects a role other than 'admin'", async () => {
  const client = new FakeSetRoleAdminClient({ role: "admin" });
  const res = await handleSetRole(reqWith({ userId: "member-1", role: "member" }), client as unknown as never);
  assertEquals(res.status, 400);
  assertEquals(client.updatedUserId, null);
});

Deno.test("handleSetRole promotes a member to admin", async () => {
  const client = new FakeSetRoleAdminClient({ role: "admin" });
  const res = await handleSetRole(reqWith({ userId: "member-1", role: "admin" }), client as unknown as never);
  assertEquals(res.status, 200);
  assertEquals(client.updatedUserId, "member-1");
  assertEquals(client.updatedRole, "admin");
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `deno test --allow-net supabase/functions/set-member-role/index.test.ts`
Expected: FAIL — `index.ts` does not exist.

- [ ] **Step 3: Implement**

```typescript
// supabase/functions/set-member-role/index.ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireAdmin, jsonResponse, type SupabaseAdminClient } from "../_shared/admin_guard.ts";

export interface SetRoleAdminClient extends SupabaseAdminClient {
  from(table: string): SupabaseAdminClient["from"] extends (t: string) => infer R
    ? R & { update(values: { role: string }): { eq(column: string, value: string): Promise<{ error: { message: string } | null }> } }
    : never;
}

export async function handleSetRole(
  req: Request,
  adminClient: SetRoleAdminClient,
): Promise<Response> {
  const check = await requireAdmin(req, adminClient);
  if (!check.ok) return check.errorResponse!;

  let userId: unknown;
  let role: unknown;
  try {
    const body = await req.json();
    userId = body.userId;
    role = body.role;
  } catch {
    return jsonResponse({ error: "Invalid request body" }, 400);
  }
  if (typeof userId !== "string" || userId.length === 0) {
    return jsonResponse({ error: "userId is required" }, 400);
  }
  // This endpoint only ever promotes — there is no demote path (see the
  // spec's Global Constraints). Any role other than 'admin' is rejected.
  if (role !== "admin") {
    return jsonResponse({ error: "role must be 'admin'" }, 400);
  }

  const { error } = await adminClient.from("profiles").update({ role: "admin" }).eq("id", userId);
  if (error) {
    return jsonResponse({ error: error.message }, 400);
  }

  return jsonResponse({ ok: true });
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    const adminClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    );
    return handleSetRole(req, adminClient as unknown as SetRoleAdminClient);
  });
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `deno test --allow-net supabase/functions/set-member-role/index.test.ts`
Expected: PASS (3/3)

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/set-member-role/index.ts supabase/functions/set-member-role/index.test.ts
git commit -m "feat: add set-member-role Edge Function"
```

---

### Task 6: `Profile` model — add `role` field

**Files:**
- Modify: `lib/shared/models/profile.dart`
- Test: `test/shared/models/profile_test.dart` (existing file — its two existing cases are updated in place to add `role` to their JSON fixtures, plus three new cases; see Step 1 for the exact resulting file)

**Interfaces:**
- Consumes: nothing new
- Produces: `Profile` gains `final String role` (required constructor param), included in `fromJson`/`toJson`/`==`/`hashCode`

- [ ] **Step 1: Write the failing test**

The existing `test/shared/models/profile_test.dart` constructs `Profile` only via `Profile.fromJson(json)` (never the direct named constructor), and neither existing test's `json` fixture includes a `role` key. Once `role` becomes required and is parsed via `json['role'] as String`, both existing tests would throw a `TypeError` on a null cast unless their fixtures are updated — so this step replaces the whole file (existing cases updated in place, three new cases added), rather than just appending:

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
      'role': 'member',
    };
    final profile = Profile.fromJson(json);
    expect(profile.id, '00000000-0000-0000-0000-000000000001');
    expect(profile.fullName, 'Mogappair Admin');
    expect(profile.preferredSiteId, 1);
    expect(profile.role, 'member');
    expect(profile.toJson(), json);
  });

  test('Profile handles null preferredSiteId (All sites)', () {
    final profile = Profile.fromJson({
      'id': 'u1',
      'full_name': 'Someone',
      'preferred_site_id': null,
      'role': 'member',
    });
    expect(profile.preferredSiteId, isNull);
  });

  test('fromJson parses role', () {
    final profile = Profile.fromJson({
      'id': 'u1',
      'full_name': 'Priya',
      'preferred_site_id': 1,
      'role': 'admin',
    });
    expect(profile.role, 'admin');
  });

  test('toJson includes role', () {
    const profile = Profile(id: 'u1', fullName: 'Priya', role: 'member');
    expect(profile.toJson()['role'], 'member');
  });

  test('equality includes role', () {
    const a = Profile(id: 'u1', fullName: 'Priya', role: 'member');
    const b = Profile(id: 'u1', fullName: 'Priya', role: 'admin');
    expect(a == b, false);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/shared/models/profile_test.dart`
Expected: FAIL — `role` is not a defined named parameter on `Profile`'s constructor, so both the updated existing cases and the three new cases fail to compile.

- [ ] **Step 3: Implement**

```dart
// lib/shared/models/profile.dart
class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    this.preferredSiteId,
    required this.role,
  });

  final String id;
  final String fullName;
  final int? preferredSiteId;
  final String role;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        id: json['id'] as String,
        fullName: json['full_name'] as String,
        preferredSiteId: json['preferred_site_id'] as int?,
        role: json['role'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'preferred_site_id': preferredSiteId,
        'role': role,
      };

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.fullName == fullName &&
      other.preferredSiteId == preferredSiteId &&
      other.role == role;

  @override
  int get hashCode => Object.hash(id, fullName, preferredSiteId, role);
}
```

- [ ] **Step 4: Update the one remaining call site that constructs a `Profile` directly**

`test/shared/models/profile_test.dart` is already fully updated by Step 1 (it only ever used `Profile.fromJson`, not the direct constructor). The one other direct-construction call site in the codebase is `test/shared/providers/profile_provider_test.dart`:

```dart
const expected = Profile(id: 'u1', fullName: 'Mogappair Admin', preferredSiteId: 1, role: 'member');
```

(adding `role: 'member'` to the existing line). Re-run the full suite (Step 5) to catch any other call site this misses — a compile error will name the exact file and line.

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test`
Expected: PASS, all tests (no compile errors from other `Profile(...)` call sites)

- [ ] **Step 6: Commit**

```bash
git add lib/shared/models/profile.dart test/shared/models/profile_test.dart test/shared/providers/profile_provider_test.dart
git commit -m "feat: add role field to Profile model"
```

---

### Task 7: Members repository + providers

**Files:**
- Create: `lib/features/members/members_repository.dart`
- Create: `lib/features/members/members_provider.dart`
- Test: `test/features/members/members_provider_test.dart`

**Interfaces:**
- Consumes: `Profile` (Task 6), `AppSupabase.client` (existing, `lib/core/supabase_client.dart`)
- Produces: `abstract class MembersRepository { Future<List<Profile>> fetchAllMembers(); Future<String?> inviteMember(String email); Future<String?> removeMember(String userId); Future<String?> promoteMember(String userId); }`, `class SupabaseMembersRepository implements MembersRepository`, `final membersRepositoryProvider = Provider<MembersRepository>(...)`, `final membersListProvider = FutureProvider<List<Profile>>(...)`, `final membersActionsProvider = Provider<MembersActions>(...)` where `class MembersActions` exposes `inviteMember`/`removeMember`/`promoteMember` methods that delegate to the repository and then invalidate `membersListProvider` on success.

Each repository method returns `String?` (an error message, or `null` on success) — mirroring the existing `AuthRepository.signIn` convention (`lib/features/auth/auth_repository.dart`), not a thrown exception, so the UI layer's error-handling pattern stays consistent across the app.

- [ ] **Step 1: Write the failing test**

```dart
// test/features/members/members_provider_test.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/features/members/members_provider.dart';
import 'package:mikro_admin/features/members/members_repository.dart';

class FakeMembersRepository implements MembersRepository {
  List<Profile> members;
  String? inviteError;
  String? removeError;
  String? promoteError;
  String? lastInvitedEmail;
  String? lastRemovedUserId;
  String? lastPromotedUserId;

  FakeMembersRepository(this.members);

  @override
  Future<List<Profile>> fetchAllMembers() async => members;

  @override
  Future<String?> inviteMember(String email) async {
    lastInvitedEmail = email;
    return inviteError;
  }

  @override
  Future<String?> removeMember(String userId) async {
    lastRemovedUserId = userId;
    return removeError;
  }

  @override
  Future<String?> promoteMember(String userId) async {
    lastPromotedUserId = userId;
    return promoteError;
  }
}

void main() {
  const admin = Profile(id: 'a1', fullName: 'Admin One', role: 'admin');
  const member = Profile(id: 'm1', fullName: 'Member One', role: 'member');

  test('membersListProvider returns members from the repository', () async {
    final fake = FakeMembersRepository([admin, member]);
    final container = ProviderContainer(overrides: [
      membersRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final members = await container.read(membersListProvider.future);
    expect(members, [admin, member]);
  });

  test('inviteMember delegates to the repository with the given email', () async {
    final fake = FakeMembersRepository([admin]);
    final container = ProviderContainer(overrides: [
      membersRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final error = await container.read(membersActionsProvider).inviteMember('new@example.com');
    expect(error, isNull);
    expect(fake.lastInvitedEmail, 'new@example.com');
  });

  test('removeMember delegates to the repository with the given userId', () async {
    final fake = FakeMembersRepository([admin, member]);
    final container = ProviderContainer(overrides: [
      membersRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final error = await container.read(membersActionsProvider).removeMember('m1');
    expect(error, isNull);
    expect(fake.lastRemovedUserId, 'm1');
  });

  test('promoteMember delegates to the repository with the given userId', () async {
    final fake = FakeMembersRepository([admin, member]);
    final container = ProviderContainer(overrides: [
      membersRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final error = await container.read(membersActionsProvider).promoteMember('m1');
    expect(error, isNull);
    expect(fake.lastPromotedUserId, 'm1');
  });

  test('inviteMember surfaces a repository error', () async {
    final fake = FakeMembersRepository([admin])..inviteError = 'This email is already a member';
    final container = ProviderContainer(overrides: [
      membersRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final error = await container.read(membersActionsProvider).inviteMember('existing@example.com');
    expect(error, 'This email is already a member');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/members/members_provider_test.dart`
Expected: FAIL — `members_provider.dart`/`members_repository.dart` do not exist.

- [ ] **Step 3: Implement the repository**

```dart
// lib/features/members/members_repository.dart
import '../../shared/models/profile.dart';

abstract class MembersRepository {
  Future<List<Profile>> fetchAllMembers();
  Future<String?> inviteMember(String email);
  Future<String?> removeMember(String userId);
  Future<String?> promoteMember(String userId);
}

class SupabaseMembersRepository implements MembersRepository {
  SupabaseMembersRepository(this._client);

  final dynamic _client; // SupabaseClient, kept dynamic per the existing profile_provider.dart pattern

  @override
  Future<List<Profile>> fetchAllMembers() async {
    final rows = await _client.from('profiles').select() as List<dynamic>;
    return rows.map((row) => Profile.fromJson(row as Map<String, dynamic>)).toList();
  }

  @override
  Future<String?> inviteMember(String email) =>
      _invokeAndExtractError('invite-member', {'email': email});

  @override
  Future<String?> removeMember(String userId) =>
      _invokeAndExtractError('remove-member', {'userId': userId});

  @override
  Future<String?> promoteMember(String userId) =>
      _invokeAndExtractError('set-member-role', {'userId': userId, 'role': 'admin'});

  // IMPORTANT — verify before trusting this as written:
  // supabase_flutter's FunctionsClient.invoke() may either (a) return
  // normally with the error JSON body available on `response.data` for
  // non-2xx responses, or (b) throw a FunctionException for non-2xx
  // responses instead, depending on the installed package version. This
  // is the same category of version-sensitive API assumption that broke
  // in the Foundation phase (riverpod's StateProvider/StreamProvider —
  // see lib/features/auth/auth_provider.dart's comments). Before trusting
  // this implementation, write a quick throwaway script or check the
  // installed `supabase_flutter` version's `functions_client.dart`
  // source directly to confirm which behavior applies, then adjust the
  // catch block below accordingly (e.g. if it throws a FunctionException
  // with a `.details` or `.reasonPhrase` field containing the response
  // body, parse the `error` key out of that instead of stringifying the
  // whole exception). Do not silently assume this code is correct.
  Future<String?> _invokeAndExtractError(String functionName, Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(functionName, body: body);
      final data = response.data as Map<String, dynamic>?;
      if (data != null && data['error'] != null) return data['error'] as String;
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}
```

- [ ] **Step 4: Implement the providers**

```dart
// lib/features/members/members_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/supabase_client.dart';
import '../../shared/models/profile.dart';
import 'members_repository.dart';

final membersRepositoryProvider = Provider<MembersRepository>((ref) {
  return SupabaseMembersRepository(AppSupabase.client);
});

final membersListProvider = FutureProvider<List<Profile>>((ref) {
  return ref.watch(membersRepositoryProvider).fetchAllMembers();
});

class MembersActions {
  MembersActions(this._ref, this._repo);

  final Ref _ref;
  final MembersRepository _repo;

  Future<String?> inviteMember(String email) async {
    final error = await _repo.inviteMember(email);
    if (error == null) _ref.invalidate(membersListProvider);
    return error;
  }

  Future<String?> removeMember(String userId) async {
    final error = await _repo.removeMember(userId);
    if (error == null) _ref.invalidate(membersListProvider);
    return error;
  }

  Future<String?> promoteMember(String userId) async {
    final error = await _repo.promoteMember(userId);
    if (error == null) _ref.invalidate(membersListProvider);
    return error;
  }
}

final membersActionsProvider = Provider<MembersActions>((ref) {
  return MembersActions(ref, ref.watch(membersRepositoryProvider));
});
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/features/members/members_provider_test.dart`
Expected: PASS (5/5)

- [ ] **Step 6: Run the full suite**

Run: `flutter test`
Expected: PASS, no regressions

- [ ] **Step 7: Commit**

```bash
git add lib/features/members/members_repository.dart lib/features/members/members_provider.dart test/features/members/members_provider_test.dart
git commit -m "feat: add members repository and Riverpod providers"
```

---

### Task 8: `MembersScreen` widget

**Files:**
- Create: `lib/features/members/members_screen.dart`
- Test: `test/features/members/members_screen_test.dart`

**Interfaces:**
- Consumes: `profileProvider` (existing, `lib/shared/providers/profile_provider.dart`), `membersListProvider`/`membersActionsProvider` (Task 7), `AppColors` (existing, `lib/core/theme.dart`), `EmptyState` (existing, `lib/shared/widgets/empty_state.dart`)
- Produces: `class MembersScreen extends ConsumerWidget`

- [ ] **Step 1: Write the failing test**

```dart
// test/features/members/members_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/members/members_provider.dart';
import 'package:mikro_admin/features/members/members_repository.dart';
import 'package:mikro_admin/features/members/members_screen.dart';
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class FakeMembersRepository implements MembersRepository {
  List<Profile> members;
  String? lastRemovedUserId;
  String? lastPromotedUserId;
  String? lastInvitedEmail;

  FakeMembersRepository(this.members);

  @override
  Future<List<Profile>> fetchAllMembers() async => members;

  @override
  Future<String?> inviteMember(String email) async {
    lastInvitedEmail = email;
    return null;
  }

  @override
  Future<String?> removeMember(String userId) async {
    lastRemovedUserId = userId;
    return null;
  }

  @override
  Future<String?> promoteMember(String userId) async {
    lastPromotedUserId = userId;
    return null;
  }
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.profile);
  final Profile profile;

  @override
  Future<Profile> fetchProfile(String userId) async => profile;
}

void main() {
  const adminProfile = Profile(id: 'a1', fullName: 'Admin One', role: 'admin');
  const memberProfile = Profile(id: 'm1', fullName: 'Member One', role: 'member');

  testWidgets('shows access-denied empty state for a non-admin', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('m1'),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository(memberProfile)),
        membersRepositoryProvider.overrideWithValue(FakeMembersRepository([adminProfile, memberProfile])),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text("You don't have access to this page"), findsOneWidget);
    expect(find.text('Admin One'), findsNothing);
  });

  testWidgets('shows the member table for an admin, without a Remove button on their own row', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('a1'),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository(adminProfile)),
        membersRepositoryProvider.overrideWithValue(FakeMembersRepository([adminProfile, memberProfile])),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Admin One'), findsOneWidget);
    expect(find.text('Member One'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Remove'), findsOneWidget); // only Member One's row
    expect(find.widgetWithText(TextButton, 'Make Admin'), findsOneWidget); // only Member One's row
  });

  testWidgets('tapping remove on a member calls removeMember after confirming', (tester) async {
    final fakeMembers = FakeMembersRepository([adminProfile, memberProfile]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('a1'),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository(adminProfile)),
        membersRepositoryProvider.overrideWithValue(fakeMembers),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Confirm'));
    await tester.pumpAndSettle();

    expect(fakeMembers.lastRemovedUserId, 'm1');
  });

  testWidgets('invite dialog calls inviteMember with the entered email', (tester) async {
    final fakeMembers = FakeMembersRepository([adminProfile]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('a1'),
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository(adminProfile)),
        membersRepositoryProvider.overrideWithValue(fakeMembers),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, '+ Invite member'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('invite_email_field')), 'new@example.com');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Send invite'));
    await tester.pumpAndSettle();

    expect(fakeMembers.lastInvitedEmail, 'new@example.com');
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/members/members_screen_test.dart`
Expected: FAIL — `members_screen.dart` does not exist.

- [ ] **Step 3: Implement**

```dart
// lib/features/members/members_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../shared/models/profile.dart';
import '../../shared/providers/profile_provider.dart';
import '../../shared/widgets/empty_state.dart';
import 'members_provider.dart';

class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final role = profileAsync.value?.role;

    if (role != 'admin') {
      return const EmptyState(message: "You don't have access to this page");
    }

    final currentUserId = ref.watch(currentUserIdProvider);
    final membersAsync = ref.watch(membersListProvider);

    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Members', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ElevatedButton(
                  onPressed: () => _showInviteDialog(context, ref),
                  child: const Text('+ Invite member'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: membersAsync.when(
                data: (members) => ListView(
                  children: members
                      .map((m) => _MemberRow(
                            profile: m,
                            isSelf: m.id == currentUserId,
                            onRemove: () => _confirmRemove(context, ref, m),
                            onPromote: () => ref.read(membersActionsProvider).promoteMember(m.id),
                          ))
                      .toList(),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text(error.toString())),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmRemove(BuildContext context, WidgetRef ref, Profile profile) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text("Permanently delete ${profile.fullName}'s account?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(membersActionsProvider).removeMember(profile.id);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  void _showInviteDialog(BuildContext context, WidgetRef ref) {
    final emailController = TextEditingController();
    String? errorText;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Invite member'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('invite_email_field'),
                controller: emailController,
                decoration: const InputDecoration(labelText: 'Email'),
                keyboardType: TextInputType.emailAddress,
              ),
              if (errorText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(errorText!, style: const TextStyle(color: AppColors.primaryRed)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final error = await ref.read(membersActionsProvider).inviteMember(emailController.text.trim());
                if (error == null) {
                  Navigator.of(dialogContext).pop();
                } else {
                  setState(() => errorText = error);
                }
              },
              child: const Text('Send invite'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.profile,
    required this.isSelf,
    required this.onRemove,
    required this.onPromote,
  });

  final Profile profile;
  final bool isSelf;
  final VoidCallback onRemove;
  final VoidCallback onPromote;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(profile.fullName),
      subtitle: Text(profile.role),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (profile.role != 'admin') TextButton(onPressed: onPromote, child: const Text('Make Admin')),
          if (!isSelf) TextButton(onPressed: onRemove, child: const Text('Remove')),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/members/members_screen_test.dart`
Expected: PASS (4/4)

- [ ] **Step 5: Run the full suite**

Run: `flutter test`
Expected: PASS, no regressions

- [ ] **Step 6: Commit**

```bash
git add lib/features/members/members_screen.dart test/features/members/members_screen_test.dart
git commit -m "feat: add Members screen with invite and remove/promote actions"
```

---

### Task 9: `AcceptInviteScreen` widget

**Files:**
- Create: `lib/features/auth/accept_invite_screen.dart`
- Test: `test/features/auth/accept_invite_screen_test.dart`

**Interfaces:**
- Consumes: `AppColors` (existing, `lib/core/theme.dart`)
- Produces: `abstract class PasswordSetter { Future<String?> setPassword(String password); }` (a small seam so the widget test doesn't need a real Supabase client), `class SupabasePasswordSetter implements PasswordSetter`, `final passwordSetterProvider = Provider<PasswordSetter>(...)`, `class AcceptInviteScreen extends ConsumerStatefulWidget`

- [ ] **Step 1: Write the failing test**

```dart
// test/features/auth/accept_invite_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/accept_invite_screen.dart';

class FakePasswordSetter implements PasswordSetter {
  String? lastPassword;
  String? errorToReturn;

  @override
  Future<String?> setPassword(String password) async {
    lastPassword = password;
    return errorToReturn;
  }
}

void main() {
  testWidgets('submitting a password calls setPassword', (tester) async {
    final fake = FakePasswordSetter();
    var navigatedHome = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [passwordSetterProvider.overrideWithValue(fake)],
      child: MaterialApp(
        home: AcceptInviteScreen(onSuccess: () => navigatedHome = true),
      ),
    ));

    await tester.enterText(find.byKey(const Key('accept_invite_password_field')), 'newPassword123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Set password'));
    await tester.pumpAndSettle();

    expect(fake.lastPassword, 'newPassword123');
    expect(navigatedHome, true);
  });

  testWidgets('shows an error message on failure and does not navigate', (tester) async {
    final fake = FakePasswordSetter()..errorToReturn = 'Password too short';
    var navigatedHome = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [passwordSetterProvider.overrideWithValue(fake)],
      child: MaterialApp(
        home: AcceptInviteScreen(onSuccess: () => navigatedHome = true),
      ),
    ));

    await tester.enterText(find.byKey(const Key('accept_invite_password_field')), 'short');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Set password'));
    await tester.pumpAndSettle();

    expect(find.text('Password too short'), findsOneWidget);
    expect(navigatedHome, false);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/auth/accept_invite_screen_test.dart`
Expected: FAIL — `accept_invite_screen.dart` does not exist.

- [ ] **Step 3: Implement**

```dart
// lib/features/auth/accept_invite_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase_client.dart';
import '../../core/theme.dart';

abstract class PasswordSetter {
  Future<String?> setPassword(String password);
}

class SupabasePasswordSetter implements PasswordSetter {
  SupabasePasswordSetter(this._client);

  // Typed as the concrete SupabaseClient (not `dynamic`), matching
  // lib/features/auth/auth_repository.dart's existing pattern — this
  // call needs the real `UserAttributes` type from supabase_flutter,
  // which a `dynamic`-typed client cannot substitute: passing a
  // hand-rolled stand-in object to `updateUser` would fail at runtime
  // with a TypeError, since Dart's dynamic dispatch still enforces the
  // real method's parameter type even when the call site is untyped.
  final SupabaseClient _client;

  @override
  Future<String?> setPassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }
}

final passwordSetterProvider = Provider<PasswordSetter>((ref) {
  return SupabasePasswordSetter(AppSupabase.client);
});

class AcceptInviteScreen extends ConsumerStatefulWidget {
  const AcceptInviteScreen({super.key, required this.onSuccess});

  final VoidCallback onSuccess;

  @override
  ConsumerState<AcceptInviteScreen> createState() => _AcceptInviteScreenState();
}

class _AcceptInviteScreenState extends ConsumerState<AcceptInviteScreen> {
  final _passwordController = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                    'Set your password',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primaryRed),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    key: const Key('accept_invite_password_field'),
                    controller: _passwordController,
                    decoration: const InputDecoration(labelText: 'Password'),
                    obscureText: true,
                  ),
                  const SizedBox(height: 20),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!, style: const TextStyle(color: AppColors.primaryRed)),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Set password'),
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

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final error = await ref.read(passwordSetterProvider).setPassword(_passwordController.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error == null) {
      widget.onSuccess();
    } else {
      setState(() => _error = error);
    }
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/auth/accept_invite_screen_test.dart`
Expected: PASS (2/2)

- [ ] **Step 5: Run the full suite**

Run: `flutter test`
Expected: PASS, no regressions

- [ ] **Step 6: Commit**

```bash
git add lib/features/auth/accept_invite_screen.dart test/features/auth/accept_invite_screen_test.dart
git commit -m "feat: add Accept Invite screen"
```

---

### Task 10: Router wiring — `/members` and `/accept-invite`

**Files:**
- Modify: `lib/main.dart`
- Test: `test/main_smoke_test.dart` (existing file — add cases)

**Interfaces:**
- Consumes: `MembersScreen` (Task 8), `AcceptInviteScreen` (Task 9), everything already wired in `main.dart`
- Produces: two additional `GoRoute`s in the existing `routerProvider`

- [ ] **Step 1: Write the failing test**

Read the existing `test/main_smoke_test.dart` first to see its current structure (it builds its own `GoRouter` directly, per the Foundation phase's established pattern — it does not import `main.dart`'s `routerProvider`), then add:

```dart
testWidgets('navigating to /members shows the Members screen for an admin', (tester) async {
  final router = GoRouter(
    initialLocation: '/members',
    redirect: (context, state) => authRedirect(isLoggedIn: true, location: state.matchedLocation),
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/members',
        builder: (context, state) => Consumer(
          builder: (context, ref, _) => AppShell(
            currentPath: '/members',
            onNavigate: (path) => context.go(path),
            onSignOut: () {},
            child: const MembersScreen(),
          ),
        ),
      ),
    ],
  );

  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('a1'),
      profileRepositoryProvider.overrideWithValue(_FakeAdminProfileRepository()),
      membersRepositoryProvider.overrideWithValue(_FakeEmptyMembersRepository()),
    ],
    child: MaterialApp.router(routerConfig: router, theme: buildAppTheme()),
  ));
  await tester.pumpAndSettle();

  expect(find.text('Members'), findsOneWidget);
});

testWidgets('navigating to /accept-invite shows the Accept Invite screen', (tester) async {
  final router = GoRouter(
    initialLocation: '/accept-invite',
    redirect: (context, state) => authRedirect(isLoggedIn: true, location: state.matchedLocation),
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/accept-invite',
        builder: (context, state) => AcceptInviteScreen(onSuccess: () => context.go('/')),
      ),
    ],
  );

  await tester.pumpWidget(ProviderScope(
    overrides: [passwordSetterProvider.overrideWithValue(_FakeNoopPasswordSetter())],
    child: MaterialApp.router(routerConfig: router, theme: buildAppTheme()),
  ));
  await tester.pumpAndSettle();

  expect(find.text('Set your password'), findsOneWidget);
});
```

Add these supporting fakes and imports to the top of the test file (alongside the existing `FakeAuthRepository`):

```dart
import 'package:mikro_admin/features/auth/accept_invite_screen.dart';
import 'package:mikro_admin/features/members/members_provider.dart';
import 'package:mikro_admin/features/members/members_repository.dart';
import 'package:mikro_admin/features/members/members_screen.dart';
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class _FakeAdminProfileRepository implements ProfileRepository {
  @override
  Future<Profile> fetchProfile(String userId) async =>
      const Profile(id: 'a1', fullName: 'Admin One', role: 'admin');
}

class _FakeEmptyMembersRepository implements MembersRepository {
  @override
  Future<List<Profile>> fetchAllMembers() async => [];
  @override
  Future<String?> inviteMember(String email) async => null;
  @override
  Future<String?> removeMember(String userId) async => null;
  @override
  Future<String?> promoteMember(String userId) async => null;
}

class _FakeNoopPasswordSetter implements PasswordSetter {
  @override
  Future<String?> setPassword(String password) async => null;
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/main_smoke_test.dart`
Expected: FAIL — compile errors, since `/members` and `/accept-invite` routes/screens aren't wired into `main.dart` yet (this test builds its own router, so it will actually compile and run against the imports above once they exist — the FAIL here is expected to be from `main.dart`'s `routerProvider` not yet having these routes, which the next test in Step 2b checks directly; for this test file specifically, since it builds its own local `GoRouter`, the imports themselves will compile once Tasks 8/9 are done — if this test unexpectedly passes at this point, that's fine and expected, same as the Foundation phase's original Task 15 noted for its own smoke test; proceed to Step 3 regardless to add the routes to the real `routerProvider`).

- [ ] **Step 3: Add the routes to `main.dart`**

In `lib/main.dart`, add these imports:

```dart
import 'features/auth/accept_invite_screen.dart';
import 'features/members/members_screen.dart';
```

And add these two `GoRoute`s to the existing `routes` list inside `routerProvider` (alongside the existing `/login` and `/` routes):

```dart
GoRoute(
  path: '/accept-invite',
  builder: (context, state) => AcceptInviteScreen(onSuccess: () => context.go('/')),
),
GoRoute(
  path: '/members',
  builder: (context, state) => Consumer(
    builder: (context, ref, _) => AppShell(
      currentPath: '/members',
      onNavigate: (path) => context.go(path),
      onSignOut: () => ref.read(authControllerProvider.notifier).signOut(),
      child: const MembersScreen(),
    ),
  ),
),
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/main_smoke_test.dart`
Expected: PASS, all tests in this file including the two new ones

- [ ] **Step 5: Run the full suite**

Run: `flutter test`
Expected: PASS, no regressions

- [ ] **Step 6: Commit**

```bash
git add lib/main.dart test/main_smoke_test.dart
git commit -m "feat: wire /members and /accept-invite routes"
```

---

### Task 11: `AppShell` sidebar — conditional "Members" nav item

**Files:**
- Modify: `lib/shared/widgets/app_shell.dart`
- Test: `test/shared/widgets/app_shell_test.dart` (existing file — add cases)

**Interfaces:**
- Consumes: `profileProvider` (existing)
- Produces: no new public interface — `_Sidebar` gains a conditional extra `NavItem`-shaped row when the current user is an admin

`kNavItems` (the existing const list) stays exactly as-is per the Global Constraints; "Members" is layered on top as an extra row in `_Sidebar`, not added to the const list, since its visibility is conditional on role rather than fixed for everyone.

- [ ] **Step 1: Write the failing test**

Read the existing `test/shared/widgets/app_shell_test.dart` first (it currently overrides only `currentUserIdProvider` per the Foundation phase), then add:

```dart
testWidgets('shows a Members nav item for an admin', (tester) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('a1'),
      profileRepositoryProvider.overrideWithValue(_FakeProfileRepository(
        const Profile(id: 'a1', fullName: 'Admin One', role: 'admin'),
      )),
    ],
    child: MaterialApp(
      home: AppShell(
        currentPath: '/',
        onNavigate: (_) {},
        onSignOut: () {},
        child: const SizedBox(),
      ),
    ),
  ));
  await tester.pumpAndSettle();

  expect(find.text('Members'), findsOneWidget);
});

testWidgets('hides the Members nav item for a non-admin', (tester) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('m1'),
      profileRepositoryProvider.overrideWithValue(_FakeProfileRepository(
        const Profile(id: 'm1', fullName: 'Member One', role: 'member'),
      )),
    ],
    child: MaterialApp(
      home: AppShell(
        currentPath: '/',
        onNavigate: (_) {},
        onSignOut: () {},
        child: const SizedBox(),
      ),
    ),
  ));
  await tester.pumpAndSettle();

  expect(find.text('Members'), findsNothing);
});
```

Add these imports and this fake to the top of the test file:

```dart
import 'package:mikro_admin/shared/models/profile.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class _FakeProfileRepository implements ProfileRepository {
  _FakeProfileRepository(this.profile);
  final Profile profile;

  @override
  Future<Profile> fetchProfile(String userId) async => profile;
}
```

Note: the three existing tests in this file all override `currentUserIdProvider.overrideWithValue(null)` and never override `profileRepositoryProvider`. This is safe and requires no changes: `profileProvider`'s implementation (`lib/shared/providers/profile_provider.dart`) returns `null` immediately whenever `currentUserIdProvider` is `null`, without ever calling `profileRepositoryProvider().fetchProfile()` — so `isAdmin` correctly evaluates to `false` in all three existing tests without needing a `_FakeProfileRepository` override. Only the two new tests above need one, since they set a real (non-null) `currentUserIdProvider` value.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/shared/widgets/app_shell_test.dart`
Expected: FAIL — no "Members" text found for the admin case (feature doesn't exist yet).

- [ ] **Step 3: Implement**

In `lib/shared/widgets/app_shell.dart`, add the import:

```dart
import '../providers/profile_provider.dart';
```

(likely already present via the existing `profileProvider` import — check first and don't duplicate.)

Modify `AppShell.build` to read the role and pass it to `_Sidebar`:

```dart
@override
Widget build(BuildContext context, WidgetRef ref) {
  final profileAsync = ref.watch(profileProvider);
  final isAdmin = profileAsync.value?.role == 'admin';

  return Scaffold(
    body: Row(
      children: [
        _Sidebar(currentPath: currentPath, onNavigate: onNavigate, isAdmin: isAdmin),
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
```

Modify `_Sidebar` to accept `isAdmin` and conditionally render the extra item:

```dart
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.currentPath, required this.onNavigate, required this.isAdmin});

  final String currentPath;
  final void Function(String path) onNavigate;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final items = [
      ...kNavItems,
      if (isAdmin) const NavItem(label: 'Members', icon: Icons.people_outline, path: '/members'),
    ];

    return SizedBox(
      width: 200,
      child: Material(
        color: AppColors.surface,
        child: ListView(
          children: items.map((item) {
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
      ),
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/shared/widgets/app_shell_test.dart`
Expected: PASS, all tests in this file including the two new ones

- [ ] **Step 5: Run the full suite**

Run: `flutter test`
Expected: PASS, no regressions

- [ ] **Step 6: Commit**

```bash
git add lib/shared/widgets/app_shell.dart test/shared/widgets/app_shell_test.dart
git commit -m "feat: show Members nav item in sidebar for admins"
```

---

### Task 12: Deployment & manual verification

This task has no new source code — it applies the migration and Edge Functions to the live Supabase project and verifies the end-to-end flow in a browser, following the same "manual verification" pattern as the Foundation phase's final task.

- [ ] **Step 1: Apply the database migration**

In the Supabase dashboard (project `mtectlbiciqfzeorqjfk`) → SQL Editor, run the full contents of `docs/superpowers/specs/2026-07-05-team-members-migration.sql` (Task 1). Verify: `select column_name from information_schema.columns where table_name = 'profiles' and column_name = 'role';` returns one row.

- [ ] **Step 2: Set the required Supabase secrets**

```bash
npx supabase login
npx supabase link --project-ref mtectlbiciqfzeorqjfk
npx supabase secrets set APP_URL=https://mikroadmin-nine.vercel.app
```

`SUPABASE_SERVICE_ROLE_KEY` and `SUPABASE_URL` are already available to Edge Functions automatically (Supabase injects these two by default) — no need to set them manually.

- [ ] **Step 3: Deploy the three Edge Functions**

```bash
npx supabase functions deploy invite-member
npx supabase functions deploy remove-member
npx supabase functions deploy set-member-role
```

- [ ] **Step 4: Create the first Admin account (one-time, per the spec's Section 7)**

In the Supabase dashboard → Authentication → Add user, create your own account. Then in SQL Editor:
```sql
update profiles set role = 'admin' where id = '<your-uuid-from-the-Auth-users-list>';
```

- [ ] **Step 5: Build and deploy the Flutter app**

```bash
flutter build web --dart-define=SUPABASE_URL=https://mtectlbiciqfzeorqjfk.supabase.co --dart-define=SUPABASE_ANON_KEY=<the-anon-key>
rm -rf .vercel/output && mkdir -p .vercel/output/static
cp -r build/web/* .vercel/output/static/
echo '{"version":3}' > .vercel/output/config.json
vercel deploy --prebuilt --prod
```

- [ ] **Step 6: Verify the end-to-end flow in a browser**

1. Sign in as the Admin account created in Step 4 — confirm a "Members" item now appears in the sidebar.
2. Navigate to `/members` — confirm your own account is listed with no Remove button on your own row.
3. Click "+ Invite member", enter a real email address you control, submit — confirm no error is shown.
4. Check that email's inbox for the Supabase invite email; click its link — confirm it lands on `/accept-invite` showing "Set your password".
5. Set a password — confirm it navigates to `/` and the app shell loads normally (no "Members" item, since this new account defaults to `role = 'member'`).
6. Back in the Admin's browser session, refresh `/members` — confirm the new member now appears with a "Make Admin" button and a "Remove" button.
7. Click "Make Admin" on the new member, refresh — confirm their row now shows no "Make Admin" button (already admin) and still has a "Remove" button (since you, the original admin, are viewing — not their own row).

Report the outcome of each step back before closing out this phase.

---

## What's Next

Once Task 12's manual verification passes, dispatch a final whole-branch code reviewer (most capable model available) covering the merge-base-to-HEAD diff, per `superpowers:subagent-driven-development`'s process — paying particular attention to: the `no_self_role_change` trigger's `service_role` exemption (Task 1), the three Edge Functions' admin-guard consistency (Tasks 2–5), and whether the `dynamic _client` pattern in `SupabaseMembersRepository` (Task 7) — following the same convention flagged as an Important, plan-mandated finding in the Foundation phase's final review — should be revisited now that a second repository uses it. Then invoke `superpowers:finishing-a-development-branch` to decide on merge/PR/cleanup, exactly as was done for the Foundation phase.
