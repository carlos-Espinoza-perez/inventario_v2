// Proxy autenticado hacia la API de OpenAI.
//
// La OPENAI_API_KEY vive como secreto del servidor (supabase secrets set) y
// nunca viaja en el APK. Supabase valida el JWT antes de invocar esta función
// (verify_jwt habilitado por defecto) y aquí además:
//   - confirma que el usuario existe y está activo en una empresa;
//   - solo deja pasar los campos y modelos esperados (no es un proxy abierto);
//   - acota tokens, tamaño y cantidad de mensajes;
//   - limita las peticiones por usuario y por día (consume_ai_quota).
//
// Secretos / variables opcionales:
//   OPENAI_API_KEY             (obligatorio)
//   OPENAI_ALLOWED_MODELS      lista separada por comas. Default: gpt-4o-mini
//   OPENAI_MAX_TOKENS_CAP      tope de tokens de salida. Default: 2048
//   AI_DAILY_REQUEST_LIMIT     peticiones por usuario y día. Default: 300
//
// Requiere la migración 20261209000001_ai_quota.sql (función consume_ai_quota).

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.8";

const OPENAI_URL = "https://api.openai.com/v1/chat/completions";
const MAX_BODY_BYTES = 256 * 1024;
const MAX_MESSAGES = 80;
const MAX_TOOLS = 64;

// Solo estos campos llegan a OpenAI; cualquier otro se descarta.
const ALLOWED_FIELDS = [
  "model",
  "messages",
  "tools",
  "tool_choice",
  "temperature",
  "max_tokens",
  "max_completion_tokens",
  "stream",
] as const;

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function intEnv(name: string, fallback: number): number {
  const n = Number.parseInt(Deno.env.get(name) ?? "", 10);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Método no permitido" }, 405);

  const apiKey = Deno.env.get("OPENAI_API_KEY");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!apiKey || !supabaseUrl || !anonKey || !serviceKey) {
    return json({ error: "Servicio no configurado" }, 500);
  }

  // 1) Usuario autenticado y activo.
  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "No autorizado" }, 401);

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: { user }, error: userError } = await userClient.auth.getUser();
  if (userError || !user) return json({ error: "No autorizado" }, 401);

  const admin = createClient(supabaseUrl, serviceKey);
  const { data: perfil } = await admin
    .from("usuario")
    .select("id, estado, empresa_id")
    .eq("id", user.id)
    .maybeSingle();
  if (!perfil || perfil.estado !== true) {
    return json({ error: "Usuario inactivo" }, 403);
  }

  // 2) Cuerpo acotado y saneado.
  const raw = await req.text();
  if (raw.length > MAX_BODY_BYTES) return json({ error: "Petición muy grande" }, 413);

  let incoming: Record<string, unknown>;
  try {
    incoming = JSON.parse(raw);
  } catch {
    return json({ error: "JSON inválido" }, 400);
  }

  const allowedModels = (Deno.env.get("OPENAI_ALLOWED_MODELS") ?? "gpt-4o-mini")
    .split(",").map((m) => m.trim()).filter(Boolean);
  const model = typeof incoming.model === "string" ? incoming.model : "";
  if (!allowedModels.includes(model)) {
    return json({ error: "Modelo no permitido" }, 400);
  }

  const messages = incoming.messages;
  if (!Array.isArray(messages) || messages.length === 0 || messages.length > MAX_MESSAGES) {
    return json({ error: "Mensajes inválidos" }, 400);
  }
  if (incoming.tools !== undefined &&
      (!Array.isArray(incoming.tools) || incoming.tools.length > MAX_TOOLS)) {
    return json({ error: "Herramientas inválidas" }, 400);
  }

  const body: Record<string, unknown> = {};
  for (const key of ALLOWED_FIELDS) {
    if (incoming[key] !== undefined) body[key] = incoming[key];
  }

  const cap = intEnv("OPENAI_MAX_TOKENS_CAP", 2048);
  for (const key of ["max_tokens", "max_completion_tokens"]) {
    const v = body[key];
    if (v !== undefined) {
      body[key] = typeof v === "number" && v > 0 ? Math.min(Math.floor(v), cap) : cap;
    }
  }
  if (body.max_tokens === undefined && body.max_completion_tokens === undefined) {
    body.max_tokens = cap;
  }

  // 3) Cuota diaria por usuario.
  const limit = intEnv("AI_DAILY_REQUEST_LIMIT", 300);
  const { data: allowed, error: quotaError } = await admin.rpc("consume_ai_quota", {
    p_user_id: user.id,
    p_daily_limit: limit,
  });
  if (quotaError) {
    console.error("consume_ai_quota falló:", quotaError.message);
    return json({ error: "No se pudo verificar el límite de uso" }, 500);
  }
  if (allowed !== true) {
    return json({ error: "Alcanzaste el límite diario del asistente. Vuelve mañana." }, 429);
  }

  // 4) Reenvío con la key del servidor (incluye el stream SSE).
  const upstream = await fetch(OPENAI_URL, {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  return new Response(upstream.body, {
    status: upstream.status,
    headers: {
      "Content-Type": upstream.headers.get("Content-Type") ?? "application/json",
    },
  });
});
