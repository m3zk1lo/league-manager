// La Scalata · importa: per ora solo la PROVA del collegamento con API-Football. Solo admin.
// La chiave NON è qui: sta nei segreti di Supabase (API_FOOTBALL_KEY).
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const j = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

async function api(path: string) {
  const r = await fetch("https://v3.football.api-sports.io" + path, {
    headers: { "x-apisports-key": Deno.env.get("API_FOOTBALL_KEY") ?? "" },
  });
  const d = await r.json();
  const errori = d.errors && Object.keys(d.errors).length ? Object.values(d.errors).join(" · ") : "";
  return { d, errori };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    });
    const { data: stato } = await sb.rpc("lm_stato_gioco");
    if (!stato?.admin) return j({ error: "Solo l'admin" }, 403);
    if (!Deno.env.get("API_FOOTBALL_KEY")) return j({ error: "Manca il segreto API_FOOTBALL_KEY" }, 500);

    const s = await api("/status");
    if (s.errori) return j({ error: s.errori }, 400);
    // prova con la Serie A della stagione 2026: dice se il piano la permette
    const t = await api("/teams?league=135&season=2026");
    return j({
      piano: s.d.response?.subscription?.plan ?? "?",
      scade: s.d.response?.subscription?.end ?? null,
      usate: s.d.response?.requests?.current ?? 0,
      limite: s.d.response?.requests?.limit_day ?? 0,
      squadre: t.d.results ?? 0,
      errore_stagione: t.errori,
    });
  } catch (e) {
    return j({ error: String((e as Error).message ?? e) }, 500);
  }
});
