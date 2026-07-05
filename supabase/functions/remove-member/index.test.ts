import { assertEquals } from "jsr:@std/assert@1";
import { handleRemove } from "./index.ts";
import type { OrgRole } from "../_shared/org_guard.ts";

const ORG_ID = "org-1";

class FakeRemoveAdminClient {
  public deletedArgs: { organizationId: string; userId: string } | null = null;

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
      delete: () => ({
        eq: (_col1: string, orgId: string) => ({
          eq: async (_col2: string, userId: string) => {
            self.deletedArgs = { organizationId: orgId, userId };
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

Deno.test("handleRemove rejects a caller who is not owner/admin", async () => {
  const client = new FakeRemoveAdminClient({ callerRole: "member" });
  const res = await handleRemove(reqWith({ organizationId: ORG_ID, userId: "other-user" }), client as unknown as never);
  assertEquals(res.status, 403);
  assertEquals(client.deletedArgs, null);
});

Deno.test("handleRemove rejects removing your own membership", async () => {
  const client = new FakeRemoveAdminClient({ callerId: "admin-1", callerRole: "admin" });
  const res = await handleRemove(reqWith({ organizationId: ORG_ID, userId: "admin-1" }), client as unknown as never);
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "You cannot remove your own membership");
  assertEquals(client.deletedArgs, null);
});

Deno.test("handleRemove rejects removing the owner", async () => {
  const client = new FakeRemoveAdminClient({
    callerId: "admin-1",
    callerRole: "admin",
    memberships: [{ userId: "owner-1", role: "owner" }],
  });
  const res = await handleRemove(reqWith({ organizationId: ORG_ID, userId: "owner-1" }), client as unknown as never);
  assertEquals(res.status, 400);
  const body = await res.json();
  assertEquals(body.error, "The organization owner cannot be removed");
  assertEquals(client.deletedArgs, null);
});

Deno.test("handleRemove deletes a different member's membership row", async () => {
  const client = new FakeRemoveAdminClient({
    callerId: "admin-1",
    callerRole: "admin",
    memberships: [{ userId: "member-1", role: "member" }],
  });
  const res = await handleRemove(reqWith({ organizationId: ORG_ID, userId: "member-1" }), client as unknown as never);
  assertEquals(res.status, 200);
  assertEquals(client.deletedArgs, { organizationId: ORG_ID, userId: "member-1" });
});
