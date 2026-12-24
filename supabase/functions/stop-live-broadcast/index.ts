import { createClient } from "npm:@supabase/supabase-js@2";
import { EgressClient } from "npm:livekit-server-sdk@2.21.0";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const liveKitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
const liveKitApiKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
const liveKitApiSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers });

function egressHost(url: string): string {
  const parsed = new URL(url);
  if (parsed.protocol === "wss:") parsed.protocol = "https:";
  else if (parsed.protocol === "ws:") parsed.protocol = "http:";
  return parsed.toString().replace(/\/$/, "");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return json({ error: "Only POST requests are supported." }, 405);

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in as the session host to stop a broadcast." }, 401);
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "Live broadcast server configuration is incomplete." }, 503);
  }

  try {
    const accessToken = authorization.slice("Bearer ".length).trim();
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser(accessToken);
    if (authError || !authData.user) {
      return json({ error: "Your sign-in has expired. Sign in again." }, 401);
    }
    const body = await request.json().catch(() => ({}));
    const sessionId = String(body?.sessionId ?? "").trim();
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(sessionId)) {
      return json({ error: "Choose a valid live session." }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: session, error } = await admin
      .from("developer_sessions")
      .select("id,host_id,live_egress_id,broadcast_status")
      .eq("id", sessionId)
      .maybeSingle();
    if (error) {
      console.error("Could not read live session:", error.message);
      return json({ error: "Could not verify this live session." }, 500);
    }
    if (!session || session.host_id !== authData.user.id) {
      return json({ error: "Only the session host can stop the broadcast." }, 403);
    }

    const egressId = session.live_egress_id as string | null;
    if (egressId && liveKitUrl && liveKitApiKey && liveKitApiSecret) {
      const egress = new EgressClient(egressHost(liveKitUrl), liveKitApiKey, liveKitApiSecret);
      try {
        await egress.stopEgress(egressId);
      } catch (stopError) {
        // A user may stop sharing from the browser's native picker or the
        // egress process may already have ended. Still mark the room offline.
        console.warn("LiveKit egress stop was not acknowledged:", stopError);
      }
    }

    const { error: updateError } = await admin
      .from("developer_sessions")
      .update({
        status: "ended",
        ended_at: new Date().toISOString(),
        broadcast_status: "ended",
        broadcast_ended_at: new Date().toISOString(),
        playback_url: null,
        live_egress_id: null,
      })
      .eq("id", sessionId)
      .eq("host_id", authData.user.id);
    if (updateError) {
      console.error("Could not update broadcast status:", updateError.message);
      return json({ error: "The stream stopped, but the session status could not be updated." }, 500);
    }
    return json({ status: "ended", broadcastStatus: "ended" });
  } catch (error) {
    console.error("Live broadcast stop failed:", error);
    return json({
      error: error instanceof Error ? error.message : "Could not stop the live broadcast.",
    }, 500);
  }
});
