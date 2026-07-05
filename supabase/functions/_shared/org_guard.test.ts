import { assertEquals } from "jsr:@std/assert@1";
import { requireOrgRole, jsonResponse, type OrgRole } from "./org_guard.ts";

class FakeOrgAdminClient {
  constructor(
    private user: { id: string } | null,
    private membership: { role: OrgRole } | null,
  ) {}

  auth = {
    getUser: async (_jwt: string) => {
      if (!this.user) return { data: { user: null }, error: { message: "invalid token" } };
      return { data: { user: this.user }, error: null };
    },
  };

  from(_table: string) {
    const membership = this.membership;
    return {
      select: (_cols: string) => ({
        eq: (_col1: string, _val1: string) => ({
          eq: (_col2: string, _val2: string) => ({
            maybeSingle: async () => {
              if (!membership) return { data: null, error: null };
              return { data: membership, error: null };
            },
          }),
        }),
      }),
    };
  }
}

const ORG_ID = "org-1";

Deno.test("requireOrgRole rejects a request with no Authorization header", async () => {
  const client = new FakeOrgAdminClient({ id: "u1" }, { role: "owner" });
  const req = new Request("https://example.com", { method: "POST" });
  const result = await requireOrgRole(req, client as unknown as never, ORG_ID, ["owner", "admin"]);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 401);
});

Deno.test("requireOrgRole rejects an invalid session", async () => {
  const client = new FakeOrgAdminClient(null, null);
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer bad-token" },
  });
  const result = await requireOrgRole(req, client as unknown as never, ORG_ID, ["owner", "admin"]);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 401);
});

Deno.test("requireOrgRole rejects a caller with no membership row", async () => {
  const client = new FakeOrgAdminClient({ id: "u1" }, null);
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
  });
  const result = await requireOrgRole(req, client as unknown as never, ORG_ID, ["owner", "admin"]);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 403);
});

Deno.test("requireOrgRole rejects a role not in the allowed list", async () => {
  const client = new FakeOrgAdminClient({ id: "u1" }, { role: "member" });
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
  });
  const result = await requireOrgRole(req, client as unknown as never, ORG_ID, ["owner", "admin"]);
  assertEquals(result.ok, false);
  assertEquals(result.errorResponse?.status, 403);
});

Deno.test("requireOrgRole accepts a role in the allowed list", async () => {
  const client = new FakeOrgAdminClient({ id: "u1" }, { role: "admin" });
  const req = new Request("https://example.com", {
    method: "POST",
    headers: { Authorization: "Bearer good-token" },
  });
  const result = await requireOrgRole(req, client as unknown as never, ORG_ID, ["owner", "admin"]);
  assertEquals(result.ok, true);
  assertEquals(result.callerId, "u1");
  assertEquals(result.role, "admin");
});

Deno.test("jsonResponse sets status and content-type", () => {
  const res = jsonResponse({ ok: true }, 201);
  assertEquals(res.status, 201);
  assertEquals(res.headers.get("Content-Type"), "application/json");
});
