import { createClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@5.9.6";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const webhookSecret = Deno.env.get("PUSH_WEBHOOK_SECRET")!;

type NotificationRecord = {
  id: string;
  recipient_id: string;
  actor_id: string | null;
  event_type: string;
  entity_type: string;
  entity_id: string | null;
};

const admin = createClient(supabaseUrl, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function notificationCopy(eventType: string, actorName: string) {
  switch (eventType) {
    case "follow":
      return { title: "New follower", body: actorName + " started following you." };
    case "follow_request":
      return { title: "Follow request", body: actorName + " requested to follow you." };
    case "like":
      return { title: "Your work got some love", body: actorName + " liked your post." };
    case "comment":
      return { title: "New comment", body: actorName + " commented on your post." };
    case "repost":
      return { title: "Your post was shared", body: actorName + " reposted your work." };
    case "message":
      return { title: "New message", body: actorName + " sent you a message." };
    default:
      return { title: "HelloDev activity", body: "You have a new notification." };
  }
}

async function getGoogleAccessToken(serviceAccount: {
  client_email: string;
  private_key: string;
  private_key_id?: string;
}) {
  const privateKey = await importPKCS8(serviceAccount.private_key, "RS256");
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({
      alg: "RS256",
      typ: "JWT",
      ...(serviceAccount.private_key_id
        ? { kid: serviceAccount.private_key_id }
        : {}),
    })
    .setIssuer(serviceAccount.client_email)
    .setSubject(serviceAccount.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt()
    .setExpirationTime("1h")
    .sign(privateKey);

  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const result = await response.json();
  if (!response.ok || !result.access_token) {
    throw new Error("Google OAuth token exchange failed: " + JSON.stringify(result));
  }
  return result.access_token as string;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }
  if (
    !webhookSecret ||
    request.headers.get("x-hellodev-webhook-secret") !== webhookSecret
  ) {
    return new Response("Unauthorized", { status: 401 });
  }

  try {
    const payload = await request.json();
    const notificationId = payload?.record?.id as string | undefined;
    if (!notificationId) {
      return Response.json({ error: "Missing inserted notification id." }, { status: 400 });
    }

    const { data: notification, error: notificationError } = await admin
      .from("notifications")
      .select("id,recipient_id,actor_id,event_type,entity_type,entity_id")
      .eq("id", notificationId)
      .maybeSingle<NotificationRecord>();
    if (notificationError) throw notificationError;
    if (!notification) {
      return Response.json({ skipped: true, reason: "Notification no longer exists." });
    }

    const { data: tokens, error: tokenError } = await admin
      .from("device_push_tokens")
      .select("user_id,token,platform")
      .eq("user_id", notification.recipient_id);
    if (tokenError) throw tokenError;
    if (!tokens?.length) {
      return Response.json({ sent: 0, reason: "Recipient has no registered devices." });
    }

    let actorName = "A developer";
    if (notification.actor_id) {
      const { data: actor } = await admin
        .from("profiles")
        .select("display_name,username")
        .eq("id", notification.actor_id)
        .maybeSingle();
      actorName =
        actor?.display_name?.trim() ||
        (actor?.username ? "@" + actor.username : actorName);
    }

    const copy = notificationCopy(notification.event_type, actorName);
    const firebaseServiceAccount = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
    if (!firebaseServiceAccount) {
      throw new Error("Missing FIREBASE_SERVICE_ACCOUNT secret.");
    }
    const serviceAccount = JSON.parse(firebaseServiceAccount);
    if (!serviceAccount.project_id) {
      throw new Error("Firebase service account is missing project_id.");
    }
    const accessToken = await getGoogleAccessToken(serviceAccount);

    const outcomes = await Promise.all(
      tokens.map(async (device) => {
        const response = await fetch(
          "https://fcm.googleapis.com/v1/projects/" +
            serviceAccount.project_id +
            "/messages:send",
          {
            method: "POST",
            headers: {
              Authorization: "Bearer " + accessToken,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token: device.token,
                notification: copy,
                data: {
                  notification_id: notification.id,
                  event_type: notification.event_type,
                  entity_type: notification.entity_type,
                  entity_id: notification.entity_id ?? "",
                },
                android: {
                  priority: "HIGH",
                  notification: {
                    channel_id: "hellodev_activity",
                    icon: "ic_stat_hellodev",
                    click_action: "FLUTTER_NOTIFICATION_CLICK",
                  },
                },
                apns: {
                  payload: {
                    aps: { sound: "default" },
                  },
                },
              },
            }),
          },
        );
        const responseBody = await response.text();
        if (!response.ok) {
          if (responseBody.includes("UNREGISTERED")) {
            await admin
              .from("device_push_tokens")
              .delete()
              .eq("user_id", device.user_id)
              .eq("token", device.token);
          }
          return { platform: device.platform, sent: false, status: response.status };
        }
        return { platform: device.platform, sent: true };
      }),
    );

    return Response.json({
      notification_id: notification.id,
      sent: outcomes.filter((item) => item.sent).length,
      failed: outcomes.filter((item) => !item.sent).length,
    });
  } catch (error) {
    console.error("HelloDev push delivery failed:", error);
    return Response.json(
      { error: error instanceof Error ? error.message : "Push delivery failed." },
      { status: 500 },
    );
  }
});
