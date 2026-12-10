import { createClient } from "npm:@supabase/supabase-js@2";

const codePattern = /^[a-z0-9][a-z0-9-]{1,34}[a-z0-9]$/;
const responseHeaders = {
  "content-type": "application/json",
  "cache-control": "no-store",
};

function respond(status: number, body: object) {
  return new Response(JSON.stringify(body), { status, headers: responseHeaders });
}

function normalize(value: unknown) {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}

function requiredEnv(name: string) {
  const value = Deno.env.get(name);
  if (!value) throw new Error("Missing branch-auth configuration");
  return value;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return respond(405, { error: "method" });

  try {
    const input = await request.json();
    const company = normalize(input?.company);
    const branch = normalize(input?.branch);
    const email = normalize(input?.email);
    const action = input?.action;
    const password = input?.password;
    const token = input?.token;
    if (
      !codePattern.test(company) || !codePattern.test(branch) ||
      email.length > 254 || !/^[^\s@]+@[^\s@]+$/.test(email) ||
      (!["recover", "login", "complete_recovery"].includes(action)) ||
      (action === "complete_recovery" &&
        (typeof token !== "string" || !/^\d{6,10}$/.test(token) ||
          typeof password !== "string" || password.length < 8 || password.length > 1024)) ||
      (action === "login" &&
        (typeof password !== "string" || !password || password.length > 1024))
    ) return respond(400, { error: "invalid_request" });

    const url = requiredEnv("SUPABASE_URL");
    const options = { auth: { persistSession: false, autoRefreshToken: false } };
    const admin = createClient(url, requiredEnv("SUPABASE_SERVICE_ROLE_KEY"), options);
    const subject = new TextEncoder().encode(JSON.stringify([action, company, branch, email]));
    const digest = await crypto.subtle.digest("SHA-256", subject);
    const key = Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
    const { data: allowed, error: limitError } = await admin.rpc(
      "take_branch_auth_attempt",
      { attempt_key: key, max_attempts: action === "recover" ? 3 : 10 },
    );
    if (limitError) throw limitError;
    if (!allowed) return respond(429, { error: "try_later" });

    const unavailable = () => action === "recover"
      ? respond(202, { accepted: true })
      : respond(401, { error: "invalid_credentials" });

    const { data: unit, error: unitError } = await admin
      .from("branches")
      .select("id,company_id,companies!inner(code)")
      .eq("code", branch)
      .eq("companies.code", company)
      .maybeSingle();
    if (unitError) throw unitError;
    if (!unit) return unavailable();

    const { data: profile, error: profileError } = await admin.from("users")
      .select("id,email,full_name,role,is_active,created_at,updated_at")
      .eq("company_id", unit.company_id)
      .eq("branch_id", unit.id)
      .eq("email", email)
      .eq("is_active", true)
      .maybeSingle();
    if (profileError) throw profileError;
    if (!profile) return unavailable();

    const { data: identity, error: identityError } =
      await admin.auth.admin.getUserById(profile.id);
    if (identityError || !identity.user?.email) return unavailable();
    const identityEmail = identity.user.email;

    if (action === "login") {
      const client = createClient(url, requiredEnv("SUPABASE_ANON_KEY"), options);
      const { data, error } = await client.auth.signInWithPassword({
        email: identityEmail,
        password,
      });
      if (error || !data.session || data.user?.id !== profile.id) return unavailable();
      return respond(200, {
        profile,
        branch_id: unit.id,
        accepts_legacy_database: unit.id === Deno.env.get("LEGACY_BRANCH_ID"),
        refresh_token: data.session.refresh_token,
      });
    }

    if (action === "complete_recovery") {
      const client = createClient(url, requiredEnv("SUPABASE_ANON_KEY"), options);
      const { data, error } = await client.auth.verifyOtp({
        email: identityEmail,
        token,
        type: "recovery",
      });
      if (error || data.user?.id !== profile.id) return unavailable();
      const { error: updateError } = await client.auth.updateUser({ password });
      if (updateError) return respond(400, { error: "password_rejected" });
      await client.auth.signOut({ scope: "local" });
      return respond(200, { completed: true });
    }

    const { data: link, error: linkError } = await admin.auth.admin.generateLink({
      type: "recovery",
      email: identityEmail,
    });
    if (linkError || link.user?.id !== profile.id || !link.properties?.email_otp) {
      throw new Error("Unable to generate branch recovery link");
    }
    const mail = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        authorization: `Bearer ${requiredEnv("BRANCH_AUTH_RESEND_API_KEY")}`,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        from: requiredEnv("BRANCH_AUTH_RECOVERY_FROM"),
        to: [profile.email],
        subject: "Redefinição de senha do Projeto Validade",
        text: `Empresa: ${company.toUpperCase()}\nFilial: ${branch.toUpperCase()}\n\nCódigo de recuperação: ${link.properties.email_otp}`,
      }),
    });
    if (!mail.ok) throw new Error("Unable to send branch recovery mail");
    return respond(202, { accepted: true });
  } catch {
    return respond(503, { error: "temporarily_unavailable" });
  }
});
