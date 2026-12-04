// OpenAI-compatible "custom LLM" endpoint for the Mixer Coach ElevenLabs voice agent.
// ElevenLabs handles speech (ASR + TTS); this function is the brain and forwards chat turns to OpenAI.
// The app never calls this URL; only the ElevenLabs agent knows it.
// Guards: optional shared secret (MIXER_LLM_SECRET), Mixer Coach system prompt required,
// capped output, and a global daily call cap in the database.
const OPENAI_URL = "https://api.openai.com/v1/chat/completions";
const MODEL = Deno.env.get("MIXER_OPENAI_MODEL") ?? "gpt-4.1-mini";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok", { status: 200 });
  const secret = Deno.env.get("MIXER_LLM_SECRET");
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) return err(401, "unauthorized");

  let body: any;
  try { body = await req.json(); } catch { return err(400, "invalid json"); }
  const messages = Array.isArray(body?.messages) ? body.messages : [];
  const system = messages.find((m: any) => m?.role === "system");
  if (!system || !String(system.content ?? "").includes("Mixer Coach")) return err(403, "not a Mixer Coach conversation");

  const key = Deno.env.get("OPENAI_API_KEY") ?? Deno.env.get("OPENAI_KEY");
  const stream = body.stream !== false;
  if (!key) return say("My OpenAI key isn't set up yet, so ask your manager to add it in Supabase. I'll be ready right after.", stream);
  if (!(await tick())) return say("I've hit today's coaching limit for the team. Let's pick it back up tomorrow.", stream);

  const payload: Record<string, unknown> = {
    model: MODEL,
    messages: messages.slice(-40),
    stream,
    temperature: typeof body.temperature === "number" ? body.temperature : 0.5,
    max_tokens: Math.min(Number(body.max_tokens) || 300, 400),
  };
  if (Array.isArray(body.tools) && body.tools.length) payload.tools = body.tools;
  if (stream) payload.stream_options = { include_usage: false };

  const upstream = await fetch(OPENAI_URL, {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(payload),
  });
  if (!upstream.ok) {
    console.error("openai", upstream.status, (await upstream.text()).slice(0, 300));
    return say("Sorry, my brain glitched for a second. Say that again?", stream);
  }
  return new Response(upstream.body, {
    status: 200,
    headers: { "Content-Type": stream ? "text/event-stream" : "application/json", "Cache-Control": "no-cache" },
  });
});

async function tick(): Promise<boolean> {
  const url = Deno.env.get("SUPABASE_URL");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !service) return true;
  const r = await fetch(`${url}/rest/v1/rpc/mixer_ai_global_tick`, {
    method: "POST",
    headers: { apikey: service, Authorization: `Bearer ${service}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_limit: 3000 }),
  });
  if (!r.ok) return true;
  return (await r.json()) === true;
}

function say(text: string, stream: boolean) {
  const id = `chatcmpl-mixer-${Date.now()}`;
  const created = Math.floor(Date.now() / 1000);
  if (!stream) {
    return new Response(JSON.stringify({
      id, object: "chat.completion", created, model: MODEL,
      choices: [{ index: 0, message: { role: "assistant", content: text }, finish_reason: "stop" }],
    }), { headers: { "Content-Type": "application/json" } });
  }
  const chunk = (delta: unknown, finish: string | null) =>
    `data: ${JSON.stringify({ id, object: "chat.completion.chunk", created, model: MODEL, choices: [{ index: 0, delta, finish_reason: finish }] })}\n\n`;
  const sse = chunk({ role: "assistant", content: text }, null) + chunk({}, "stop") + "data: [DONE]\n\n";
  return new Response(sse, { headers: { "Content-Type": "text/event-stream" } });
}

function err(status: number, message: string) {
  return new Response(JSON.stringify({ error: { message } }), { status, headers: { "Content-Type": "application/json" } });
}
