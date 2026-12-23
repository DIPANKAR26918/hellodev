import { createClient } from "npm:@supabase/supabase-js@2";
import { AccessToken } from "npm:livekit-server-sdk@2.21.0";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const liveKitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
const liveKitApiKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
const liveKitApiSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: corsHeaders });

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Only POST requests are supported." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in to join this live session." }, 401);
  }

  if (!supabaseUrl || !anonKey) {
    console.error("Live Studio token endpoint is missing Supabase client configuration.");
    return json({ error: "Live Studio is not configured on the server yet." }, 503);
  }
  if (!liveKitUrl || !liveKitApiKey || !liveKitApiSecret) {
    console.error("Live Studio requires LIVEKIT_URL, LIVEKIT_API_KEY and LIVEKIT_API_SECRET.");
    return json({
      error: "Live Studio video is not configured on the HelloDev server. An administrator must add LIVEKIT_URL, LIVEKIT_API_KEY and LIVEKIT_API_SECRET to Supabase Edge Function secrets before camera, microphone or screen video can start.",
    }, 503);
  }

  try {
    const accessToken = authorization.slice("Bearer ".length).trim();
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser(accessToken);
    const user = authData.user;
    if (authError || !user) {
      return json({ error: "Your sign-in has expired. Sign in again." }, 401);
    }

    const body = await request.json().catch(() => ({}));
    const sessionId = String(body?.sessionId ?? "").trim();
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sessionId)) {
      return json({ error: "Choose a valid Live Studio session." }, 400);
    }

    // Use the authenticated caller's client for both lookup and membership checks.
    // The app already reads this session through the same RLS policies; using a
    // service-role client here added a second authorization path and caused
    // otherwise-visible rooms to fail token issuance when that key was absent
    // or mismatched in Edge Function secrets.
    const { data: session, error: sessionError } = await userClient
      .from("developer_sessions")
      .select("id,host_id,status,visibility,title")
      .eq("id", sessionId)
      .maybeSingle();

    if (sessionError) {
      console.error("Live Studio session lookup failed:", {
        code: sessionError.code,
        message: sessionError.message,
      });
      return json({ error: "Could not verify this live session. Refresh the room and try again." }, 500);
    }
    if (!session || session.status !== "live") {
      return json({ error: "This live session has ended or is no longer available." }, 404);
    }

    const isHost = session.host_id === user.id;
    if (!isHost && session.visibility !== "public") {
      const { data: membership, error: membershipError } = await userClient
        .from("developer_session_participants")
        .select("user_id")
        .eq("session_id", sessionId)
        .eq("user_id", user.id)
        .maybeSingle();
      if (membershipError || !membership) {
        return json({ error: "You do not have access to this private live session." }, 403);
      }
    }

    // A device suffix allows the host's phone camera and desktop screen-share
    // companion to be connected at the same time under one HelloDev account.
    const identity = `${user.id}-${crypto.randomUUID().slice(0, 8)}`;
    const displayName =
      String(user.user_metadata?.display_name ?? user.user_metadata?.full_name ?? "").trim() ||
      String(user.email ?? "HelloDev developer").split("@")[0];

    const token = new AccessToken(liveKitApiKey, liveKitApiSecret, {
      identity,
      name: displayName.slice(0, 80),
      ttl: "15m",
      metadata: JSON.stringify({
        helloDevUserId: user.id,
        sessionId,
        role: isHost ? "host" : "viewer",
      }),
    });

    token.addGrant({
      roomJoin: true,
      room: `hellodev-${sessionId}`,
      canPublish: isHost,
      canSubscribe: true,
      canPublishData: false,
    });

    const jwt = await token.toJwt();
    return json({
      serverUrl: liveKitUrl,
      token: jwt,
      identity,
      isHost,
      roomName: `hellodev-${sessionId}`,
    });
  } catch (error) {
    console.error("Live Studio token generation failed:", error);
    return json({
      error: error instanceof Error
        ? error.message
        : "Could not prepare the live video connection.",
    }, 500);
  }
});
