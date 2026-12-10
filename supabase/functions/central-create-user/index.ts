import { createClient } from "npm:@supabase/supabase-js@2";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const emailPattern = /^[^\s@]+@[^\s@]+$/;
const authOptions = { persistSession: false, autoRefreshToken: false };

function response(status: number, body: object) {
  return Response.json(body, { status, headers: { "cache-control": "no-store" } });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return response(405, { error: "method" });
  const bearer = request.headers.get("Authorization");
  if (!bearer?.startsWith("Bearer ")) return response(401, { error: "unauthorized" });

  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: authOptions });
    const { data: auth, error: identityError } = await admin.auth.getUser(bearer.slice(7));
    if (identityError || !auth.user) return response(401, { error: "unauthorized" });
    const caller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
      auth: authOptions,
      global: { headers: { Authorization: bearer } },
    });
    const body = await request.json();
    const { company, branch, role, password, request_id } = body;
    const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
    const name = typeof body.name === "string" ? body.name.trim() : "";
    if (![company, branch, request_id].every((v) => typeof v === "string" && uuid.test(v)) ||
      !emailPattern.test(email) || email.length > 254 || !name || name.length > 120 ||
      (role !== "admin" && role !== "employee") ||
      typeof password !== "string" || password.length < 8 || password.length > 72 ||
      new TextEncoder().encode(password).length > 72) {
      return response(400, { error: "invalid_fields" });
    }

    const { data: allowed, error: permissionError } = await caller.rpc("can_provision_branch", {
      target_branch: branch, target_role: role,
    });
    if (permissionError) return response(503, { error: "unavailable" });
    if (allowed !== true) return response(403, { error: "forbidden" });

    const { data: unit, error: unitError } = await admin.from("branches")
      .select("id").eq("id", branch).eq("company_id", company).maybeSingle();
    if (unitError) return response(503, { error: "unavailable" });
    if (!unit) return response(400, { error: "invalid_branch" });
    const pending = { actor_id: auth.user.id, request_id, account_email: email, target_branch: branch };
    const lookup = () => admin.rpc("central_pending_provisioning", pending);
    let { data: accountId, error: lookupError } = await lookup();
    if (lookupError) return response(503, { error: "unavailable" });
    if (!accountId) {
      const created = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: { central_provisioning: { actor: auth.user.id, request: request_id, branch } },
      });
      if (created.error) {
        ({ data: accountId, error: lookupError } = await lookup());
        if (lookupError) return response(503, { error: "unavailable" });
        if (!accountId) {
          if (created.error.code === "email_exists" || created.error.code === "user_already_exists") {
            return response(409, { error: "email_exists" });
          }
          return response(400, { error: "auth_rejected" });
        }
      }
    }

    const { data: profile, error: profileError } = await admin.rpc("central_finish_provisioning", {
      ...pending,
      account_name: name,
      target_company: company,
      target_role: role,
    });
    if (profileError || !profile) return response(503, { error: "unavailable" });
    return response(201, { id: profile });
  } catch {
    return response(503, { error: "unavailable" });
  }
});
