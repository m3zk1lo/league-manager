// La Scalata · notifica: manda le notifiche sul telefono.
// Le chiavi si creano da sole al primo uso e restano nel database (i telefoni non le leggono).
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const j = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const chiavi = async () => {
      const { data, error } = await db.from("push_chiavi").select("*").eq("id", 1).single();
      if (error) throw error;
      return data;
    };
    let k = await chiavi();
    if (!k.pubblica) {
      const v = webpush.generateVAPIDKeys();
      await db.from("push_chiavi").update({ pubblica: v.publicKey, privata: v.privateKey }).eq("id", 1).is("pubblica", null);
      k = await chiavi();
    }
    const body = await req.json().catch(() => ({}));
    if (body.chiave) return j({ chiave: k.pubblica }); // la chiave pubblica serve al telefono
    if (req.headers.get("x-lm-segreto") !== k.segreto) return j({ errore: "no" }, 403);

    const { data: p } = await db.from("posta").select("manager_id,icona,titolo,testo").eq("id", body.posta).single();
    if (!p) return j({ inviate: 0 });
    const { data: subs } = await db.from("push_iscrizioni").select("*").eq("manager_id", p.manager_id);
    webpush.setVapidDetails("https://manager.ivpl.it", k.pubblica, k.privata);
    const msg = JSON.stringify({ titolo: `${p.icona} ${p.titolo}`, testo: (p.testo || "").slice(0, 160) });
    let inviate = 0;
    await Promise.all((subs || []).map(async (s) => {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, msg, { TTL: 86400, urgency: "high" });
        inviate++;
      } catch (e) {
        const c = (e as { statusCode?: number }).statusCode;
        if (c === 404 || c === 410) await db.from("push_iscrizioni").delete().eq("endpoint", s.endpoint);
        else console.error("notifica", c, String(e));
      }
    }));
    return j({ inviate });
  } catch (e) {
    console.error(e);
    return j({ errore: "errore" }, 500);
  }
});
