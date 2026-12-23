import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers });

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return json({ error: "Use POST to disconnect a platform." }, 405);

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in to manage connected platforms." }, 401);
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "The account connection service is not configured." }, 503);
  }

  try {
    const accessToken = authorization.slice("Bearer ".length).trim();
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser(accessToken);
    if (authError || !authData.user) return json({ error: "Your HelloDev sign-in has expired." }, 401);

    const body = await request.json().catch(() => ({}));
    const platform = String(body?.platform ?? "").toLowerCase();
    if (platform !== "codeforces" && platform !== "stackoverflow" && platform !== "codechef") {
      return json({ error: "This provider cannot be disconnected here yet." }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    if (platform === "codechef") {
      const { error: credentialError } = await admin
        .from("developer_platform_oauth_credentials")
        .delete()
        .eq("user_id", authData.user.id)
        .eq("platform", platform);
      if (credentialError) {
        console.error("Could not delete encrypted CodeChef credentials:", credentialError.message);
        return json({ error: "Could not securely remove the CodeChef connection. Try again." }, 500);
      }
    }

    const { error } = await admin
      .from("developer_platform_accounts")
      .delete()
      .eq("user_id", authData.user.id)
      .eq("platform", platform);
    if (error) {
      console.error("Could not disconnect coding platform:", error.message);
      return json({ error: "Could not disconnect this account. Try again." }, 500);
    }

    return json({ disconnected: true, platform });
  } catch (error) {
    console.error("Coding-platform disconnect failed:", error);
    return json({
      error: error instanceof Error ? error.message : "Could not disconnect this account.",
    }, 500);
  }
});
