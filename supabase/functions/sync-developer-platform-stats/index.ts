import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

type Platform = "leetcode" | "codeforces" | "stackoverflow";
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

const number = (value: unknown) =>
  typeof value === "number" && Number.isFinite(value) ? Math.round(value) : 0;

const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function getJson(url: string, init?: RequestInit) {
  const response = await fetch(url, {
    ...init,
    headers: {
      "User-Agent": "HelloDev/1.0 developer-profile-sync",
      ...(init?.headers ?? {}),
    },
  });
  const payload = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error("The platform returned HTTP " + response.status + ".");
  }
  return payload;
}

function leetCodePoints(s: PlatformSnapshot) {
  return Math.round(
    Math.min(1800, s.accepted_problems * 1.5) +
    Math.min(250, s.rating / 10) +
    Math.min(120, s.active_days * 1.5),
  );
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

async function fetchLeetCode(handle: string): Promise<PlatformSnapshot> {
  const query = `
    query getHelloDevPublicProfile($username: String!) {
      matchedUser(username: $username) {
        username
        profile { ranking }
        submitStatsGlobal {
          acSubmissionNum { difficulty count }
        }
        userCalendar { streak totalActiveDays }
      }
      userContestRanking(username: $username) {
        attendedContestsCount
        rating
        globalRanking
      }
    }`;
  const response = await getJson("https://leetcode.com/graphql", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Referer": "https://leetcode.com/",
    },
    body: JSON.stringify({ query, variables: { username: handle } }),
  });
  const matched = response?.data?.matchedUser;
  if (!matched) throw new Error("LeetCode username was not found or its profile is private.");
  const accepted = matched.submitStatsGlobal?.acSubmissionNum ?? [];
  const byDifficulty = new Map<string, number>(
    accepted.map((item: Record<string, unknown>) => [
      String(item.difficulty ?? ""),
      number(item.count),
    ]),
  );
  const easy = byDifficulty.get("Easy") ?? 0;
  const medium = byDifficulty.get("Medium") ?? 0;
  const hard = byDifficulty.get("Hard") ?? 0;
  const contest = response?.data?.userContestRanking;
  const calendar = matched.userCalendar ?? {};
  const snapshot: PlatformSnapshot = {
    accepted_problems: easy + medium + hard,
    easy_solved: easy,
    medium_solved: medium,
    hard_solved: hard,
    rating: number(contest?.rating),
    max_rating: number(contest?.rating),
    reputation: 0,
    answer_count: 0,
    question_count: 0,
    contest_count: number(contest?.attendedContestsCount),
    active_days: number(calendar.totalActiveDays),
    platform_rank: number(contest?.globalRanking) || number(matched.profile?.ranking) || null,
    platform_points: 0,
    raw_stats: {
      username: matched.username,
      streak: number(calendar.streak),
      globalRanking: number(contest?.globalRanking),
      contestRating: number(contest?.rating),
      attendedContests: number(contest?.attendedContestsCount),
    },
  };
  snapshot.platform_points = leetCodePoints(snapshot);
  return snapshot;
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

  // The database slot reservation serializes concurrent users across edge
  // instances and leaves a small safety margin over the documented 2-second limit.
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
    throw new Error("Use your Stack Overflow profile URL or numeric user ID.");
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

async function fetchSnapshot(platform: Platform, handle: string) {
  switch (platform) {
    case "leetcode":
      return await fetchLeetCode(handle);
    case "codeforces":
      return await fetchCodeforces(handle);
    case "stackoverflow":
      return await fetchStackOverflow(handle);
  }
}

function normalizeAccount(input: unknown): AccountInput {
  if (!input || typeof input !== "object") throw new Error("Invalid platform account.");
  const row = input as Record<string, unknown>;
  const platform = String(row.platform ?? "") as Platform;
  if (!["leetcode", "codeforces", "stackoverflow"].includes(platform)) {
    throw new Error("Choose LeetCode, Codeforces or Stack Overflow.");
  }
  const handle = String(row.handle ?? "").trim();
  if (!handle || handle.length > 100) throw new Error("Enter a valid profile handle.");
  return { platform, handle };
}

function profileUrl(platform: Platform, handle: string) {
  switch (platform) {
    case "leetcode":
      return "https://leetcode.com/u/" + encodeURIComponent(handle) + "/";
    case "codeforces":
      return "https://codeforces.com/profile/" + encodeURIComponent(handle);
    case "stackoverflow": {
      const id = stackOverflowUserId(handle);
      if (!id) throw new Error("Use a Stack Overflow profile URL or numeric user ID.");
      return "https://stackoverflow.com/users/" + encodeURIComponent(id) + "/";
    }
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
      return json({ error: "Submit one to three platform profiles." }, 400);
    }

    const userId = authData.user.id;
    const outcomes = await Promise.all(
      body.accounts.map(async (raw: unknown) => {
        const account = normalizeAccount(raw);
        const normalizedHandle = account.platform === "stackoverflow"
          ? stackOverflowUserId(account.handle)!
          : account.handle;
        // Fetch and validate the public profile before persisting the handle,
        // so a typo or unavailable profile never leaves a zero-score account.
        const snapshot = await fetchSnapshot(account.platform, normalizedHandle);
        const profile = profileUrl(account.platform, normalizedHandle);
        const { data: savedAccount, error: accountError } = await admin
          .from("developer_platform_accounts")
          .upsert(
            {
              user_id: userId,
              platform: account.platform,
              handle: normalizedHandle,
              profile_url: profile,
              updated_at: new Date().toISOString(),
            },
            { onConflict: "user_id,platform" },
          )
          .select("id,platform,handle,profile_url")
          .single();
        if (accountError || !savedAccount) throw accountError ?? new Error("Could not save this account.");

        const { error: statsError } = await admin
          .from("developer_platform_stats")
          .upsert(
            {
              account_id: savedAccount.id,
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
          handle: savedAccount.handle,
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
