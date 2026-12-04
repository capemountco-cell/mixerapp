// Mixer AI endpoint: OpenAI vision review of a recorded shake + text coaching.
// The OpenAI key stays in Supabase secrets (OPENAI_API_KEY); the app sends only a Mixer member token.
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const OPENAI_URL = "https://api.openai.com/v1/chat/completions";
const MODEL = Deno.env.get("MIXER_OPENAI_MODEL") ?? "gpt-4.1-mini";
const MAX_FRAMES = 8;

const REVIEW_SCHEMA = {
  name: "shake_review",
  strict: true,
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["score", "headline", "issues", "strengths", "drill", "spoken"],
    properties: {
      score: { type: "integer", description: "0-100 overall technique score" },
      headline: { type: "string", description: "One-line verdict" },
      issues: {
        type: "array",
        items: {
          type: "object",
          additionalProperties: false,
          required: ["title", "detail", "fix", "severity"],
          properties: {
            title: { type: "string" },
            detail: { type: "string" },
            fix: { type: "string" },
            severity: { type: "string", enum: ["high", "medium", "low"] },
          },
        },
      },
      strengths: { type: "array", items: { type: "string" } },
      drill: { type: "string", description: "One practice drill" },
      spoken: { type: "string", description: "2-3 sentence summary to be read aloud" },
    },
  },
};

const SYSTEM = `You are a head bartender coaching a trainee on the hard shake.
You get evenly spaced frames from a short video of them shaking a cocktail tin, plus body-pose measurements computed on the phone.
Proper hard shake: two hands on the tin (one on each end, cap end toward the guest/away from face), tin held at or just above shoulder height,
a long diagonal stroke driven from the elbows and shoulders (not a small wrist flick), steady rhythm of roughly 2.5-4 strokes per second,
10-15 seconds for drinks with citrus (until the tin frosts), relaxed shoulders, upright posture, tins sealed and pointed away from people.
Judge what you can actually see. Trust the measurements for timing and rhythm. Be specific, encouraging and practical. Max 4 issues.`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  const key = Deno.env.get("OPENAI_API_KEY") ?? Deno.env.get("OPENAI_KEY");
  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "Invalid JSON" }, 400); }

  if (body.action === "ping") return json({ ok: true, openai_configured: Boolean(key), model: MODEL });
  if (!key) return json({ error: "openai_not_configured" }, 503);

  const check = await rpc("mixer_ai_check", { p_token: String(body.token ?? ""), p_daily_limit: 40 });
  if (!check?.ok) return json({ error: check?.reason ?? "unauthorized" }, 403);

  if (body.action === "shake_review") {
    const frames = (Array.isArray(body.frames) ? body.frames : [])
      .filter((f): f is string => typeof f === "string" && f.length < 400_000)
      .slice(0, MAX_FRAMES);
    const metrics = JSON.stringify(body.metrics ?? {}).slice(0, 4000);
    const content: unknown[] = [
      { type: "text", text: `Trainee: ${check.name}. On-device measurements (JSON): ${metrics}\nFrames follow in time order. Review the shake.` },
      ...frames.map((b64) => ({ type: "image_url", image_url: { url: `data:image/jpeg;base64,${b64}`, detail: "low" } })),
    ];
    const res = await openai(key, {
      model: MODEL,
      temperature: 0.3,
      max_tokens: 900,
      response_format: { type: "json_schema", json_schema: REVIEW_SCHEMA },
      messages: [{ role: "system", content: SYSTEM }, { role: "user", content }],
    });
    if (!res.ok) return json({ error: "openai_failed", status: res.status, detail: res.text.slice(0, 300) }, 502);
    try {
      return json({ review: JSON.parse(res.content), model: MODEL });
    } catch {
      return json({ error: "parse_failed" }, 502);
    }
  }

  if (body.action === "coach") {
    // Text-only coaching turn (used when the voice agent is unavailable).
    const prompt = String(body.prompt ?? "").slice(0, 6000);
    const res = await openai(key, {
      model: MODEL,
      temperature: 0.5,
      max_tokens: 400,
      messages: [
        { role: "system", content: "You are Mixer Coach, a friendly head bartender. Answer in 1-4 short sentences, plain text." },
        { role: "user", content: prompt },
      ],
    });
    if (!res.ok) return json({ error: "openai_failed", status: res.status }, 502);
    return json({ reply: res.content.trim() });
  }

  return json({ error: "unknown action" }, 400);
});

async function openai(key: string, payload: unknown) {
  const r = await fetch(OPENAI_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  const text = await r.text();
  if (!r.ok) return { ok: false, status: r.status, text, content: "" };
  const data = JSON.parse(text);
  return { ok: true, status: r.status, text, content: String(data?.choices?.[0]?.message?.content ?? "") };
}

async function rpc(fn: string, args: unknown) {
  const url = Deno.env.get("SUPABASE_URL");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !service) return null;
  const r = await fetch(`${url}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: service, Authorization: `Bearer ${service}`, "Content-Type": "application/json" },
    body: JSON.stringify(args),
  });
  if (!r.ok) return null;
  return await r.json();
}

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}
