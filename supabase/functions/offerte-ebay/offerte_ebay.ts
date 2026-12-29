// eBay come Fonte di Offerte (§37.1, ADR-0009): custodisce la chiave e
// risponde, senza account, a "cerca" e "ricontrolla".
//
// Nei log finiscono solo codici: mai il testo cercato, l'indirizzo IP o il
// messaggio di un errore di rete, che contiene l'indirizzo chiamato (§37.8).

import { annunci, Annuncio, Ricontrollo, ricontrollo } from "./annuncio.ts";

export type Prenotazione =
  | { esito: "ok"; token: string | null }
  | { esito: "limite_ip"; riprova_tra: number }
  | { esito: "quota_esaurita"; riprende_alle: string };

export interface Dipendenze {
  /** `attivo`, `spento` o `chiuso`; ogni altro valore vale `spento`. */
  interruttore: string;
  clientId: string;
  clientSecret: string;
  /** `https://api.ebay.com`, salvo nelle prove. */
  ebay: string;
  fetch: typeof fetch;
  adesso(): Date;
  prenota(ip: string, ricontrollo: boolean): Promise<Prenotazione>;
  salvaToken(token: string, scadeIl: Date): Promise<void>;
  segnaEsaurita(fino: Date): Promise<void>;
  log(messaggio: string): void;
}

export type Errore =
  | { errore: "richiesta_non_valida" }
  | { errore: "limite_ip"; riprova_tra: number }
  | { errore: "quota_esaurita"; riprende_alle: string }
  | { errore: "errore_ebay" }
  | { errore: "ebay_spento" }
  | { errore: "fonte_chiusa" };

export type Corpo = { annunci: Annuncio[] } | Ricontrollo | Errore;

export interface Risposta {
  status: number;
  corpo: Corpo;
}

type Operazione =
  | { tipo: "cerca"; parametro: "q" | "gtin"; valore: string }
  | { tipo: "ricontrolla"; id: string };

/** eBay rifiuta un `q` più lungo. */
const massimoTesto = 100;
/** Sotto i 15 secondi che l'app concede a una fonte (§37.6). */
const attesaMassima = 12_000;

const fonteEsterna = { status: 502, corpo: { errore: "errore_ebay" } } as const;

function leggi(corpo: unknown): Operazione | null {
  if (typeof corpo !== "object" || corpo === null) return null;
  const { operazione, testo, isbn, id } = corpo as Record<string, unknown>;
  if (operazione === "ricontrolla") {
    return typeof id === "string" && /^v1\|\d{1,20}\|\d{1,20}$/.test(id)
      ? { tipo: "ricontrolla", id }
      : null;
  }
  if (operazione !== "cerca") return null;
  if (isbn !== undefined) {
    return typeof isbn === "string" && /^97[89]\d{10}$/.test(isbn)
      ? { tipo: "cerca", parametro: "gtin", valore: isbn }
      : null;
  }
  if (typeof testo !== "string") return null;
  // Per eBay parentesi, virgole, virgolette e asterischi sono operatori.
  const valore = testo.replace(/[(),"*\s]+/g, " ").trim()
    .slice(0, massimoTesto).trim();
  return valore ? { tipo: "cerca", parametro: "q", valore } : null;
}

function indirizzo(ebay: string, operazione: Operazione): string {
  if (operazione.tipo === "ricontrolla") {
    return `${ebay}/buy/browse/v1/item/${encodeURIComponent(operazione.id)}`;
  }
  const parametri = new URLSearchParams({
    [operazione.parametro]: operazione.valore,
    category_ids: "63",
    limit: "50",
    filter: "buyingOptions:{FIXED_PRICE},deliveryCountry:IT",
  });
  return `${ebay}/buy/browse/v1/item_summary/search?${parametri}`;
}

async function nuovoToken(
  deps: Dipendenze,
  signal: AbortSignal,
): Promise<string | null> {
  const risposta = await deps.fetch(`${deps.ebay}/identity/v1/oauth2/token`, {
    method: "POST",
    headers: {
      "Authorization": `Basic ${btoa(`${deps.clientId}:${deps.clientSecret}`)}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: new URLSearchParams({
      grant_type: "client_credentials",
      scope: "https://api.ebay.com/oauth/api_scope",
    }),
    signal,
  });
  const json = await risposta.json().catch(() => null);
  if (!risposta.ok || typeof json?.access_token !== "string") {
    deps.log(`token rifiutato: ${risposta.status}`);
    return null;
  }
  const durata = Number(json.expires_in) || 0;
  await deps.salvaToken(
    json.access_token,
    new Date(deps.adesso().getTime() + durata * 1000),
  );
  return json.access_token;
}

/**
 * Quando torna la quota, se è davvero finita. Un 429 da solo non basta:
 * eBay lo dà anche con chiamate ancora disponibili.
 */
async function quotaEsauritaFino(
  deps: Dipendenze,
  token: string,
  signal: AbortSignal,
): Promise<Date | null> {
  const risposta = await deps.fetch(
    `${deps.ebay}/developer/analytics/v1_beta/rate_limit/?api_name=browse&api_context=buy`,
    { headers: { "Authorization": `Bearer ${token}` }, signal },
  );
  const json = await risposta.json().catch(() => null);
  // deno-lint-ignore no-explicit-any
  const risorse: any[] = (json?.rateLimits ?? [])
    // deno-lint-ignore no-explicit-any
    .flatMap((l: any) => l?.resources ?? []);
  // `getItems` ha una quota a parte, che non usiamo.
  const quote = risorse.filter((r) => r?.name === "buy.browse")
    .flatMap((r) => r?.rates ?? []);
  for (const quota of quote) {
    const reset = new Date(quota?.reset);
    if (quota?.remaining === 0 && reset > deps.adesso()) return reset;
  }
  return null;
}

async function interroga(
  deps: Dipendenze,
  operazione: Operazione,
  tokenSalvato: string | null,
  signal: AbortSignal,
): Promise<Risposta> {
  let token = tokenSalvato ?? await nuovoToken(deps, signal);
  if (!token) return fonteEsterna;

  const chiama = () =>
    deps.fetch(indirizzo(deps.ebay, operazione), {
      headers: {
        "Authorization": `Bearer ${token}`,
        "X-EBAY-C-MARKETPLACE-ID": "EBAY_IT",
        "Accept-Language": "it-IT",
      },
      signal,
    });

  let risposta = await chiama();
  if (risposta.status === 401 && tokenSalvato) {
    await risposta.body?.cancel();
    token = await nuovoToken(deps, signal);
    if (!token) return fonteEsterna;
    risposta = await chiama();
  }
  const json = await risposta.json().catch(() => null);

  if (risposta.ok && json) {
    if (operazione.tipo === "cerca") {
      return { status: 200, corpo: { annunci: annunci(json) } };
    }
    const esito = ricontrollo(json, deps.adesso());
    if (esito) return { status: 200, corpo: esito };
    deps.log("annuncio in un formato inatteso");
    return fonteEsterna;
  }

  const codice = Number(json?.errors?.[0]?.errorId) || 0;
  // L'app ricontrolla solo ID già visti in una ricerca, quindi "non trovato"
  // vuol dire rimosso. Un 404 senza quel codice può essere un guasto.
  if (
    operazione.tipo === "ricontrolla" && risposta.status === 404 &&
    codice === 11001
  ) {
    return { status: 200, corpo: { stato: "finito" } };
  }
  deps.log(`${operazione.tipo}: eBay ${risposta.status}, errore ${codice}`);

  if (risposta.status === 429) {
    const fino = await quotaEsauritaFino(deps, token, signal);
    if (fino) {
      await deps.segnaEsaurita(fino);
      return {
        status: 429,
        corpo: { errore: "quota_esaurita", riprende_alle: fino.toISOString() },
      };
    }
  }
  return fonteEsterna;
}

export async function offerteEbay(
  deps: Dipendenze,
  richiesta: { ip: string; corpo: unknown },
): Promise<Risposta> {
  // Prima di tutto il resto: "fonte chiusa" fa eliminare le preferite eBay,
  // e deve arrivare anche a richieste che non sapremmo leggere.
  if (deps.interruttore === "chiuso") {
    return { status: 410, corpo: { errore: "fonte_chiusa" } };
  }
  if (deps.interruttore !== "attivo") {
    return { status: 503, corpo: { errore: "ebay_spento" } };
  }

  const operazione = leggi(richiesta.corpo);
  if (!operazione) {
    return { status: 400, corpo: { errore: "richiesta_non_valida" } };
  }

  const prenotazione = await deps.prenota(
    richiesta.ip,
    operazione.tipo === "ricontrolla",
  );
  if (prenotazione.esito !== "ok") {
    const { esito, ...dettagli } = prenotazione;
    return { status: 429, corpo: { errore: esito, ...dettagli } as Errore };
  }

  try {
    return await interroga(
      deps,
      operazione,
      prenotazione.token,
      AbortSignal.timeout(attesaMassima),
    );
  } catch (e) {
    deps.log(
      `${operazione.tipo}: ${e instanceof Error ? e.name : "errore ignoto"}`,
    );
    return fonteEsterna;
  }
}

/**
 * L'indirizzo a cui applicare il limite. `cf-connecting-ip` lo scrive
 * Cloudflare, davanti a Supabase; `x-forwarded-for` può scriverlo chiunque.
 * Di un IPv6 conta la rete /64, che di solito è di una sola persona.
 */
export function indirizzoIp(headers: Headers): string {
  const ip = (headers.get("cf-connecting-ip") ??
    headers.get("x-forwarded-for")?.split(",")[0] ?? "").trim().toLowerCase();
  if (!ip.includes(":")) return ip || "ignoto";
  const v4 = ip.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/);
  if (v4) return v4[1];
  const [testa, coda] = ip.split("::");
  const gruppi = testa ? testa.split(":") : [];
  if (coda !== undefined) {
    const finali = coda ? coda.split(":") : [];
    while (gruppi.length + finali.length < 8) gruppi.push("0");
    gruppi.push(...finali);
  }
  return gruppi.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, "")).join(":");
}
