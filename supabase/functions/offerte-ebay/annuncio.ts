// Dalla risposta di eBay ai soli campi che l'app mostra (§37.1). Tutto il
// resto dell'annuncio si ferma qui.

export interface Annuncio {
  id: string;
  link: string;
  titolo: string;
  prezzo: number;
  valuta: string;
  /** `null` se ignota: è diverso da zero, che è una spedizione gratuita. */
  spedizione: number | null;
  valuta_spedizione: string | null;
  immagine: string | null;
  venditore: string | null;
  /** ISO 3166-1 alpha-2. */
  paese: string | null;
  condizione: string | null;
  /** `null` se eBay non indica la condizione. */
  nuovo: boolean | null;
}

export type Ricontrollo =
  | { stato: "disponibile"; annuncio: Annuncio }
  | { stato: "esaurito"; annuncio: Annuncio | null }
  | { stato: "finito" };

// deno-lint-ignore no-explicit-any
type Json = any;

const testo = (v: unknown) => typeof v === "string" && v !== "" ? v : null;
const https = (v: unknown) =>
  typeof v === "string" && v.startsWith("https://") ? v : null;

function denaro(v: Json): { importo: number; valuta: string } | null {
  const importo = Number.parseFloat(v?.value);
  const valuta = testo(v?.currency);
  return Number.isFinite(importo) && valuta ? { importo, valuta } : null;
}

/** La consegna meno cara. Il ritiro a mano non è una spedizione. */
function spedizione(opzioni: Json) {
  const costi = (Array.isArray(opzioni) ? opzioni : [])
    .filter((o) =>
      !/pick.?up|ritiro/i.test(`${o?.type} ${o?.shippingServiceCode}`)
    )
    .map((o) => denaro(o?.shippingCost))
    .filter((c) => c !== null);
  // Valute miste: si confrontano solo quelle uguali alla prima.
  return costi
    .filter((c) => c.valuta === costi[0].valuta)
    .sort((a, b) => a.importo - b.importo)[0] ?? null;
}

/** `null` se manca un campo senza cui l'annuncio non si può mostrare. */
export function annuncio(json: Json): Annuncio | null {
  const id = testo(json?.itemId);
  const link = https(json?.itemWebUrl);
  const titolo = testo(json?.title);
  const prezzo = denaro(json?.price);
  if (!id || !link || !titolo || !prezzo) return null;

  const consegna = spedizione(json.shippingOptions);
  const condizione = Number.parseInt(json.conditionId);
  return {
    id,
    link,
    titolo,
    prezzo: prezzo.importo,
    valuta: prezzo.valuta,
    spedizione: consegna?.importo ?? null,
    valuta_spedizione: consegna?.valuta ?? null,
    immagine: https(json.image?.imageUrl),
    venditore: testo(json.seller?.username),
    paese: testo(json.itemLocation?.country),
    condizione: testo(json.condition),
    // 1000-1999: nuovo, nuovo altro, nuovo con difetti.
    nuovo: Number.isNaN(condizione) ? null : condizione < 2000,
  };
}

/** `false` per le aste pure: l'offerta corrente non è un prezzo d'acquisto. */
function aPrezzoFisso(json: Json): boolean {
  const opzioni = json?.buyingOptions;
  return !Array.isArray(opzioni) || opzioni.includes("FIXED_PRICE");
}

export function annunci(json: Json): Annuncio[] {
  return (Array.isArray(json?.itemSummaries) ? json.itemSummaries : [])
    .filter(aPrezzoFisso)
    .map(annuncio)
    .filter((a: Annuncio | null) => a !== null);
}

/**
 * `null` se la risposta non si capisce. La data di fine viene prima della
 * disponibilità: eBay dà ancora `IN_STOCK` ad annunci appena finiti.
 */
export function ricontrollo(json: Json, adesso: Date): Ricontrollo | null {
  if (Date.parse(json?.itemEndDate) <= adesso.getTime()) {
    return { stato: "finito" };
  }
  const letto = annuncio(json);
  const esaurito = json?.estimatedAvailabilities?.[0]
    ?.estimatedAvailabilityStatus === "OUT_OF_STOCK";
  // Dopo la prima offerta un'asta può perdere il "Compralo subito": al
  // prezzo salvato non si compra più, ma l'annuncio non è finito.
  if (testo(json?.itemId) && (esaurito || !aPrezzoFisso(json))) {
    return { stato: "esaurito", annuncio: esaurito ? letto : null };
  }
  return letto && { stato: "disponibile", annuncio: letto };
}
