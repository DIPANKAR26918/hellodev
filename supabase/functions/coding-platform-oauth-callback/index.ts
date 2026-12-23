import { createClient } from "npm:@supabase/supabase-js@2";
import { jwtVerify } from "npm:jose@5.9.6";
import { encryptCodingPlatformSecret } from "../_shared/coding_platform_tokens.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const html = (title: string, message: string, status = 200) => {
  const safeTitle = title.replace(/[&<>"]/g, "");
  const safeMessage = message.replace(/[&<>"]/g, "");
  return new Response(
    `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${safeTitle} · HelloDev</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#f5f7fc;color:#172235;font:16px system-ui,sans-serif}.card{width:min(420px,calc(100% - 40px));box-sizing:border-box;padding:30px;border:1px solid #e2e7f0;border-radius:20px;background:#fff;text-align:center}h1{font-size:24px;margin:0 0 12px}p{color:#687386;line-height:1.55;margin:0}</style></head><body><main class="card"><h1>${safeTitle}</h1><p>${safeMessage}</p></main></body></html>`,
    { status, headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" } },
  );
};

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
  const tokenPayload = await tokenResponse.json().catch(() => ({}));
  const accessToken = String(tokenPayload?.access_token ?? "");
  if (!tokenResponse.ok || !accessToken) {
    console.error("Stack Exchange token exchange was rejected:", tokenPayload?.error ?? tokenResponse.status);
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
    return html("Invalid callback", "Return to HelloDev and start the connection again.", 405);
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return html("Connection unavailable", "HelloDev's account connection service is not configured.", 503);
  }

  const url = new URL(request.url);
  const providerError = url.searchParams.get("error");
  if (providerError) {
    return html(
      "Connection cancelled",
      "The provider did not authorize HelloDev. Return to the app to try again.",
      400,
    );
  }

  const code = url.searchParams.get("code") ?? "";
  const state = url.searchParams.get("state") ?? "";
  if (!code || !state) {
    return html("Invalid callback", "The provider response was incomplete. Return to HelloDev and try again.", 400);
  }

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
      return html("Connection unavailable", "HelloDev could not verify this sign-in. Start again from the app.", 503);
    }
    const savedState = Array.isArray(states) ? states[0] : null;
    if (!savedState) {
      return html("Sign-in expired", "This connection request has expired or was already used. Return to HelloDev and start again.", 400);
    }

    const callbackUrl =
      (Deno.env.get("CODING_PLATFORM_OAUTH_CALLBACK_URL") ?? "").trim() ||
      `${supabaseUrl.replace(/\/$/, "")}/functions/v1/coding-platform-oauth-callback`;
    const platform = String(savedState.platform);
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
      return html("Provider unavailable", "This provider does not have an active connector yet.", 400);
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
      return html("Could not save account", "The provider verified your account, but HelloDev could not save it. Return to the app and try again.", 500);
    }

    const label = platform === "codeforces"
      ? "Codeforces"
      : platform === "stackoverflow"
        ? "Stack Overflow"
        : "CodeChef";
    return html(
      `${label} connected`,
      "Your account is verified and linked to HelloDev. Close this tab and return to the app; your developer stats will sync there.",
    );
  } catch (error) {
    console.error("Coding-platform OAuth callback failed:", error);
    return html(
      "Connection failed",
      error instanceof Error
        ? error.message
        : "HelloDev could not complete this provider connection. Return to the app and try again.",
      500,
    );
  }
});
