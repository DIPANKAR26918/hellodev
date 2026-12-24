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

function randomBase64Url(bytes = 32): string {
  const value = crypto.getRandomValues(new Uint8Array(bytes));
  let binary = "";
  for (const byte of value) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(value),
  );
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

async function pkceChallenge(verifier: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(verifier),
  );
  let binary = "";
  for (const byte of new Uint8Array(digest)) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") {
    return json({ error: "Use POST to start a coding-platform connection." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in to HelloDev before connecting a platform." }, 401);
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
    const { data: authData, error: authError } =
      await userClient.auth.getUser(accessToken);
    if (authError || !authData.user) {
      return json({ error: "Your HelloDev sign-in has expired. Sign in again." }, 401);
    }

    const body = await request.json().catch(() => ({}));
    const platform = String(body?.platform ?? "").toLowerCase();
    if (!["codeforces", "stackoverflow", "codechef"].includes(platform)) {
      return json({ error: "This provider does not have an active account connector yet." }, 400);
    }

    const callbackUrl =
      (Deno.env.get("CODING_PLATFORM_OAUTH_CALLBACK_URL") ?? "").trim() ||
      `${supabaseUrl.replace(/\/$/, "")}/functions/v1/coding-platform-oauth-callback`;
    const state = randomBase64Url(32);
    const stateHash = await sha256Hex(state);
    const nonce = randomBase64Url(24);
    let codeVerifier: string | null = null;
    let authorizationUrl: URL;

    if (platform === "codeforces") {
      const clientId = Deno.env.get("CODEFORCES_OIDC_CLIENT_ID") ?? "";
      const clientSecret = Deno.env.get("CODEFORCES_OIDC_CLIENT_SECRET") ?? "";
      const missingSecrets = [
        ...(!clientId ? ["CODEFORCES_OIDC_CLIENT_ID"] : []),
        ...(!clientSecret ? ["CODEFORCES_OIDC_CLIENT_SECRET"] : []),
      ];
      if (missingSecrets.length > 0) {
        console.warn("Codeforces OAuth is not configured; missing Edge Function secrets:", missingSecrets);
        return json({
          code: "PROVIDER_APP_NOT_CONFIGURED",
          error: "Codeforces is not configured on HelloDev yet. The app administrator must register a Codeforces OIDC app and add these Supabase Edge Function secrets: " + missingSecrets.join(", ") + ".",
          missingSecrets,
        }, 503);
      }

      const discoveryResponse = await fetch(
        "https://codeforces.com/.well-known/openid-configuration",
        { signal: AbortSignal.timeout(10000) },
      );
      if (!discoveryResponse.ok) {
        throw new Error("Codeforces sign-in is temporarily unavailable.");
      }
      const discovery = await discoveryResponse.json();
      if (
        discovery?.issuer !== "https://codeforces.com" ||
        typeof discovery?.authorization_endpoint !== "string"
      ) {
        throw new Error("Codeforces returned an invalid sign-in configuration.");
      }

      authorizationUrl = new URL(discovery.authorization_endpoint);
      authorizationUrl.search = new URLSearchParams({
        response_type: "code",
        client_id: clientId,
        redirect_uri: callbackUrl,
        scope: "openid",
        state,
        nonce,
      }).toString();
    } else if (platform === "stackoverflow") {
      const clientId = Deno.env.get("STACKEXCHANGE_CLIENT_ID") ?? "";
      const apiKey = Deno.env.get("STACKEXCHANGE_API_KEY") ?? "";
      const missingSecrets = [
        ...(!clientId ? ["STACKEXCHANGE_CLIENT_ID"] : []),
        ...(!apiKey ? ["STACKEXCHANGE_API_KEY"] : []),
      ];
      if (missingSecrets.length > 0) {
        console.warn("Stack Overflow OAuth is not configured; missing Edge Function secrets:", missingSecrets);
        return json({
          code: "PROVIDER_APP_NOT_CONFIGURED",
          error: "Stack Overflow is not configured on HelloDev yet. The app administrator must register HelloDev in Stack Apps and add these Supabase Edge Function secrets: " + missingSecrets.join(", ") + ".",
          missingSecrets,
        }, 503);
      }

      codeVerifier = randomBase64Url(48);
      const challenge = await pkceChallenge(codeVerifier);
      authorizationUrl = new URL("https://stackoverflow.com/oauth");
      authorizationUrl.search = new URLSearchParams({
        response_type: "code",
        client_id: clientId,
        redirect_uri: callbackUrl,
        state,
        code_challenge: challenge,
        code_challenge_method: "S256",
      }).toString();
    } else {
      const clientId = Deno.env.get("CODECHEF_CLIENT_ID") ?? "";
      const clientSecret = Deno.env.get("CODECHEF_CLIENT_SECRET") ?? "";
      const missingSecrets = [
        ...(!clientId ? ["CODECHEF_CLIENT_ID"] : []),
        ...(!clientSecret ? ["CODECHEF_CLIENT_SECRET"] : []),
      ];
      if (missingSecrets.length > 0) {
        console.warn("CodeChef OAuth is not configured; missing Edge Function secrets:", missingSecrets);
        return json({
          code: "PROVIDER_APP_NOT_CONFIGURED",
          error: "CodeChef is not configured on HelloDev yet. The app administrator must register a CodeChef OAuth app and add these Supabase Edge Function secrets: " + missingSecrets.join(", ") + ".",
          missingSecrets,
        }, 503);
      }

      // CodeChef's sample app uses the authorization-code flow at api.codechef.com.
      // The public scope is read-only and does not request write permissions.
      authorizationUrl = new URL("https://api.codechef.com/oauth/authorize");
      authorizationUrl.search = new URLSearchParams({
        response_type: "code",
        client_id: clientId,
        redirect_uri: callbackUrl,
        scope: "public",
        state,
      }).toString();
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { error: stateError } = await admin
      .from("coding_platform_oauth_states")
      .insert({
        state_hash: stateHash,
        user_id: authData.user.id,
        platform,
        nonce,
        code_verifier: codeVerifier,
        expires_at: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
      });
    if (stateError) {
      console.error("Could not save coding-platform OAuth state:", stateError.message);
      return json({ error: "Could not start the provider connection. Try again." }, 500);
    }

    return json({
      platform,
      authorizationUrl: authorizationUrl.toString(),
      expiresIn: 600,
    });
  } catch (error) {
    console.error("Coding-platform OAuth start failed:", error);
    return json({
      error: error instanceof Error
        ? error.message
        : "Could not start the provider connection.",
    }, 500);
  }
});
