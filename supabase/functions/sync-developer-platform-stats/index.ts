import { createClient } from "npm:@supabase/supabase-js@2";
import {
  decryptCodingPlatformSecret,
  encryptCodingPlatformSecret,
} from "../_shared/coding_platform_tokens.ts";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

type Platform = "codeforces" | "stackoverflow" | "codechef";
type AccountInput = { platform: Platform; handle: string };

type PlatformSnapshot = {
  accepted_problems: number;
  easy_solved: number;
  medium_solved: number;
  hard_solved: number;
  rating: number;
  max_rating: number;
  reputation: number;
  answer_count: number;
  question_count: number;
  contest_count: number;
  active_days: number;
  platform_rank: number | null;
  platform_points: number;
  raw_stats: Record<string, unknown>;
};

const admin = createClient(supabaseUrl, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: corsHeaders });

const number = (value: unknown) => {
  const parsed = typeof value === "number" ? value : Number(value);
  return Number.isFinite(parsed) ? Math.round(parsed) : 0;
};

const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function getJson(url: string, init?: RequestInit) {
  const response = await fetch(url, {
    ...init,
    headers: {
      "User-Agent": "HelloDev/1.0 developer-profile-sync",
      "Accept": "application/json",
      ...(init?.headers ?? {}),
    },
    signal: init?.signal ?? AbortSignal.timeout(15000),
  });
  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error("The platform returned HTTP " + response.status + ".");
  }
  return payload;
}

function codeforcesPoints(s: PlatformSnapshot) {
  return Math.round(
    Math.min(1200, Math.max(0, s.max_rating, s.rating) * 0.65) +
    Math.min(800, s.accepted_problems * 0.35) +
    Math.min(150, s.active_days),
  );
}

function stackOverflowPoints(s: PlatformSnapshot) {
  return Math.round(
    Math.min(1000, s.reputation / 20) +
    Math.min(500, s.answer_count * 2) +
    Math.min(250, s.question_count),
  );
}

function codeChefPoints(s: PlatformSnapshot) {
  return Math.round(
    Math.min(1000, Math.max(0, s.rating) * 0.55) +
    Math.min(700, s.accepted_problems * 0.45) +
    Math.min(200, s.contest_count * 3),
  );
}

async function waitForCodeforcesApiSlot() {
  const { data, error } = await admin.rpc(
    "reserve_developer_platform_api_slot",
    {
      p_provider: "codeforces",
      p_interval_milliseconds: 2200,
    },
  );
  if (error || typeof data !== "string") {
    throw new Error("Could not reserve a Codeforces API request slot.");
  }
  const reservedAt = Date.parse(data);
  if (!Number.isFinite(reservedAt)) {
    throw new Error("Codeforces API request slot was invalid.");
  }
  await delay(Math.max(0, reservedAt - Date.now()));
}

async function fetchCodeforces(handle: string): Promise<PlatformSnapshot> {
  await waitForCodeforcesApiSlot();
  const infoPayload = await getJson(
    "https://codeforces.com/api/user.info?handles=" + encodeURIComponent(handle),
  );
  if (infoPayload?.status !== "OK" || !Array.isArray(infoPayload.result) || !infoPayload.result[0]) {
    throw new Error(infoPayload?.comment ?? "Codeforces username was not found.");
  }
  const user = infoPayload.result[0];

  await waitForCodeforcesApiSlot();
  const submissionPayload = await getJson(
    "https://codeforces.com/api/user.status?handle=" +
      encodeURIComponent(handle) + "&from=1&count=10000",
  );
  if (submissionPayload?.status !== "OK" || !Array.isArray(submissionPayload.result)) {
    throw new Error(submissionPayload?.comment ?? "Could not load Codeforces submissions.");
  }

  const solved = new Set<string>();
  const activeDays = new Set<number>();
  for (const submission of submissionPayload.result) {
    if (number(submission.creationTimeSeconds) > 0) {
      activeDays.add(Math.floor(number(submission.creationTimeSeconds) / 86400));
    }
    if (
      submission.verdict === "OK" &&
      submission.problem?.contestId != null &&
      submission.problem?.index
    ) {
      solved.add(String(submission.problem.contestId) + ":" + String(submission.problem.index));
    }
  }

  const snapshot: PlatformSnapshot = {
    accepted_problems: solved.size,
    easy_solved: 0,
    medium_solved: 0,
    hard_solved: 0,
    rating: number(user.rating),
    max_rating: number(user.maxRating),
    reputation: 0,
    answer_count: 0,
    question_count: 0,
    contest_count: 0,
    active_days: activeDays.size,
    platform_rank: number(user.rank) || null,
    platform_points: 0,
    raw_stats: {
      handle: user.handle,
      rank: user.rank ?? null,
      rating: number(user.rating),
      maxRating: number(user.maxRating),
      contribution: number(user.contribution),
      city: user.city ?? null,
      submissionsSampled: 10000,
    },
  };
  snapshot.platform_points = codeforcesPoints(snapshot);
  return snapshot;
}

function stackOverflowUserId(value: string) {
  const match = value.match(/(?:users\/)?(\d+)(?:\/|$)/);
  return match?.[1] ?? (/^\d+$/.test(value) ? value : null);
}

async function fetchStackOverflow(handle: string): Promise<PlatformSnapshot> {
  const userId = stackOverflowUserId(handle);
  if (!userId) {
    throw new Error("The verified Stack Overflow account ID is invalid. Reconnect this account.");
  }
  const payload = await getJson(
    "https://api.stackexchange.com/2.3/users/" +
      encodeURIComponent(userId) + "?site=stackoverflow",
  );
  const user = payload?.items?.[0];
  if (!user) throw new Error("Stack Overflow user was not found.");
  const snapshot: PlatformSnapshot = {
    accepted_problems: 0,
    easy_solved: 0,
    medium_solved: 0,
    hard_solved: 0,
    rating: 0,
    max_rating: 0,
    reputation: number(user.reputation),
    answer_count: number(user.answer_count),
    question_count: number(user.question_count),
    contest_count: 0,
    active_days: 0,
    platform_rank: null,
    platform_points: 0,
    raw_stats: {
      displayName: user.display_name ?? "",
      badgeCounts: user.badge_counts ?? {},
      lastAccessDate: number(user.last_access_date),
    },
  };
  snapshot.platform_points = stackOverflowPoints(snapshot);
  return snapshot;
}

function credentialAssociatedData(userId: string, purpose: "access" | "refresh") {
  return userId + ":codechef:" + purpose;
}

async function codeChefAccessToken(userId: string): Promise<string> {
  const { data: credential, error } = await admin
    .from("developer_platform_oauth_credentials")
    .select(
      "access_token_ciphertext,access_token_iv,refresh_token_ciphertext,refresh_token_iv,token_expires_at",
    )
    .eq("user_id", userId)
    .eq("platform", "codechef")
    .maybeSingle();

  if (error) throw new Error("Could not load the secure CodeChef connection.");
  if (!credential) {
    throw new Error("Reconnect CodeChef to restore its secure API connection.");
  }

  let accessToken = await decryptCodingPlatformSecret(
    {
      ciphertext: String(credential.access_token_ciphertext),
      iv: String(credential.access_token_iv),
    },
    credentialAssociatedData(userId, "access"),
  );

  const expiresAt = Date.parse(String(credential.token_expires_at));
  if (Number.isFinite(expiresAt) && expiresAt > Date.now() + 60_000) {
    return accessToken;
  }

  if (!credential.refresh_token_ciphertext || !credential.refresh_token_iv) {
    throw new Error("The CodeChef authorization expired. Disconnect and connect it again.");
  }

  const clientId = Deno.env.get("CODECHEF_CLIENT_ID") ?? "";
  const clientSecret = Deno.env.get("CODECHEF_CLIENT_SECRET") ?? "";
  if (!clientId || !clientSecret) {
    throw new Error("CodeChef token refresh is not configured on HelloDev.");
  }

  const refreshToken = await decryptCodingPlatformSecret(
    {
      ciphertext: String(credential.refresh_token_ciphertext),
      iv: String(credential.refresh_token_iv),
    },
    credentialAssociatedData(userId, "refresh"),
  );
  const refreshResponse = await fetch("https://api.codechef.com/oauth/token", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Accept": "application/json",
    },
    body: JSON.stringify({
      grant_type: "refresh_token",
      refresh_token: refreshToken,
      client_id: clientId,
      client_secret: clientSecret,
    }),
    signal: AbortSignal.timeout(15000),
  });
  const refreshPayload = await refreshResponse.json().catch(() => ({}));
  const tokenData = refreshPayload?.result?.data ?? refreshPayload?.data ?? refreshPayload;
  const nextAccessToken = String(tokenData?.access_token ?? "");
  const nextRefreshToken = String(tokenData?.refresh_token ?? "") || refreshToken;
  const expiresIn = Number(tokenData?.expires_in);

  if (!refreshResponse.ok || !nextAccessToken) {
    console.error("CodeChef refresh token exchange was rejected:", refreshPayload?.status ?? refreshResponse.status);
    throw new Error("CodeChef authorization expired. Disconnect and connect the account again.");
  }

  const encryptedAccess = await encryptCodingPlatformSecret(
    nextAccessToken,
    credentialAssociatedData(userId, "access"),
  );
  const encryptedRefresh = await encryptCodingPlatformSecret(
    nextRefreshToken,
    credentialAssociatedData(userId, "refresh"),
  );
  const { error: updateError } = await admin
    .from("developer_platform_oauth_credentials")
    .update({
      access_token_ciphertext: encryptedAccess.ciphertext,
      access_token_iv: encryptedAccess.iv,
      refresh_token_ciphertext: encryptedRefresh.ciphertext,
      refresh_token_iv: encryptedRefresh.iv,
      token_expires_at: new Date(
        Date.now() + (Number.isFinite(expiresIn) && expiresIn > 0 ? expiresIn : 3600) * 1000,
      ).toISOString(),
      updated_at: new Date().toISOString(),
    })
    .eq("user_id", userId)
    .eq("platform", "codechef");
  if (updateError) {
    throw new Error("CodeChef refreshed, but HelloDev could not store the new secure token.");
  }

  accessToken = nextAccessToken;
  return accessToken;
}

function objectValue(value: unknown): Record<string, unknown> {
  return value && typeof value === "object"
    ? value as Record<string, unknown>
    : {};
}

function firstValue(record: Record<string, unknown>, ...keys: string[]): unknown {
  for (const key of keys) {
    if (record[key] !== undefined && record[key] !== null) return record[key];
  }
  return undefined;
}

function countSolvedProblems(value: unknown): number {
  const unique = new Set<string>();
  const visit = (node: unknown) => {
    if (Array.isArray(node)) {
      for (const item of node) {
        if (typeof item === "string" || typeof item === "number") {
          unique.add(String(item));
        } else {
          visit(item);
        }
      }
    } else if (node && typeof node === "object") {
      for (const nested of Object.values(node as Record<string, unknown>)) {
        visit(nested);
      }
    }
  };
  visit(value);
  return unique.size;
}

async function fetchCodeChef(handle: string, userId: string): Promise<PlatformSnapshot> {
  const accessToken = await codeChefAccessToken(userId);
  // /users/me is the identity anchor: sync only the same account that completed
  // the OAuth callback, rather than trusting a client-supplied public handle.
  const payload = await getJson("https://api.codechef.com/users/me", {
    headers: { "Authorization": "Bearer " + accessToken },
  });
  const data = objectValue(payload?.result?.data ?? payload?.data);
  const content = data.content;
  const user = objectValue(
    Array.isArray(content) ? content[0] : content ?? data.user ?? data,
  );
  const verifiedHandle = String(
    firstValue(user, "username", "user_name") ?? "",
  ).trim();
  if (!verifiedHandle || verifiedHandle.toLowerCase() !== handle.toLowerCase()) {
    throw new Error("The authorized CodeChef identity changed. Disconnect and reconnect it.");
  }

  const ratings = objectValue(firstValue(user, "ratings", "rating"));
  const rankings = objectValue(firstValue(user, "rankings"));
  const allContestRanking = objectValue(
    firstValue(rankings, "all_contest_ranking", "allContestRanking"),
  );
  const submissionStats = objectValue(
    firstValue(user, "submission_stats", "submissionStats"),
  );
  const problemStats = objectValue(
    firstValue(user, "problem_stats", "problemStats"),
  );
  const solved = objectValue(firstValue(problemStats, "solved"));
  const rating = number(firstValue(
    ratings,
    "all_contest",
    "allContest",
    "long",
    "short",
    "l_time",
    "lTime",
  ));
  const maxRating = number(firstValue(user, "highest_rating", "highestRating")) || rating;
  const acceptedProblems = countSolvedProblems(solved) ||
    number(firstValue(submissionStats, "solved_problems", "solvedProblems")) ||
    number(firstValue(submissionStats, "accepted_solutions", "acceptedSolutions"));
  const contestCount = number(firstValue(
    user,
    "contests_participated",
    "contestsParticipated",
  ));
  const rank = number(firstValue(
    allContestRanking,
    "rank",
    "global_rank",
    "globalRank",
  ));

  const snapshot: PlatformSnapshot = {
    accepted_problems: acceptedProblems,
    // CodeChef's documented user object does not guarantee per-difficulty
    // totals, so do not fabricate them.
    easy_solved: 0,
    medium_solved: 0,
    hard_solved: 0,
    rating,
    max_rating: maxRating,
    reputation: 0,
    answer_count: 0,
    question_count: 0,
    contest_count: contestCount,
    active_days: 0,
    platform_rank: rank || null,
    platform_points: 0,
    raw_stats: {
      username: verifiedHandle,
      ratings,
      rankings,
      submissionStats,
      contestsParticipated: contestCount,
    },
  };
  snapshot.platform_points = codeChefPoints(snapshot);
  return snapshot;
}

async function fetchSnapshot(
  platform: Platform,
  handle: string,
  userId: string,
): Promise<PlatformSnapshot> {
  switch (platform) {
    case "codeforces":
      return await fetchCodeforces(handle);
    case "stackoverflow":
      return await fetchStackOverflow(handle);
    case "codechef":
      return await fetchCodeChef(handle, userId);
  }
}

function normalizeAccount(input: unknown): AccountInput {
  if (!input || typeof input !== "object") throw new Error("Invalid platform account.");
  const row = input as Record<string, unknown>;
  const platform = String(row.platform ?? "") as Platform;
  if (!["codeforces", "stackoverflow", "codechef"].includes(platform)) {
    throw new Error("Choose a supported and officially connected coding platform.");
  }
  const handle = String(row.handle ?? "").trim();
  if (!handle || handle.length > 100) throw new Error("The connected profile handle is invalid.");
  return { platform, handle };
}

function profileUrl(platform: Platform, handle: string) {
  switch (platform) {
    case "codeforces":
      return "https://codeforces.com/profile/" + encodeURIComponent(handle);
    case "stackoverflow": {
      const id = stackOverflowUserId(handle);
      if (!id) throw new Error("The verified Stack Overflow account ID is invalid.");
      return "https://stackoverflow.com/users/" + encodeURIComponent(id) + "/";
    }
    case "codechef":
      return "https://www.codechef.com/users/" + encodeURIComponent(handle);
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);

  const authorization = request.headers.get("Authorization");
  if (!authorization) return json({ error: "Sign in to sync coding profiles." }, 401);

  try {
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser();
    if (authError || !authData.user) return json({ error: "Your session has expired. Sign in again." }, 401);

    const body = await request.json();
    if (!Array.isArray(body?.accounts) || body.accounts.length < 1 || body.accounts.length > 3) {
      return json({ error: "Submit one to three connected platform profiles." }, 400);
    }

    const userId = authData.user.id;
    const outcomes = await Promise.all(
      body.accounts.map(async (raw: unknown) => {
        const account = normalizeAccount(raw);
        const normalizedHandle = account.platform === "stackoverflow"
          ? stackOverflowUserId(account.handle)!
          : account.handle;
        const { data: linkedAccount, error: accountLookupError } = await admin
          .from("developer_platform_accounts")
          .select("id,platform,handle,profile_url,ownership_verified")
          .eq("user_id", userId)
          .eq("platform", account.platform)
          .maybeSingle();
        if (accountLookupError) throw accountLookupError;
        if (!linkedAccount || linkedAccount.ownership_verified !== true) {
          throw new Error("Connect this platform with its official sign-in before syncing stats.");
        }
        if (linkedAccount.handle !== normalizedHandle) {
          throw new Error("The requested handle does not match your verified connected account. Reconnect the provider.");
        }

        const snapshot = await fetchSnapshot(account.platform, normalizedHandle, userId);
        const profile = profileUrl(account.platform, normalizedHandle);
        const { error: statsError } = await admin
          .from("developer_platform_stats")
          .upsert(
            {
              account_id: linkedAccount.id,
              user_id: userId,
              platform: account.platform,
              ...snapshot,
              last_synced_at: new Date().toISOString(),
              sync_error: null,
            },
            { onConflict: "account_id" },
          );
        if (statsError) throw statsError;

        return {
          platform: account.platform,
          handle: linkedAccount.handle,
          profile_url: profile,
          platform_points: snapshot.platform_points,
          accepted_problems: snapshot.accepted_problems,
          reputation: snapshot.reputation,
        };
      }),
    );

    return json({ synced: outcomes.length, accounts: outcomes });
  } catch (error) {
    console.error("Developer platform sync failed:", error);
    return json(
      { error: error instanceof Error ? error.message : "Could not sync coding profiles." },
      400,
    );
  }
});
