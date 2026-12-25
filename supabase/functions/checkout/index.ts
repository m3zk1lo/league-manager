// La Scalata · checkout: crea il pagamento su Stripe per il manager che ha fatto l'accesso.
// La chiave segreta di Stripe NON è qui: sta nei segreti di Supabase (STRIPE_SECRET_KEY).
import Stripe from "npm:stripe@17.7.0";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const j = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const GIOCO = "https://manager.ivpl.it/gioco/";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    });
    const { data: { user } } = await sb.auth.getUser();
    if (!user) return j({ error: "Accedi di nuovo" }, 401);
    const { prodotto } = await req.json();
    const { data: info, error } = await sb.rpc("lm_prepara_acquisto", { p_prodotto: prodotto });
    if (error) return j({ error: error.message }, 400);
    const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { httpClient: Stripe.createFetchHttpClient() });
    const s = await stripe.checkout.sessions.create({
      mode: "payment",
      locale: "it",
      line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: info.cent, product_data: { name: info.nome, description: info.descr } } }],
      client_reference_id: user.id,
      metadata: { manager: user.id, prodotto },
      payment_intent_data: { metadata: { manager: user.id, prodotto } },
      custom_text: { submit: { message: "Contenuto digitale consegnato subito dopo il pagamento: confermando accetti la consegna immediata e rinunci al diritto di recesso." } },
      success_url: GIOCO + "?pagato=1",
      cancel_url: GIOCO + "?pagato=0",
    });
    return j({ url: s.url });
  } catch (e) {
    return j({ error: String((e as Error).message ?? e) }, 500);
  }
});
