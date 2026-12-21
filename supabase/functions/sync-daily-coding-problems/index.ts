import { createClient } from "npm:@supabase/supabase-js@2";

type CodeforcesProblem = {
  contestId?: number;
  index?: string;
  name?: string;
  type?: string;
  rating?: number;
  points?: number;
  tags?: string[];
};

type CodeforcesProblemStatistic = {
  contestId?: number;
  index?: string;
  solvedCount?: number;
};

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

// Supabase's Edge Gateway validates the JWT signature when verify_jwt=true.
// After that platform check, inspect the verified JWT role so only the
// server-side service_role can trigger this scheduled sync.
function hasServiceRoleBearer(request: Request): boolean {
  const authorization = request.headers.get("Authorization") ?? "";
  const match = /^Bearer\\s+([A-Za-z0-9._~-]+)$/i.exec(authorization);
  if (!match) return false;

  const segments = match[1].split(".");
  if (segments.length !== 3) return false;

  try {
    const base64 = segments[1].replace(/-/g, "+").replace(/_/g, "/");
    const padded = base64.padEnd(Math.ceil(base64.length / 4) * 4, "=");
    const claims = JSON.parse(atob(padded));
    return claims?.role === "service_role" && claims?.iss === "supabase";
  } catch {
    return false;
  }
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return json({ error: "Use POST for the daily problem sync." }, 405);
  }

  if (!serviceRoleKey || !supabaseUrl) {
    return json({ error: "The server-side Supabase service key is not configured." }, 503);
  }

  // The gateway has already verified this JWT's signature. Restrict the
  // endpoint to the service_role JWT; never trust an unsigned role claim alone.
  if (!hasServiceRoleBearer(request)) {
    return json({ error: "A verified service_role bearer token is required." }, 403);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    // Share the database-backed global rate limiter with profile-stat syncs.
    const { data: reservedAtValue, error: slotError } = await admin.rpc(
      "reserve_developer_platform_api_slot",
      {
        p_provider: "codeforces",
        p_interval_milliseconds: 2200,
      },
    );
    if (slotError) {
      throw new Error("Could not reserve a Codeforces API request slot.");
    }
    const reservedAt = Date.parse(String(reservedAtValue));
    if (!Number.isFinite(reservedAt)) {
      throw new Error("The Codeforces API request slot was invalid.");
    }
    await new Promise<void>((resolve) =>
      setTimeout(resolve, Math.max(0, reservedAt - Date.now()))
    );

    // One response contains the full public problem metadata and solved counts.
    const response = await fetch(
      "https://codeforces.com/api/problemset.problems?lang=en",
      {
        headers: {
          "Accept": "application/json",
          "User-Agent": "HelloDev-DailyProblemIndexer/1.0 (+https://github.com/DIPANKAR26918/hellodev)",
        },
        signal: AbortSignal.timeout(25_000),
      },
    );
    if (!response.ok) {
      throw new Error(`Codeforces API returned HTTP ${response.status}.`);
    }

    const payload = await response.json();
    if (payload?.status !== "OK" ||
        !Array.isArray(payload?.result?.problems) ||
        !Array.isArray(payload?.result?.problemStatistics)) {
      throw new Error(payload?.comment ?? "Codeforces returned an invalid problemset payload.");
    }

    const problems = payload.result.problems as CodeforcesProblem[];
    const statistics = payload.result.problemStatistics as CodeforcesProblemStatistic[];
    const solvedByProblem = new Map<string, number>();
    for (const statistic of statistics) {
      if (statistic.contestId == null || !statistic.index) continue;
      solvedByProblem.set(
        `${statistic.contestId}-${statistic.index}`,
        Math.max(0, Number(statistic.solvedCount ?? 0)),
      );
    }

    const eligible = problems.filter((problem) =>
      problem.contestId != null &&
      Boolean(problem.index) &&
      Boolean(problem.name?.trim()) &&
      problem.type !== "QUESTION" &&
      Number(problem.rating ?? 0) >= 800 &&
      Number(problem.rating ?? 0) <= 3500
    );
    if (eligible.length === 0) throw new Error("No eligible programming problems were returned.");

    const latestContestId = Math.max(...eligible.map((problem) => problem.contestId ?? 0));
    const recent = eligible.filter((problem) =>
      (problem.contestId ?? 0) >= latestContestId - 120
    );
    const candidates = recent.length >= 40 ? recent : eligible;
    const maxSolved = Math.max(
      1,
      ...candidates.map((problem) =>
        solvedByProblem.get(`${problem.contestId}-${problem.index}`) ?? 0
      ),
    );

    const scored = candidates.map((problem) => {
      const key = `${problem.contestId}-${problem.index}`;
      const solvedCount = solvedByProblem.get(key) ?? 0;
      const recency = 1 - Math.min(
        1,
        Math.max(0, latestContestId - (problem.contestId ?? latestContestId)) / 120,
      );
      const popularity = Math.log1p(solvedCount) / Math.log1p(maxSolved);
      const ratingSignal = Math.min(1, (problem.rating ?? 800) / 3500);
      const score = 0.55 * popularity + 0.35 * recency + 0.10 * ratingSignal;
      return { problem, solvedCount, score };
    }).sort((a, b) => b.score - a.score);

    // Greedy diversity avoids a daily list dominated by one rating band or tag.
    const selected: typeof scored = [];
    const ratingBands = new Set<string>();
    const seenTags = new Set<string>();
    for (const candidate of scored) {
      if (selected.length >= 16) break;
      const rating = candidate.problem.rating ?? 0;
      const band = rating < 1200 ? "beginner"
        : rating < 1600 ? "intermediate"
        : rating < 2000 ? "advanced"
        : "expert";
      const tags = candidate.problem.tags ?? [];
      const novel = !ratingBands.has(band) || tags.some((tag) => !seenTags.has(tag));
      if (selected.length < 8 || novel) {
        selected.push(candidate);
        ratingBands.add(band);
        for (const tag of tags) seenTags.add(tag);
      }
    }
    if (selected.length < 8) {
      for (const candidate of scored) {
        if (selected.length >= 16) break;
        if (!selected.includes(candidate)) selected.push(candidate);
      }
    }

    const problemDate = new Date().toISOString().slice(0, 10);
    const rows = selected.map(({ problem, solvedCount, score }, sourceOrder) => ({
      source: "codeforces",
      source_problem_id: `${problem.contestId}-${problem.index}`,
      problem_date: problemDate,
      name: problem.name!.trim().slice(0, 240),
      source_url: `https://codeforces.com/contest/${problem.contestId}/problem/${encodeURIComponent(problem.index!)}`,
      rating: problem.rating ?? null,
      tags: (problem.tags ?? []).slice(0, 30),
      solved_count: solvedCount,
      featured_score: Number(score.toFixed(4)),
      source_order: sourceOrder,
      is_active: true,
      metadata: {
        contest_id: problem.contestId,
        problem_index: problem.index,
        problem_type: problem.type ?? "PROGRAMMING",
        points: problem.points ?? null,
      },
      fetched_at: new Date().toISOString(),
    }));

    const { error } = await admin
      .from("daily_coding_problems")
      .upsert(rows, { onConflict: "source,source_problem_id,problem_date" });
    if (error) throw error;

    return json({
      success: true,
      source: "Codeforces",
      problemDate,
      synced: rows.length,
      selection: "contest recency + solved-count signal + rating/tag diversity",
      contentPolicy: "Metadata and source links only; no problem statements are copied.",
    });
  } catch (error) {
    console.error("Daily coding problem sync failed:", error);
    return json({
      error: error instanceof Error ? error.message : "Daily problem sync failed.",
    }, 500);
  }
});
