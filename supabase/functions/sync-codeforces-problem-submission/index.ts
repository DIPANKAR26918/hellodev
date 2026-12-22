import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: corsHeaders });

async function reserveCodeforcesSlot(admin: SupabaseClient) {
  const { data, error } = await admin.rpc("reserve_developer_platform_api_slot", {
    p_provider: "codeforces",
    p_interval_milliseconds: 2200,
  });
  if (error || typeof data !== "string") {
    throw new Error("Could not reserve a Codeforces API request slot.");
  }
  const reservedAt = Date.parse(data);
  if (!Number.isFinite(reservedAt)) {
    throw new Error("Codeforces API request slot was invalid.");
  }
  await new Promise<void>((resolve) =>
    setTimeout(resolve, Math.max(0, reservedAt - Date.now()))
  );
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Use POST to refresh an official Codeforces result." }, 405);
  }

  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in to HelloDev before checking a submission." }, 401);
  }
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "The submission sync service is not configured." }, 503);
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
    const problemId = String(body?.problemId ?? "").trim();
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(problemId)) {
      return json({ error: "Choose a valid HelloDev coding problem." }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const userId = authData.user.id;

    const [problemResult, accountResult] = await Promise.all([
      admin.from("daily_coding_problems")
        .select("id,source,source_problem_id,source_url")
        .eq("id", problemId)
        .maybeSingle(),
      admin.from("developer_platform_accounts")
        .select("handle")
        .eq("user_id", userId)
        .eq("platform", "codeforces")
        .maybeSingle(),
    ]);

    if (problemResult.error) throw problemResult.error;
    if (accountResult.error) throw accountResult.error;
    const problem = problemResult.data;
    const account = accountResult.data;
    if (!problem || problem.source !== "codeforces") {
      return json({ error: "This problem does not have a supported Codeforces judge." }, 404);
    }
    if (!account?.handle) {
      return json({
        error: "Link your Codeforces public handle in Profile → Coding account connections first.",
      }, 400);
    }

    const match = /^(\d+)-([A-Za-z0-9]+)$/.exec(String(problem.source_problem_id));
    if (!match) {
      return json({ error: "The Codeforces problem identifier is invalid." }, 500);
    }
    const contestId = Number(match[1]);
    const problemIndex = match[2];
    if (!Number.isSafeInteger(contestId)) {
      return json({ error: "The Codeforces contest identifier is invalid." }, 500);
    }

    await reserveCodeforcesSlot(admin);
    const response = await fetch(
      "https://codeforces.com/api/user.status?handle=" +
        encodeURIComponent(account.handle) + "&from=1&count=100",
      {
        headers: {
          "Accept": "application/json",
          "User-Agent": "HelloDev-SubmissionSync/1.0 (+https://github.com/DIPANKAR26918/hellodev)",
        },
        signal: AbortSignal.timeout(20_000),
      },
    );
    if (!response.ok) {
      throw new Error("Codeforces returned HTTP " + response.status + ".");
    }

    const payload = await response.json();
    if (payload?.status !== "OK" || !Array.isArray(payload?.result)) {
      throw new Error(payload?.comment ?? "Codeforces returned an invalid submission list.");
    }

    const submission = payload.result.find((item: Record<string, any>) =>
      Number(item.problem?.contestId) === contestId &&
      String(item.problem?.index ?? "") === problemIndex
    );
    if (!submission) {
      return json({
        found: false,
        message: "No matching submission was found in the latest 100 Codeforces submissions for @" +
          account.handle + ". Submit this problem on Codeforces, then refresh again.",
      });
    }

    const submissionId = Number(submission.id);
    const creationTime = Number(submission.creationTimeSeconds);
    if (!Number.isSafeInteger(submissionId) || creationTime <= 0) {
      throw new Error("Codeforces returned incomplete submission metadata.");
    }
    const submittedAt = new Date(creationTime * 1000).toISOString();
    const sourceUrl =
      "https://codeforces.com/contest/" + contestId +
      "/submission/" + submissionId;
    const result = {
      submissionId,
      handle: String(account.handle),
      language: String(submission.programmingLanguage ?? "Unknown").slice(0, 160),
      verdict: String(submission.verdict ?? "TESTING").slice(0, 80),
      timeConsumedMillis: Math.max(0, Number(submission.timeConsumedMillis ?? 0)),
      memoryConsumedBytes: Math.max(0, Number(submission.memoryConsumedBytes ?? 0)),
      submittedAt,
      sourceUrl,
    };

    const { error: saveError } = await admin
      .from("daily_problem_submissions")
      .upsert({
        problem_id: problem.id,
        user_id: userId,
        platform: "codeforces",
        platform_handle: account.handle,
        source_submission_id: submissionId,
        programming_language: result.language,
        verdict: result.verdict,
        time_consumed_ms: result.timeConsumedMillis,
        memory_consumed_bytes: result.memoryConsumedBytes,
        submitted_at: submittedAt,
        source_url: sourceUrl,
        synced_at: new Date().toISOString(),
      }, { onConflict: "user_id,problem_id,source_submission_id" });
    if (saveError) throw saveError;

    return json({
      found: true,
      source: "Codeforces",
      submission: result,
      ownershipVerified: false,
    });
  } catch (error) {
    console.error("Codeforces problem submission sync failed:", error);
    return json({
      error: error instanceof Error
        ? error.message
        : "Could not refresh the official Codeforces result.",
    }, 500);
  }
});
