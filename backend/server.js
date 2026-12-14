import express from "express";
const app = express();
app.use(express.json({ limit: "1mb" }));

const E = process.env;
const calls = new Map();

function limited(ip) {
  const now = Date.now();
  const list = (calls.get(ip) || []).filter(t => now - t < 3600000);
  list.push(now);
  calls.set(ip, list);
  return list.length > 30;
}

async function claude(messages) {
  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": E.ANTHROPIC_KEY,
      "anthropic-version": "2023-06-01",
      "content-type": "application/json",
    },
    body: JSON.stringify({ model: "claude-sonnet-5-5", max_tokens: 1000, messages }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Claude error");
  return d.content.map(c => c.text || "").join("");
}

async function gemini(messages) {
  const contents = messages.map(m => ({
    role: m.role === "assistant" ? "model" : "user",
    parts: [{ text: m.content }],
  }));
  const r = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
    {
      method: "POST",
      headers: { "x-goog-api-key": E.GEMINI_KEY, "content-type": "application/json" },
      body: JSON.stringify({ contents }),
    }
  );
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Gemini error");
  return d.candidates?.[0]?.content?.parts?.map(p => p.text).join("") || "";
}

async function llama(messages) {
  const r = await fetch("https://api.groq.com/openai/v1/chat/completions", {
    method: "POST",
    headers: { Authorization: `Bearer ${E.GROQ_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({ model: "llama-3.3-70b-versatile", messages, max_tokens: 1000 }),
  });
  const d = await r.json();
  if (!r.ok) throw new Error(d.error?.message || "Llama error");
  return d.choices[0].message.content;
}

const providers = { claude, gemini, llama };

app.get("/", (req, res) => res.send("ok"));

app.post("/chat", async (req, res) => {
  if (req.get("x-app-token") !== E.APP_TOKEN) return res.status(401).json({ error: "unauthorized" });
  if (limited(req.ip)) return res.status(429).json({ error: "تجاوزت الحد المسموح، حاول لاحقاً" });
  const { provider, messages } = req.body;
  const fn = providers[provider];
  if (!fn || !Array.isArray(messages)) return res.status(400).json({ error: "bad request" });
  try {
    res.json({ text: await fn(messages.slice(-20)) });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.listen(process.env.PORT || 3000, () => console.log("running"));
