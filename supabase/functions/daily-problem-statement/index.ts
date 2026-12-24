import { createClient } from "npm:@supabase/supabase-js@2";
import { load } from "npm:cheerio@1.0.0";

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers });

function cleanText(value: string): string {
  return value
    .replace(/\u00a0/g, " ")
    .replace(/[ \t]+\n/g, "\n")
    .replace(/\n[ \t]+/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

function extractText(root: ReturnType<typeof load>, selector: string): string {
  const node = root(selector).first().clone();
  node.find("br").replaceWith("\n");
  node.find("p, li").each((_, element) => {
    root(element).append("\n");
  });
  return cleanText(node.text());
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function normalizeCodeforcesMath(html: string): string {
  // Codeforces uses $$...$$ for inline TeX and six dollar signs around
  // display equations. Convert those markers into inert custom tags so Flutter
  // can render TeX without executing the provider's page scripts.
  return html.replace(
    /\${6}([\s\S]+?)\${6}|\${3}([\s\S]+?)\${3}/g,
    (_match, displayFormula, inlineFormula) => {
      const formula = String(displayFormula ?? inlineFormula ?? "").trim();
      if (!formula) return "";
      const tag = displayFormula === undefined ? "tex-inline" : "tex-display";
      return `<${tag}>${escapeHtml(formula)}</${tag}>`;
    },
  );
}

function extractHtml(
  document: ReturnType<typeof load>,
  selector: string,
  removeSelectors: string[] = [],
): string {
  const node = document(selector).first().clone();
  if (node.length === 0) return "";

  for (const removeSelector of removeSelectors) {
    node.find(removeSelector).remove();
  }

  node.find(
    "script, style, iframe, object, embed, form, input, button, textarea, select, base, meta, link",
  ).remove();

  node.find("*").each((_, element) => {
    const item = document(element);
    for (const attribute of Object.keys(element.attribs ?? {})) {
      const name = attribute.toLowerCase();
      if (name.startsWith("on") || name === "style" || name === "srcset") {
        item.removeAttr(attribute);
        continue;
      }

      if (name !== "href" && name !== "src") continue;
      const value = item.attr(attribute)?.trim();
      if (!value) {
        item.removeAttr(attribute);
        continue;
      }

      try {
        const url = new URL(value, "https://codeforces.com");
        const isCodeforcesHost = url.hostname === "codeforces.com" ||
          url.hostname.endsWith(".codeforces.com");
        if (
          url.protocol !== "https:" ||
          url.username ||
          url.password ||
          (name === "src" && !isCodeforcesHost)
        ) {
          item.removeAttr(attribute);
        } else {
          item.attr(attribute, url.toString());
        }
      } catch {
        item.removeAttr(attribute);
      }
    }
  });

  return normalizeCodeforcesMath(node.html() ?? "");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers });
  }
  if (request.method !== "POST") {
    return json({ error: "Only POST requests are supported." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.toLowerCase().startsWith("bearer ")) {
    return json({ error: "Sign in to read this problem." }, 401);
  }
  if (!supabaseUrl || !anonKey) {
    return json({ error: "The problem statement service is not configured." }, 503);
  }

  try {
    const accessToken = authorization.slice("Bearer ".length).trim();
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser(accessToken);
    if (authError || !authData.user) {
      return json({ error: "Your HelloDev session has expired. Sign in again." }, 401);
    }

    const body = await request.json().catch(() => ({}));
    const source = String(body?.source ?? "").toLowerCase();
    const sourceProblemId = String(body?.sourceProblemId ?? "").trim();
    const suppliedName = String(body?.name ?? "").trim();

    // Never accept an arbitrary URL here. The host, path and identifiers are
    // validated and assembled by the server to prevent the function becoming
    // a general-purpose URL fetcher.
    if (source !== "codeforces") {
      return json({ error: "Native statements are not available for this provider yet." }, 400);
    }
    const match = sourceProblemId.match(/^(\d{1,10})-([A-Z][0-9]?)$/i);
    if (!match) {
      return json({ error: "This Codeforces problem identifier is invalid." }, 400);
    }

    const [, contestId, rawIndex] = match;
    const index = rawIndex.toUpperCase();
    const statementUrl = `https://codeforces.com/problemset/problem/${contestId}/${index}`;
    const response = await fetch(statementUrl, {
      headers: {
        "Accept": "text/html,application/xhtml+xml",
        "User-Agent": "HelloDev/1.0 (native coding problem reader)",
      },
      signal: AbortSignal.timeout(20000),
    });
    if (!response.ok) {
      console.error("Codeforces statement request failed:", response.status, sourceProblemId);
      return json({ error: "Codeforces could not provide this statement right now." }, 502);
    }

    const html = await response.text();
    const $ = load(html);
    const root = $(".problem-statement").first();
    if (root.length === 0) {
      return json({ error: "The original statement could not be parsed. Open it on Codeforces instead." }, 502);
    }

    const title = cleanText(root.find(".header .title").first().text()) || suppliedName;
    const statementNode = root.clone();
    statementNode.find(
      ".header, .input-specification, .output-specification, .sample-tests, .note",
    ).remove();
    statementNode.find("br").replaceWith("\n");
    statementNode.find("p, li").each((_, element) => {
      // `root` is the selected .problem-statement node, not Cheerio's
      // document function. Use the document selector for the cloned elements.
      $(element).append("\n");
    });

    const statementHtml = extractHtml($, ".problem-statement", [
      ".header",
      ".input-specification",
      ".output-specification",
      ".sample-tests",
      ".note",
    ]);
    const inputHtml = extractHtml(
      $,
      ".problem-statement .input-specification",
      [".section-title"],
    );
    const outputHtml = extractHtml(
      $,
      ".problem-statement .output-specification",
      [".section-title"],
    );
    const noteHtml = extractHtml($, ".problem-statement .note", [".section-title"]);

    const samples: Array<{ input: string; output: string }> = [];
    root.find(".sample-tests .sample-test").each((_, element) => {
      const sample = $(element);
      const input = cleanText(sample.find(".input pre").first().text());
      const output = cleanText(sample.find(".output pre").first().text());
      if (input || output) samples.push({ input, output });
    });

    const statement = cleanText(statementNode.text());
    if (!statement) {
      return json({ error: "The original statement was empty. Open it on Codeforces instead." }, 502);
    }

    return json({
      name: title,
      timeLimit: extractText($, ".problem-statement .time-limit"),
      memoryLimit: extractText($, ".problem-statement .memory-limit"),
      statement,
      input: extractText($, ".problem-statement .input-specification"),
      output: extractText($, ".problem-statement .output-specification"),
      samples,
      note: extractText($, ".problem-statement .note"),
      statementHtml,
      inputHtml,
      outputHtml,
      noteHtml,
    }, 200);
  } catch (error) {
    console.error("Native problem statement request failed:", error);
    return json({ error: "Could not load the problem statement. Try again in a moment." }, 500);
  }
});
