// Edge Function `ebay-cancellazione-account` (#277): vedi `notifiche.ts`.
//
//   GET ?challenge_code=<codice> → 200 {"challengeResponse": "<sha256>"}
//   POST <notifica>              → 204
//
// Secret richiesto: EBAY_NOTIFICHE_TOKEN. SUPABASE_URL è fornito dalla
// piattaforma.

import { notificheEbay } from "./notifiche.ts";

const configurazione = {
  token: Deno.env.get("EBAY_NOTIFICHE_TOKEN") ?? "",
  indirizzo: `${
    Deno.env.get("SUPABASE_URL")
  }/functions/v1/ebay-cancellazione-account`,
};

Deno.serve((req) => notificheEbay(configurazione, req));
