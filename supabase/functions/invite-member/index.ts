import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireOrgRole, jsonResponse, type OrgRole } from "../_shared/org_guard.ts";

// The minimal shape this function needs from a Supabase admin client — kept
// narrow and structural so tests can pass a hand-written fake instead of a
// real `SupabaseClient`. Structurally compatible with `SupabaseAdminClient`
// from org_guard.ts, so it can be passed straight into `requireOrgRole`.
export interface InviteAdminClient {
  auth: {
    getUser(jwt: string): Promise<{
      data: { user: { id: string } | null };
      error: { message: string } | null;
    }>;
    admin: {
      inviteUserByEmail(
        email: string,
        options: { redirectTo?: string },
      ): Promise<{ data: { user: { id: string } } | null; error: { message: string } | null }>;
    };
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
    insert(row: Record<string, unknown>): Promise<{ error: { message: string } | null }>;
  };
  rpc(
    fn: string,
    args: Record<string, unknown>,
  ): Promise<{ data: string | null; error: { message: string } | null }>;
}

export async function handleInvite(
  req: Request,
  adminClient: InviteAdminClient,
  appUrl: string,
): Promise<Response> {
  let organizationId: unknown;
  let email: unknown;
  let role: unknown;
  try {
    const body = await req.json();
    organizationId = body.organizationId;
    email = body.email;
    role = body.role ?? "member";
  } catch {
    return jsonResponse({ error: "Invalid request body" }, 400);
  }

  if (typeof organizationId !== "string" || organizationId.length === 0) {
    return jsonResponse({ error: "organizationId is required" }, 400);
  }
  if (typeof email !== "string" || email.length === 0) {
    return jsonResponse({ error: "email is required" }, 400);
  }
  if (role !== "member" && role !== "admin") {
    return jsonResponse({ error: "role must be 'member' or 'admin'" }, 400);
  }

  const check = await requireOrgRole(req, adminClient, organizationId, ["owner", "admin"]);
  if (!check.ok) return check.errorResponse!;

  // The invited email may already belong to an existing self-signup user
  // (not possible under the superseded invite-only design, but the norm
  // now). In that case we add them directly — no invite email, since they
  // already have credentials.
  const { data: existingUserId } = await adminClient.rpc("find_user_id_by_email", { p_email: email });

  if (existingUserId) {
    const { data: existingMembership } = await adminClient
      .from("organization_members")
      .select("role")
      .eq("organization_id", organizationId)
      .eq("user_id", existingUserId)
      .maybeSingle();
    if (existingMembership) {
      return jsonResponse({ error: "This person is already a member" }, 400);
    }

    const { error: insertError } = await adminClient
      .from("organization_members")
      .insert({ organization_id: organizationId, user_id: existingUserId, role });
    if (insertError) return jsonResponse({ error: insertError.message }, 400);

    return jsonResponse({ ok: true, alreadyHadAccount: true });
  }

  const { data: invited, error: inviteError } = await adminClient.auth.admin.inviteUserByEmail(email, {
    redirectTo: `${appUrl}/accept-invite`,
  });
  if (inviteError || !invited) {
    return jsonResponse({ error: inviteError?.message ?? "Failed to invite" }, 400);
  }

  const { error: memberError } = await adminClient
    .from("organization_members")
    .insert({ organization_id: organizationId, user_id: invited.user.id, role });
  if (memberError) return jsonResponse({ error: memberError.message }, 400);

  return jsonResponse({ ok: true, alreadyHadAccount: false });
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
