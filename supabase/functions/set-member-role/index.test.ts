import { assertEquals } from "jsr:@std/assert@1";
import { handleSetRole } from "./index.ts";
import type { OrgRole } from "../_shared/org_guard.ts";

const ORG_ID = "org-1";

class FakeSetRoleAdminClient {
  public updatedArgs: { organizationId: string; userId: string; role: string } | null = null;

  private callerId: string;
  private memberships: Map<string, OrgRole>;

  constructor(options: {
    callerId?: string;
    callerRole?: OrgRole;
    memberships?: Array<{ userId: string; role: OrgRole }>;
  } = {}) {
    this.callerId = options.callerId ?? "caller-1";
    this.memberships = new Map();
    if (options.callerRole) this.memberships.set(this.callerId, options.callerRole);
    for (const m of options.memberships ?? []) {
      this.memberships.set(m.userId, m.role);
    }
  }

  auth = {
    getUser: async (_jwt: string) => ({ data: { user: { id: this.callerId } }, error: null }),
  };

  from(_table: string) {
    const memberships = this.memberships;
    const self = this;
    return {
      select: (_cols: string) => ({
        eq: (_col1: string, _orgId: string) => ({
          eq: (_col2: string, userId: string) => ({
            maybeSingle: async () => {
              const role = memberships.get(userId);
              return { data: role ? { role } : null, error: null };
            },
          }),
        }),
      }),
      update: (values: Record<string, unknown>) => ({
        eq: (_col1: string, orgId: string) => ({
          eq: async (_col2: string, userId: string) => {
            self.updatedArgs = { organizationId: orgId, userId, role: values.role as string };
            return { error: null };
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

Deno.test("handleSetRole rejects a caller who is not owner/admin", async () => {
  const client = new FakeSetRoleAdminClient({ callerRole: "member" });
  const res = await handleSetRole(
    reqWith({ organizationId: ORG_ID, userId: "other-user", role: "admin" }),
    client as unknown as never,
  );
  assertEquals(res.status, 403);
  assertEquals(client.updatedArgs, null);
});

Deno.test("handleSetRole rejects a role other than admin/member", async () => {
  const client = new FakeSetRoleAdminClient({ callerRole: "owner" });
  const res = await handleSetRole(
    reqWith({ organizationId: ORG_ID, userId: "other-user", role: "owner" }),
    client as unknown as never,
  );
  assertEquals(res.status, 400);
});

Deno.test("handleSetRole rejects changing your own role", async () => {
  const client = new FakeSetRoleAdminClient({ callerId: "admin-1", callerRole: "admin" });
  const res = await handleSetRole(
    reqWith({ organizationId: ORG_ID, userId: "admin-1", role: "member" }),
    client as unknown as never,
  );
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "You cannot change your own role");
});

Deno.test("handleSetRole rejects changing the owner's role", async () => {
  const client = new FakeSetRoleAdminClient({
    callerId: "admin-1",
    callerRole: "admin",
    memberships: [{ userId: "owner-1", role: "owner" }],
  });
  const res = await handleSetRole(
    reqWith({ organizationId: ORG_ID, userId: "owner-1", role: "member" }),
    client as unknown as never,
  );
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "The organization owner's role cannot be changed");
});

Deno.test("handleSetRole promotes a member to admin", async () => {
  const client = new FakeSetRoleAdminClient({
    callerId: "owner-1",
    callerRole: "owner",
    memberships: [{ userId: "member-1", role: "member" }],
  });
  const res = await handleSetRole(
    reqWith({ organizationId: ORG_ID, userId: "member-1", role: "admin" }),
    client as unknown as never,
  );
  assertEquals(res.status, 200);
  assertEquals(client.updatedArgs, { organizationId: ORG_ID, userId: "member-1", role: "admin" });
});
