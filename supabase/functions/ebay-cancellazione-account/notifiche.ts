// Notifiche eBay di cancellazione account (§37.8, #277). Non conserviamo dati
// degli utenti eBay (ADR-0010), quindi non c'è nulla da cancellare: si
// risponde alla verifica dell'indirizzo e si confermano le notifiche.
//
// Il corpo di una notifica contiene nome utente e ID: non si legge, così non
// può finire nei log. Per lo stesso motivo non se ne controlla la firma: una
// notifica falsa non avrebbe alcun effetto.

export interface Configurazione {
  /** Il "Verification token" scritto nel portale eBay. */
  token: string;
  /** L'indirizzo di questa funzione, identico a quello nel portale eBay. */
  indirizzo: string;
}

/** eBay accetta solo token di questa forma. */
const tokenValido = /^[A-Za-z0-9_-]{32,80}$/;

export async function notificheEbay(
  { token, indirizzo }: Configurazione,
  req: Request,
): Promise<Response> {
  if (req.method === "POST") {
    await req.body?.cancel();
    return new Response(null, { status: 204 });
  }
  if (req.method !== "GET") return new Response(null, { status: 405 });

  const codice = new URL(req.url).searchParams.get("challenge_code");
  if (!codice) return new Response(null, { status: 400 });
  if (!tokenValido.test(token)) {
    console.error("EBAY_NOTIFICHE_TOKEN manca o non è valido");
    return new Response(null, { status: 500 });
  }
  const impronta = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(codice + token + indirizzo),
  );
  return Response.json({
    challengeResponse: Array.from(
      new Uint8Array(impronta),
      (b) => b.toString(16).padStart(2, "0"),
    ).join(""),
  });
}
