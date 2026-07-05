import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireOrgRole, jsonResponse, type OrgRole } from "../_shared/org_guard.ts";

// Structurally compatible with `SupabaseAdminClient` from org_guard.ts, so it
// can be passed straight into `requireOrgRole`.
export interface SetRoleAdminClient {
  auth: {
    getUser(jwt: string): Promise<{
      data: { user: { id: string } | null };
      error: { message: string } | null;
    }>;
  };
  from(table: string): {
    select(columns: string): {
      eq(column: string, value: string): {
        eq(column: string, value: string): {
          maybeSingle(): Promise<{
            data: { role: OrgRole } | null;
            error: { message: string } | null;
          }>;
        };
      };
    };
    update(values: Record<string, unknown>): {
      eq(column: string, value: string): {
        eq(column: string, value: string): Promise<{ error: { message: string } | null }>;
      };
    };
  };
}

export async function handleSetRole(
  req: Request,
  adminClient: SetRoleAdminClient,
): Promise<Response> {
  let organizationId: unknown;
  let userId: unknown;
  let role: unknown;
  try {
    const body = await req.json();
    organizationId = body.organizationId;
    userId = body.userId;
    role = body.role;
  } catch {
    return jsonResponse({ error: "Invalid request body" }, 400);
  }
  if (typeof organizationId !== "string" || organizationId.length === 0) {
    return jsonResponse({ error: "organizationId is required" }, 400);
  }
  if (typeof userId !== "string" || userId.length === 0) {
    return jsonResponse({ error: "userId is required" }, 400);
  }
  if (role !== "admin" && role !== "member") {
    return jsonResponse({ error: "role must be 'admin' or 'member'" }, 400);
  }

  const check = await requireOrgRole(req, adminClient, organizationId, ["owner", "admin"]);
  if (!check.ok) return check.errorResponse!;

  if (userId === check.callerId) {
    return jsonResponse({ error: "You cannot change your own role" }, 400);
  }

  const { data: target } = await adminClient
    .from("organization_members")
    .select("role")
    .eq("organization_id", organizationId)
    .eq("user_id", userId)
    .maybeSingle();
  if (!target) {
    return jsonResponse({ error: "This person is not a member of this organization" }, 400);
  }
  if (target.role === "owner") {
    return jsonResponse({ error: "The organization owner's role cannot be changed" }, 400);
  }

  const { error } = await adminClient
    .from("organization_members")
    .update({ role })
    .eq("organization_id", organizationId)
    .eq("user_id", userId);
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
