const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "Content-Type, x-app-token",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), {
    status,
    headers: { ...CORS, "content-type": "application/json" },
  });

async function claude(messages, env) {
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": env.ANTHROPIC_KEY,
      "anthropic-version": "2023-06-01",
      "content-type": "application/json",
    },
    body: JSON.stringify({ model: "claude-sonnet-5-5", max_tokens: 1000, messages }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Claude error");
  return d.content.map(c => c.text || "").join("");
}

async function gemini(messages, env) {
  const contents = messages.map(m => ({
    role: m.role === "assistant" ? "model" : "user",
    parts: [{ text: m.content }],
  }));
  const r = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
    {
      method: "POST",
      headers: { "x-goog-api-key": env.GEMINI_KEY, "content-type": "application/json" },
      body: JSON.stringify({ contents }),
    }
  );
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Gemini error");
  return d.candidates?.[0]?.content?.parts?.map(p => p.text).join("") || "";
}

async function llama(messages, env) {
  const r = await fetch("https://api.groq.com/openai/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${env.GROQ_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ model: "llama-3.3-70b-versatile", messages, max_tokens: 1000 }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Llama error");
  return d.choices[0].message.content;
}

const providers = { claude, gemini, llama };

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    const url = new URL(request.url);
    if (request.method === "GET") return new Response("ok", { headers: CORS });
    if (url.pathname !== "/chat") return json({ error: "not found" }, 404);
    if (request.headers.get("x-app-token") !== env.APP_TOKEN)
      return json({ error: "unauthorized" }, 401);
    let body;
    try { body = await request.json(); } catch { return json({ error: "bad request" }, 400); }
    const fn = providers[body.provider];
    if (!fn || !Array.isArray(body.messages)) return json({ error: "bad request" }, 400);
    try {
      return json({ text: await fn(body.messages.slice(-20), env) });
    } catch (e) {
      return json({ error: e.message }, 500);
    }
  },
};
