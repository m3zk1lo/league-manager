// La Scalata · stripe-webhook: Stripe avvisa qui quando un pagamento è andato a buon fine.
// Solo qui si accreditano Talenti e Pass (funzione lm_accredita, chiamabile solo dal server).
// Segreti in Supabase: STRIPE_SECRET_KEY e STRIPE_WEBHOOK_SECRET. Da creare con «Verify JWT» SPENTO.
import Stripe from "npm:stripe@17.7.0";
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { httpClient: Stripe.createFetchHttpClient() });
const cripto = Stripe.createSubtleCryptoProvider();

Deno.serve(async (req) => {
  const firma = req.headers.get("stripe-signature") ?? "";
  const corpo = await req.text();
  let ev: Stripe.Event;
  try {
    ev = await stripe.webhooks.constructEventAsync(corpo, firma, Deno.env.get("STRIPE_WEBHOOK_SECRET")!, undefined, cripto);
  } catch (_e) {
    return new Response("firma non valida", { status: 400 });
  }
  if (ev.type === "checkout.session.completed" || ev.type === "checkout.session.async_payment_succeeded") {
    const s = ev.data.object as Stripe.Checkout.Session;
    if (s.payment_status !== "paid") return new Response("in attesa");
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { error } = await sb.rpc("lm_accredita", {
      p_sessione: s.id, p_manager: s.metadata?.manager, p_prodotto: s.metadata?.prodotto, p_cent: s.amount_total,
    });
    if (error) return new Response(error.message, { status: 500 });
  }
  return new Response("ok");
});
