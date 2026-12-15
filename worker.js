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

const DEF = "صف هذه الصورة";

async function readJson(r, name) {
  const t = await r.text();
  let d = null;
  try { d = JSON.parse(t); } catch {}
  if (!r.ok) throw new Error(`${name} ${r.status}: ${d?.error?.message || t.slice(0, 200) || "رد فارغ"}`);
  if (!d) throw new Error(`${name} ${r.status}: رد غير مفهوم: ${t.slice(0, 200) || "فارغ"}`);
  return d;
}

async function claude(messages, env) {
  const msgs = messages.map(m =>
    m.image
      ? {
          role: m.role,
          content: [
            { type: "image", source: { type: "base64", media_type: m.mime || "image/jpeg", data: m.image } },
            { type: "text", text: m.content || DEF },
          ],
        }
      : { role: m.role, content: m.content }
  );
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": env.ANTHROPIC_KEY,
      "anthropic-version": "2023-06-01",
      "content-type": "application/json",
    },
    body: JSON.stringify({ model: "claude-sonnet-5-5", max_tokens: 1000, messages: msgs }),
  });
  const d = await readJson(r, "Claude");
  return d.content.map(c => c.text || "").join("");
}

async function gemini(messages, env) {
  const contents = messages.map(m => {
    const p = [];
    if (m.image) p.push({ inline_data: { mime_type: m.mime || "image/jpeg", data: m.image } });
    p.push({ text: m.content || DEF });
    return { role: m.role === "assistant" ? "model" : "user", parts: p };
  });
  const r = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
    {
      method: "POST",
      headers: { "x-goog-api-key": env.GEMINI_KEY, "content-type": "application/json" },
      
    }body: JSON.stringify({ contents, tools: [{ google_search: {} }] }),
  );
  const d = await readJson(r, "Gemini");
  const text = d.candidates?.[0]?.content?.parts?.map(p => p.text || "").join("") || "";
  if (!text) throw new Error("Gemini بلا نص: " + JSON.stringify(d).slice(0, 250));
  return text;
}

async function llama(messages, env) {
  const hasImg = messages.some(m => m.image);
  const msgs = messages.map(m =>
    m.image
      ? {
          role: m.role,
          content: [
            { type: "text", text: m.content || DEF },
            { type: "image_url", image_url: { url: `data:${m.mime || "image/jpeg"};base64,${m.image}` } },
          ],
        }
      : { role: m.role, content: m.content }
  );
  const model = hasImg ? "meta-llama/llama-4-scout-17b-16e-instruct" : "llama-3.3-70b-versatile";
  const r = await fetch("https://api.groq.com/openai/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${env.GROQ_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ model, messages: msgs, max_tokens: 1000 }),
  });
  const d = await readJson(r, "Llama");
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
