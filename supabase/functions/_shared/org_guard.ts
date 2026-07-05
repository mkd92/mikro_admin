export type OrgRole = "owner" | "admin" | "member";

export interface OrgCheckResult {
  ok: boolean;
  callerId?: string;
  role?: OrgRole;
  errorResponse?: Response;
}

// The minimal shape this helper needs from a Supabase admin client — kept
// narrow and structural so tests can pass a hand-written fake instead of a
// real `SupabaseClient`.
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
        eq(column: string, value: string): {
          maybeSingle(): Promise<{
            data: { role: OrgRole } | null;
            error: { message: string } | null;
          }>;
        };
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

export async function requireOrgRole(
  req: Request,
  adminClient: SupabaseAdminClient,
  organizationId: string,
  allowedRoles: OrgRole[],
): Promise<OrgCheckResult> {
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

  const { data: membership, error: membershipError } = await adminClient
    .from("organization_members")
    .select("role")
    .eq("organization_id", organizationId)
    .eq("user_id", callerId)
    .maybeSingle();

  if (membershipError || !membership || !allowedRoles.includes(membership.role)) {
    return { ok: false, errorResponse: jsonResponse({ error: "You don't have access to this organization" }, 403) };
  }

  return { ok: true, callerId, role: membership.role };
}
