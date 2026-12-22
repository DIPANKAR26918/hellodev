import { createClient } from "npm:@supabase/supabase-js@2";
import {
  EgressClient,
  SegmentedFileOutput,
  S3Upload,
  EncodingOptionsPreset,
} from "npm:livekit-server-sdk@2.21.0";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const liveKitUrl = Deno.env.get("LIVEKIT_URL") ?? "";
const liveKitApiKey = Deno.env.get("LIVEKIT_API_KEY") ?? "";
const liveKitApiSecret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
const bucket = Deno.env.get("LIVE_BROADCAST_BUCKET") ?? "live-broadcasts";
const storageRegion = Deno.env.get("SUPABASE_STORAGE_S3_REGION") ?? "";
const storageAccessKey = Deno.env.get("SUPABASE_STORAGE_S3_ACCESS_KEY") ?? "";
const storageSecret = Deno.env.get("SUPABASE_STORAGE_S3_SECRET") ?? "";
const configuredStorageEndpoint = Deno.env.get("SUPABASE_STORAGE_S3_ENDPOINT") ?? "";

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
  if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
    throw new Error("LIVEKIT_URL must be an HTTPS or WSS URL.");
  }
  return parsed.toString().replace(/\/$/, "");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return json({ error: "Only POST requests are supported." }, 405);

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in as the session host to start a broadcast." }, 401);
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "Live broadcast server configuration is incomplete." }, 503);
  }
  if (!liveKitUrl || !liveKitApiKey || !liveKitApiSecret) {
    return json({ error: "Live Studio media is not configured. Add LIVEKIT_URL, LIVEKIT_API_KEY and LIVEKIT_API_SECRET to Supabase Edge Function secrets." }, 503);
  }
  if (!storageRegion || !storageAccessKey || !storageSecret) {
    return json({
      error: "Live broadcast storage is not configured. Add the Supabase Storage S3 credentials in Edge Function secrets.",
    }, 503);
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
    const { data: session, error: sessionError } = await admin
      .from("developer_sessions")
      .select("id,host_id,status,broadcast_status,live_egress_id,playback_url,visibility")
      .eq("id", sessionId)
      .maybeSingle();

    if (sessionError) {
      console.error("Could not read live session:", sessionError.message);
      return json({ error: "Could not verify this live session." }, 500);
    }
    if (!session || session.status !== "live") {
      return json({ error: "This live session has already ended." }, 404);
    }
    if (session.host_id !== authData.user.id) {
      return json({ error: "Only the session host can start the broadcast." }, 403);
    }
    if (session.visibility !== "public") {
      return json({
        error: "Private sessions stay on the private LiveKit connection and cannot publish a public HLS URL.",
      }, 403);
    }
    if (session.broadcast_status === "live" && session.live_egress_id && session.playback_url) {
      return json({
        egressId: session.live_egress_id,
        playbackUrl: session.playback_url,
        broadcastStatus: "live",
        alreadyRunning: true,
      });
    }
    if (session.broadcast_status === "starting") {
      return json({ error: "The live broadcast is already starting. Try again in a moment." }, 409);
    }

    const { data: startingRows, error: markStartingError } = await admin
      .from("developer_sessions")
      .update({
        broadcast_status: "starting",
        broadcast_ended_at: null,
        playback_url: null,
      })
      .eq("id", sessionId)
      .eq("host_id", authData.user.id)
      .eq("status", "live")
      .eq("broadcast_status", session.broadcast_status)
      .select("id");
    if (markStartingError) {
      console.error("Could not mark broadcast as starting:", markStartingError.message);
      return json({ error: "Could not prepare the live broadcast." }, 500);
    }
    if (!startingRows || startingRows.length === 0) {
      return json({ error: "The broadcast is already starting on another device." }, 409);
    }

    const projectRef = new URL(supabaseUrl).hostname.split(".")[0];
    const endpoint = configuredStorageEndpoint ||
      `https://${projectRef}.storage.supabase.co/storage/v1/s3`;
    const storagePublicBase = `${supabaseUrl.replace(/\/$/, "")}/storage/v1/object/public/${bucket}`;
    const playlistPath = `live/${sessionId}/index.m3u8`;
    const playbackUrl = `${storagePublicBase}/${playlistPath}`;

    const output = new SegmentedFileOutput({
      filenamePrefix: `live/${sessionId}/segment`,
      playlistName: `live/${sessionId}/archive.m3u8`,
      livePlaylistName: playlistPath,
      segmentDuration: 2,
      output: {
        case: "s3",
        value: new S3Upload({
          accessKey: storageAccessKey,
          secret: storageSecret,
          bucket,
          region: storageRegion,
          endpoint,
          forcePathStyle: true,
        }),
      },
    });

    const egress = new EgressClient(
      egressHost(liveKitUrl),
      liveKitApiKey,
      liveKitApiSecret,
    );
    const egressInfo = await egress.startRoomCompositeEgress(
      `hellodev-${sessionId}`,
      output,
      {
        layout: "speaker",
        encodingOptions: EncodingOptionsPreset.H264_720P_30,
        audioOnly: false,
        videoOnly: false,
      },
    );

    const egressId = egressInfo.egressId;
    if (!egressId) throw new Error("LiveKit did not return an egress ID.");

    const { error: updateError } = await admin
      .from("developer_sessions")
      .update({
        live_egress_id: egressId,
        playback_url: playbackUrl,
        broadcast_status: "live",
        broadcast_started_at: new Date().toISOString(),
        broadcast_ended_at: null,
      })
      .eq("id", sessionId)
      .eq("host_id", authData.user.id)
      .eq("status", "live");
    if (updateError) {
      // Do not orphan a live egress process if saving the playback URL fails.
      try { await egress.stopEgress(egressId); } catch (_) { /* best effort */ }
      throw updateError;
    }

    return json({
      egressId,
      playbackUrl,
      broadcastStatus: "live",
      alreadyRunning: false,
    });
  } catch (error) {
    console.error("Live broadcast start failed:", error);
    const message = error instanceof Error ? error.message : "Could not start the live broadcast.";
    return json({ error: message }, 500);
  }
});
