import { assertEquals } from "jsr:@std/assert@1";
import { handleInvite } from "./index.ts";
import type { OrgRole } from "../_shared/org_guard.ts";

const ORG_ID = "org-1";

class FakeInviteAdminClient {
  public invitedEmail: string | null = null;
  public invitedOptions: { redirectTo?: string } | null = null;
  public insertedMemberships: Array<{ organization_id: string; user_id: string; role: OrgRole }> = [];

  private callerId: string;
  private memberships = new Map<string, OrgRole>(); // key: `${orgId}:${userId}`
  private emailToUserId = new Map<string, string>();
  private inviteError: { message: string } | null;
  private inviteUserId: string;

  constructor(options: {
    callerId?: string;
    callerRole?: OrgRole;
    emailToUserId?: Record<string, string>;
    existingMemberships?: Array<{ organizationId: string; userId: string; role: OrgRole }>;
    inviteError?: { message: string } | null;
    inviteUserId?: string;
  } = {}) {
    this.callerId = options.callerId ?? "caller-1";
    if (options.callerRole) {
      this.memberships.set(`${ORG_ID}:${this.callerId}`, options.callerRole);
    }
    for (const [email, userId] of Object.entries(options.emailToUserId ?? {})) {
      this.emailToUserId.set(email, userId);
    }
    for (const m of options.existingMemberships ?? []) {
      this.memberships.set(`${m.organizationId}:${m.userId}`, m.role);
    }
    this.inviteError = options.inviteError ?? null;
    this.inviteUserId = options.inviteUserId ?? "new-user-1";
  }

  auth = {
    getUser: async (_jwt: string) => ({ data: { user: { id: this.callerId } }, error: null }),
    admin: {
      inviteUserByEmail: async (email: string, options: { redirectTo?: string }) => {
        this.invitedEmail = email;
        this.invitedOptions = options;
        if (this.inviteError) return { data: null, error: this.inviteError };
        return { data: { user: { id: this.inviteUserId } }, error: null };
      },
    },
  };

  from(_table: string) {
    const memberships = this.memberships;
    const inserted = this.insertedMemberships;
    return {
      select: (_cols: string) => ({
        eq: (_col1: string, orgId: string) => ({
          eq: (_col2: string, userId: string) => ({
            maybeSingle: async () => {
              const role = memberships.get(`${orgId}:${userId}`);
              return { data: role ? { role } : null, error: null };
            },
          }),
        }),
      }),
      insert: async (row: Record<string, unknown>) => {
        inserted.push(row as never);
        return { error: null };
      },
    };
  }

  rpc = async (_fn: string, args: Record<string, unknown>) => {
    const email = args.p_email as string;
    const userId = this.emailToUserId.get(email);
    return { data: userId ?? null, error: null };
  };
}

function reqWith(body: unknown): Request {
  return new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

Deno.test("handleInvite rejects a caller who is not owner/admin of the org", async () => {
  const client = new FakeInviteAdminClient({ callerRole: "member" });
  const res = await handleInvite(
    reqWith({ organizationId: ORG_ID, email: "new@example.com" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 403);
  assertEquals(client.invitedEmail, null);
});

Deno.test("handleInvite rejects a missing organizationId", async () => {
  const client = new FakeInviteAdminClient({ callerRole: "admin" });
  const res = await handleInvite(reqWith({ email: "new@example.com" }), client as unknown as never, "https://app.example.com");
  assertEquals(res.status, 400);
});

Deno.test("handleInvite rejects a missing email", async () => {
  const client = new FakeInviteAdminClient({ callerRole: "admin" });
  const res = await handleInvite(reqWith({ organizationId: ORG_ID }), client as unknown as never, "https://app.example.com");
  assertEquals(res.status, 400);
});

Deno.test("handleInvite rejects role 'owner'", async () => {
  const client = new FakeInviteAdminClient({ callerRole: "admin" });
  const res = await handleInvite(
    reqWith({ organizationId: ORG_ID, email: "new@example.com", role: "owner" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 400);
});

Deno.test("handleInvite invites a brand-new email and inserts membership with the returned user id", async () => {
  const client = new FakeInviteAdminClient({ callerRole: "owner" });
  const res = await handleInvite(
    reqWith({ organizationId: ORG_ID, email: "new@example.com" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 200);
  assertEquals(client.invitedEmail, "new@example.com");
  assertEquals(client.invitedOptions?.redirectTo, "https://app.example.com/accept-invite");
  assertEquals(client.insertedMemberships, [
    { organization_id: ORG_ID, user_id: "new-user-1", role: "member" },
  ]);
});

Deno.test("handleInvite adds an existing user directly without inviting", async () => {
  const client = new FakeInviteAdminClient({
    callerRole: "admin",
    emailToUserId: { "existing@example.com": "existing-user-1" },
  });
  const res = await handleInvite(
    reqWith({ organizationId: ORG_ID, email: "existing@example.com", role: "admin" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.alreadyHadAccount, true);
  assertEquals(client.invitedEmail, null);
  assertEquals(client.insertedMemberships, [
    { organization_id: ORG_ID, user_id: "existing-user-1", role: "admin" },
  ]);
});

Deno.test("handleInvite rejects when the existing user is already a member of this org", async () => {
  const client = new FakeInviteAdminClient({
    callerRole: "admin",
    emailToUserId: { "existing@example.com": "existing-user-1" },
    existingMemberships: [{ organizationId: ORG_ID, userId: "existing-user-1", role: "member" }],
  });
  const res = await handleInvite(
    reqWith({ organizationId: ORG_ID, email: "existing@example.com" }),
    client as unknown as never,
    "https://app.example.com",
  );
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "This person is already a member");
  assertEquals(client.insertedMemberships, []);
});
