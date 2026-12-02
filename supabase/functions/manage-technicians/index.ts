// manage-technicians: technician accounts for the dispatcher panel.
//
// Creating users, banning them and setting passwords needs the Auth admin
// API, i.e. the service role, which must never reach a browser. The panel
// calls this function with the dispatcher's own session; the function checks
// that the caller is a dispatcher and only then acts with admin rights.
//
// POST { action: "create", full_name, email, phone?, password }
// POST { action: "set_active", user_id, active }
// POST { action: "reset_password", user_id, password }
//
// Errors answer { error: <code> } with a 4xx status; codes are listed in
// `fail()` calls below and mapped to messages by the panel.

import "@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const MIN_PASSWORD_LENGTH = 8;
const BAN_FOREVER = "876000h"; // ~100 years

class HttpError extends Error {
  constructor(readonly status: number, readonly code: string) {
    super(code);
  }
}

const fail = (status: number, code: string): never => {
  throw new HttpError(status, code);
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

function serviceKey(): string {
  const legacy = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  // Projects on the new API keys expose them as a JSON map.
  const keys = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}");
  return keys.default ?? fail(500, "server_misconfigured");
}

/** The caller must be a signed-in dispatcher. */
async function requireDispatcher(admin: SupabaseClient, req: Request) {
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) fail(401, "not_signed_in");
  const { data, error } = await admin.auth.getUser(token);
  if (error || !data.user) fail(401, "not_signed_in");
  const { data: profile } = await admin
    .from("profiles")
    .select("role")
    .eq("id", data.user!.id)
    .maybeSingle();
  if (profile?.role !== "dispatcher") fail(403, "forbidden");
}

const text = (v: unknown) => (typeof v === "string" ? v.trim() : "");

function checkPassword(password: unknown): string {
  if (typeof password !== "string" || password.length < MIN_PASSWORD_LENGTH) {
    fail(400, "weak_password");
  }
  return password as string;
}

/** Only technician accounts can be managed here, never dispatchers. */
async function requireTechnician(admin: SupabaseClient, userId: string) {
  const { data } = await admin
    .from("profiles")
    .select("role")
    .eq("id", userId)
    .maybeSingle();
  if (data?.role !== "technician") fail(404, "not_found");
}

async function create(admin: SupabaseClient, body: Record<string, unknown>) {
  const fullName = text(body.full_name);
  const email = text(body.email).toLowerCase();
  const phone = text(body.phone);
  if (!fullName) fail(400, "name_required");
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) fail(400, "invalid_email");
  const password = checkPassword(body.password);

  const { data, error } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });
  if (error) {
    if (error.code === "email_exists" || error.status === 422) {
      fail(409, "email_exists");
    }
    if (error.code === "weak_password") fail(400, "weak_password");
    throw error;
  }

  // The profile row was created by the on_auth_user_created trigger, with
  // the default technician role.
  const id = data.user.id;
  if (phone) {
    await admin.from("profiles").update({ phone }).eq("id", id);
  }
  return { id };
}

async function setActive(admin: SupabaseClient, body: Record<string, unknown>) {
  const userId = text(body.user_id);
  const active = body.active === true;
  await requireTechnician(admin, userId);

  if (!active) {
    // Open work orders would be stranded on a device nobody uses.
    const { count } = await admin
      .from("work_orders")
      .select("id", { count: "exact", head: true })
      .eq("assigned_to", userId)
      .is("deleted_at", null)
      .not("status", "in", "(completed,cancelled)");
    if ((count ?? 0) > 0) fail(409, "has_open_work_orders");
  }

  const { error } = await admin.auth.admin.updateUserById(userId, {
    ban_duration: active ? "none" : BAN_FOREVER,
  });
  if (error) throw error;
  await admin
    .from("profiles")
    .update({ deleted_at: active ? null : new Date().toISOString() })
    .eq("id", userId);
  return { id: userId, active };
}

async function resetPassword(
  admin: SupabaseClient,
  body: Record<string, unknown>,
) {
  const userId = text(body.user_id);
  const password = checkPassword(body.password);
  await requireTechnician(admin, userId);
  const { error } = await admin.auth.admin.updateUserById(userId, {
    password,
  });
  if (error) {
    if (error.code === "weak_password") fail(400, "weak_password");
    throw error;
  }
  return { id: userId };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey(), {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    await requireDispatcher(admin, req);

    const body = await req.json().catch(() => ({}));
    switch (body.action) {
      case "create":
        return json(await create(admin, body));
      case "set_active":
        return json(await setActive(admin, body));
      case "reset_password":
        return json(await resetPassword(admin, body));
      default:
        return json({ error: "unknown_action" }, 400);
    }
  } catch (e) {
    if (e instanceof HttpError) return json({ error: e.code }, e.status);
    console.error(e);
    return json({ error: "internal" }, 500);
  }
});
