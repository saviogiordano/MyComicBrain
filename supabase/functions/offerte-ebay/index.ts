// Edge Function `offerte-ebay` (#264): vedi `offerte_ebay.ts`.
//
// POST senza account, sempre con il testo nel corpo:
//   {"operazione": "cerca", "testo": "Dylan Dog 100"}
//   {"operazione": "cerca", "isbn": "9788800000000"}
//     → 200 {"annunci": [...]}
//   {"operazione": "ricontrolla", "id": "v1|123|0"}
//     → 200 {"stato": "disponibile" | "esaurito" | "finito", "annuncio"?}
// Errori, `{"errore": "<codice>"}`:
//   400 richiesta_non_valida
//   410 fonte_chiusa            contratto finito: l'app elimina le preferite
//   429 limite_ip               con `riprova_tra` in secondi
//   429 quota_esaurita          con `riprende_alle`
//   502 errore_ebay
//   503 ebay_spento             temporaneo: non si elimina nulla
//   500 sconosciuto
//
// Secret richiesti (`supabase secrets set`): EBAY_CLIENT_ID,
// EBAY_CLIENT_SECRET, EBAY_INTERRUTTORE (`attivo`, `spento`, `chiuso`; se
// manca vale `spento`). SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY sono forniti
// dalla piattaforma. EBAY_URL serve solo alle prove con un eBay simulato.

import { createClient } from "npm:@supabase/supabase-js@2.57.4";
import {
  Dipendenze,
  indirizzoIp,
  offerteEbay,
  Prenotazione,
} from "./offerte_ebay.ts";

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { autoRefreshToken: false, persistSession: false } },
);

async function rpc(nome: string, parametri: Record<string, unknown>) {
  const { data, error } = await admin.rpc(nome, parametri);
  // Solo il codice: il resto potrebbe ripetere i parametri, IP compreso.
  if (error) throw new Error(`${nome}: ${error.code}`);
  return data;
}

const dipendenze: Dipendenze = {
  interruttore: Deno.env.get("EBAY_INTERRUTTORE") ?? "spento",
  clientId: Deno.env.get("EBAY_CLIENT_ID") ?? "",
  clientSecret: Deno.env.get("EBAY_CLIENT_SECRET") ?? "",
  ebay: Deno.env.get("EBAY_URL") ?? "https://api.ebay.com",
  fetch,
  adesso: () => new Date(),
  prenota: (ip, ricontrollo) =>
    rpc("ebay_prenota", { p_ip: ip, p_ricontrollo: ricontrollo }) as Promise<
      Prenotazione
    >,
  salvaToken: (token, scadeIl) =>
    rpc("ebay_salva_token", {
      p_token: token,
      p_scade_il: scadeIl.toISOString(),
    }),
  segnaEsaurita: (fino) =>
    rpc("ebay_segna_esaurita", { p_fino: fino.toISOString() }),
  log: (messaggio) => console.error(messaggio),
};

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, { status: 405 });
  const corpo = await req.json().catch(() => null);
  try {
    const risposta = await offerteEbay(dipendenze, {
      ip: indirizzoIp(req.headers),
      corpo,
    });
    return Response.json(risposta.corpo, { status: risposta.status });
  } catch (e) {
    console.error(e instanceof Error ? e.message : "errore ignoto");
    return Response.json({ errore: "sconosciuto" }, { status: 500 });
  }
});
