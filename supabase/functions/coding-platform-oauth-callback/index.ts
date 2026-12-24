import { createClient } from "npm:@supabase/supabase-js@2";
import { jwtVerify } from "npm:jose@5.9.6";
import { encryptCodingPlatformSecret } from "../_shared/coding_platform_tokens.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const APP_RETURN_URI = "io.hellodev.app://coding-platform/profile/connections";

function returnToApp(
  status: "success" | "cancelled" | "failed" | "expired",
  platform?: string,
): Response {
  const target = new URL(APP_RETURN_URI);
  target.searchParams.set("oauth", status);
  if (platform && ["codeforces", "stackoverflow", "codechef"].includes(platform)) {
    target.searchParams.set("platform", platform);
  }
  return new Response(null, {
    status: 302,
    headers: {
      Location: target.toString(),
      "Cache-Control": "no-store",
      "Referrer-Policy": "no-referrer",
    },
  });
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

function validHandle(value: string): boolean {
  return /^[A-Za-z0-9_.-]{1,40}$/.test(value);
}

type ProviderIdentity = { handle: string; profileUrl: string };
type CodeChefOAuthTokens = {
  accessToken: string;
  refreshToken: string | null;
  expiresInSeconds: number;
};

async function codeforcesIdentity(
  code: string,
  callbackUrl: string,
  nonce: string,
): Promise<ProviderIdentity> {
  const clientId = Deno.env.get("CODEFORCES_OIDC_CLIENT_ID") ?? "";
  const clientSecret = Deno.env.get("CODEFORCES_OIDC_CLIENT_SECRET") ?? "";
  if (!clientId || !clientSecret) {
    throw new Error("Codeforces Connect is not configured on HelloDev yet.");
  }

  const discoveryResponse = await fetch(
    "https://codeforces.com/.well-known/openid-configuration",
    { signal: AbortSignal.timeout(10000) },
  );
  if (!discoveryResponse.ok) throw new Error("Could not verify Codeforces sign-in.");
  const discovery = await discoveryResponse.json();
  if (
    discovery?.issuer !== "https://codeforces.com" ||
    typeof discovery?.token_endpoint !== "string"
  ) {
    throw new Error("Codeforces returned an invalid sign-in configuration.");
  }

  const tokenBody = new URLSearchParams({
    grant_type: "authorization_code",
    code,
    client_id: clientId,
    client_secret: clientSecret,
    redirect_uri: callbackUrl,
  });
  const tokenResponse = await fetch(discovery.token_endpoint, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: tokenBody,
    signal: AbortSignal.timeout(15000),
  });
  const tokenPayload = await tokenResponse.json().catch(() => ({}));
  const idToken = String(tokenPayload?.id_token ?? "");
  if (!tokenResponse.ok || !idToken) {
    console.error("Codeforces token exchange was rejected:", tokenPayload?.error ?? tokenResponse.status);
    throw new Error("Codeforces could not complete the authorization. Try connecting again.");
  }

  const verified = await jwtVerify(
    idToken,
    new TextEncoder().encode(clientSecret),
    {
      issuer: discovery.issuer,
      audience: clientId,
      algorithms: ["HS256"],
      clockTolerance: 10,
    },
  );
  if (verified.payload.nonce !== nonce) {
    throw new Error("Codeforces sign-in could not be verified. Start again.");
  }

  const handle = String(verified.payload.handle ?? "").trim();
  if (!validHandle(handle)) {
    throw new Error("Codeforces did not return a valid developer handle.");
  }
  return {
    handle,
    profileUrl: `https://codeforces.com/profile/${encodeURIComponent(handle)}`,
  };
}

async function stackOverflowIdentity(
  code: string,
  callbackUrl: string,
  codeVerifier: string,
): Promise<ProviderIdentity> {
  const clientId = Deno.env.get("STACKEXCHANGE_CLIENT_ID") ?? "";
  const clientSecret = Deno.env.get("STACKEXCHANGE_CLIENT_SECRET") ?? "";
  const apiKey = Deno.env.get("STACKEXCHANGE_API_KEY") ?? "";
  if (!clientId || !apiKey) {
    throw new Error("Stack Overflow Connect is not configured on HelloDev yet.");
  }

  const tokenBody = new URLSearchParams({
    client_id: clientId,
    code,
    redirect_uri: callbackUrl,
    code_verifier: codeVerifier,
  });
  if (clientSecret) tokenBody.set("client_secret", clientSecret);

  const tokenResponse = await fetch("https://stackoverflow.com/oauth/access_token/json", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: tokenBody,
    signal: AbortSignal.timeout(15000),
  });
  const tokenResponseText = await tokenResponse.text();
  let tokenPayload: Record<string, unknown> = {};
  try {
    tokenPayload = JSON.parse(tokenResponseText);
  } catch {
    // Stack Exchange documents the /json endpoint as JSON, but tolerate its
    // documented form-encoded token representation if a proxy or provider
    // response does not honor the endpoint suffix.
    tokenPayload = Object.fromEntries(
      new URLSearchParams(tokenResponseText).entries(),
    );
  }
  const accessToken = String(tokenPayload.access_token ?? "");
  if (!tokenResponse.ok || !accessToken) {
    console.error("Stack Exchange token exchange was rejected:", {
      status: tokenResponse.status,
      contentType: tokenResponse.headers.get("content-type"),
      error: String(tokenPayload.error ?? tokenPayload.error_description ?? "unknown"),
    });
    throw new Error("Stack Overflow could not complete the authorization. Try connecting again.");
  }

  const meUrl = new URL("https://api.stackexchange.com/2.3/me");
  meUrl.search = new URLSearchParams({
    site: "stackoverflow",
    key: apiKey,
    access_token: accessToken,
  }).toString();
  const meResponse = await fetch(meUrl, {
    headers: { "Accept": "application/json" },
    signal: AbortSignal.timeout(15000),
  });
  const mePayload = await meResponse.json().catch(() => ({}));
  const user = Array.isArray(mePayload?.items) ? mePayload.items[0] : null;
  const userId = Number(user?.user_id);
  if (!meResponse.ok || !Number.isSafeInteger(userId) || userId <= 0) {
    console.error("Stack Exchange identity lookup failed:", mePayload?.error_name ?? meResponse.status);
    throw new Error("Stack Overflow could not verify the connected account.");
  }

  return {
    handle: String(userId),
    profileUrl: `https://stackoverflow.com/users/${userId}`,
  };
}

async function codechefIdentity(
  code: string,
  callbackUrl: string,
): Promise<{ identity: ProviderIdentity; tokens: CodeChefOAuthTokens }> {
  const clientId = Deno.env.get("CODECHEF_CLIENT_ID") ?? "";
  const clientSecret = Deno.env.get("CODECHEF_CLIENT_SECRET") ?? "";
  if (!clientId || !clientSecret) {
    throw new Error("CodeChef Connect is not configured on HelloDev yet.");
  }

  // Match the official CodeChef sample app: JSON token exchange against
  // https://api.codechef.com/oauth/token, followed by /users/me.
  const tokenResponse = await fetch("https://api.codechef.com/oauth/token", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Accept": "application/json",
    },
    body: JSON.stringify({
      grant_type: "authorization_code",
      code,
      client_id: clientId,
      client_secret: clientSecret,
      redirect_uri: callbackUrl,
    }),
    signal: AbortSignal.timeout(15000),
  });
  const tokenPayload = await tokenResponse.json().catch(() => ({}));
  const tokenData = tokenPayload?.result?.data ?? tokenPayload?.data ?? tokenPayload;
  const accessToken = String(tokenData?.access_token ?? "");
  const refreshToken = String(tokenData?.refresh_token ?? "") || null;
  const expiresIn = Number(tokenData?.expires_in);

  if (!tokenResponse.ok || !accessToken) {
    console.error("CodeChef token exchange was rejected:", tokenPayload?.status ?? tokenResponse.status);
    throw new Error("CodeChef could not complete the authorization. Try connecting again.");
  }

  const meResponse = await fetch("https://api.codechef.com/users/me", {
    headers: {
      "Authorization": `Bearer ${accessToken}`,
      "Accept": "application/json",
    },
    signal: AbortSignal.timeout(15000),
  });
  const mePayload = await meResponse.json().catch(() => ({}));
  const meData = mePayload?.result?.data ?? mePayload?.data ?? {};
  const content = meData?.content;
  const user = Array.isArray(content) ? content[0] : content ?? meData?.user ?? meData;
  const handle = String(user?.username ?? user?.user_name ?? "").trim();

  if (!meResponse.ok || !validHandle(handle)) {
    console.error("CodeChef identity lookup failed:", mePayload?.status ?? meResponse.status);
    throw new Error("CodeChef could not verify the account returned by its OAuth API.");
  }

  return {
    identity: {
      handle,
      profileUrl: `https://www.codechef.com/users/${encodeURIComponent(handle)}`,
    },
    tokens: {
      accessToken,
      refreshToken,
      // CodeChef's token response normally includes expires_in. Keep a
      // conservative one-hour fallback for older responses that omit it.
      expiresInSeconds: Number.isFinite(expiresIn) && expiresIn > 0
        ? Math.floor(expiresIn)
        : 3600,
    },
  };
}

Deno.serve(async (request: Request) => {
  if (request.method !== "GET") {
    return returnToApp("failed");
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return returnToApp("failed");
  }

  const url = new URL(request.url);
  const providerError = url.searchParams.get("error");
  const code = url.searchParams.get("code") ?? "";
  const state = url.searchParams.get("state") ?? "";
  if (!state || (!code && !providerError)) {
    return returnToApp("failed");
  }

  let callbackPlatform: string | undefined;
  try {
    const stateHash = await sha256Hex(state);
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: states, error: stateError } = await admin.rpc(
      "consume_coding_platform_oauth_state",
      { p_state_hash: stateHash },
    );
    if (stateError) {
      console.error("Could not consume coding-platform OAuth state:", stateError.message);
      return returnToApp("failed");
    }
    const savedState = Array.isArray(states) ? states[0] : null;
    if (!savedState) {
      return returnToApp("expired");
    }

    const platform = String(savedState.platform);
    callbackPlatform = platform;
    if (providerError) {
      return returnToApp("cancelled", platform);
    }

    const callbackUrl =
      (Deno.env.get("CODING_PLATFORM_OAUTH_CALLBACK_URL") ?? "").trim() ||
      `${supabaseUrl.replace(/\/$/, "")}/functions/v1/coding-platform-oauth-callback`;
    let identity: ProviderIdentity;

    if (platform === "codeforces") {
      identity = await codeforcesIdentity(code, callbackUrl, String(savedState.nonce));
    } else if (platform === "stackoverflow") {
      identity = await stackOverflowIdentity(
        code,
        callbackUrl,
        String(savedState.code_verifier ?? ""),
      );
    } else if (platform === "codechef") {
      const result = await codechefIdentity(code, callbackUrl);
      identity = result.identity;

      const associatedAccessData = `${savedState.user_id}:codechef:access`;
      const encryptedAccess = await encryptCodingPlatformSecret(
        result.tokens.accessToken,
        associatedAccessData,
      );
      const encryptedRefresh = result.tokens.refreshToken
        ? await encryptCodingPlatformSecret(
            result.tokens.refreshToken,
            `${savedState.user_id}:codechef:refresh`,
          )
        : null;

      const { error: credentialError } = await admin
        .from("developer_platform_oauth_credentials")
        .upsert({
          user_id: savedState.user_id,
          platform: "codechef",
          access_token_ciphertext: encryptedAccess.ciphertext,
          access_token_iv: encryptedAccess.iv,
          refresh_token_ciphertext: encryptedRefresh?.ciphertext ?? null,
          refresh_token_iv: encryptedRefresh?.iv ?? null,
          token_expires_at: new Date(
            Date.now() + result.tokens.expiresInSeconds * 1000,
          ).toISOString(),
          updated_at: new Date().toISOString(),
        }, { onConflict: "user_id,platform" });
      if (credentialError) {
        console.error("Could not save encrypted CodeChef credentials:", credentialError.message);
        throw new Error("CodeChef verified the account, but HelloDev could not securely save its connection. Try again.");
      }
    } else {
      return returnToApp("failed", platform);
    }

    const { error: accountError } = await admin
      .from("developer_platform_accounts")
      .upsert({
        user_id: savedState.user_id,
        platform,
        handle: identity.handle,
        profile_url: identity.profileUrl,
        ownership_verified: true,
        ownership_verified_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      }, { onConflict: "user_id,platform" });
    if (accountError) {
      console.error("Could not save verified coding account:", accountError.message);
      return returnToApp("failed", platform);
    }

    return returnToApp("success", platform);
  } catch (error) {
    console.error("Coding-platform OAuth callback failed:", {
      platform: callbackPlatform ?? "unknown",
      message: error instanceof Error ? error.message : "unknown error",
    });
    return returnToApp("failed", callbackPlatform);
  }
});
