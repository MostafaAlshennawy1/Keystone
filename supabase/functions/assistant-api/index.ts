import { createClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function sha256Hex(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function extractBearerToken(req: Request): string | null {
  const header = req.headers.get("authorization") ?? req.headers.get("Authorization");
  if (!header) return null;
  const match = /^Bearer\s+(sp_[a-f0-9]+)$/i.exec(header.trim());
  return match ? match[1] : null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const rawToken = extractBearerToken(req);
  if (!rawToken) {
    return jsonResponse(
      { error: "Missing or invalid Bearer sp_ assistant token." },
      401,
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse({ error: "Server configuration error." }, 500);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const tokenHash = await sha256Hex(rawToken);
  const { data: tokenRow, error: tokenError } = await supabase
    .from("assistant_tokens")
    .select("id, user_id, label, revoked_at")
    .eq("token_hash", tokenHash)
    .is("revoked_at", null)
    .maybeSingle();

  if (tokenError) {
    return jsonResponse({ error: "Failed to verify token." }, 500);
  }

  if (!tokenRow) {
    return jsonResponse({ error: "Invalid or revoked assistant token." }, 401);
  }

  const url = new URL(req.url);
  const path = url.pathname.replace(/\/+$/, "");

  if (req.method === "GET" && path.endsWith("/summary")) {
    return jsonResponse({
      user_id: tokenRow.user_id,
      token_label: tokenRow.label,
      generated_at: new Date().toISOString(),
      summary: {
        status: "ok",
        tasks_total: 0,
        tasks_completed: 0,
      },
    });
  }

  if (req.method === "POST" && path.endsWith("/plan")) {
    let payload: Record<string, unknown> = {};
    try {
      const parsed = await req.json();
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        payload = parsed as Record<string, unknown>;
      }
    } catch {
      return jsonResponse({ error: "Invalid JSON body." }, 400);
    }

    const items = Array.isArray(payload.items) ? payload.items : [];
    return jsonResponse({
      user_id: tokenRow.user_id,
      accepted: true,
      items_count: items.length,
      items,
      generated_at: new Date().toISOString(),
    });
  }

  return jsonResponse({ error: "Not found." }, 404);
});
