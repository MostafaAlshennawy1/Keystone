// Optional CORS proxy so Keystone Web can query the public Codeforces API.
// Deploy with: supabase functions deploy codeforces-proxy --no-verify-jwt

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
};

const ALLOWED_ENDPOINTS = new Set(['user.status', 'contest.list']);

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const url = new URL(req.url);
    const endpoint = url.searchParams.get('endpoint') ?? '';
    if (!ALLOWED_ENDPOINTS.has(endpoint)) {
      return new Response(
        JSON.stringify({ status: 'FAILED', comment: 'Unsupported endpoint' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const upstream = new URL(`https://codeforces.com/api/${endpoint}`);
    for (const [key, value] of url.searchParams.entries()) {
      if (key === 'endpoint') continue;
      upstream.searchParams.set(key, value);
    }

    const resp = await fetch(upstream.toString(), {
      headers: { 'User-Agent': 'Keystone-Focus/2.0' },
    });
    const body = await resp.text();

    return new Response(body, {
      status: resp.status,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ status: 'FAILED', comment: String(err) }),
      { status: 502, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  }
});
