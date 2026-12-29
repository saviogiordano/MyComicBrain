import { assertEquals, assertFalse } from "jsr:@std/assert@1.0.14";
import {
  Dipendenze,
  indirizzoIp,
  offerteEbay,
  Prenotazione,
} from "./offerte_ebay.ts";

const ora = new Date("2026-12-30T12:00:00Z");
const cercato = "Fumetto Segreto 7";

/** Un annuncio inventato, con anche campi che l'app non mostra. */
function voce(altro: Record<string, unknown> = {}) {
  return {
    itemId: "v1|111|0",
    itemWebUrl: "https://www.ebay.it/itm/111?hash=abc",
    title: "Fumetto di prova 7",
    price: { value: "6.50", currency: "EUR", convertedFromValue: "7" },
    shippingOptions: [
      {
        shippingCostType: "FIXED",
        shippingCost: { value: "4.00", currency: "EUR" },
      },
      {
        shippingCostType: "FIXED",
        shippingCost: { value: "2.90", currency: "EUR" },
      },
    ],
    image: { imageUrl: "https://i.ebayimg.com/x.jpg" },
    seller: { username: "venditore", feedbackScore: 10 },
    itemLocation: { country: "IT", postalCode: "001**" },
    condition: "Usato",
    conditionId: "3000",
    buyingOptions: ["FIXED_PRICE"],
    description: "da non restituire",
    ...altro,
  };
}

const letto = {
  id: "v1|111|0",
  link: "https://www.ebay.it/itm/111?hash=abc",
  titolo: "Fumetto di prova 7",
  prezzo: 6.5,
  valuta: "EUR",
  spedizione: 2.9,
  valuta_spedizione: "EUR",
  immagine: "https://i.ebayimg.com/x.jpg",
  venditore: "venditore",
  paese: "IT",
  condizione: "Usato",
  nuovo: false,
};

type Finta = Response | Error;
const json = (corpo: unknown, status = 200) => Response.json(corpo, { status });
const errore = (status: number, errorId: number) =>
  json({ errors: [{ errorId, message: cercato }] }, status);
const token = () => json({ access_token: "nuovo", expires_in: 7200 });
const quota = (remaining: number) =>
  json({
    rateLimits: [{
      resources: [
        {
          name: "buy.browse.item.bulk",
          rates: [{ remaining: 0, reset: "2026-12-31T08:00:00.000Z" }],
        },
        {
          name: "buy.browse",
          rates: [{ remaining, reset: "2026-12-31T08:00:00.000Z" }],
        },
      ],
    }],
  });

/** eBay e database in memoria: le risposte escono nell'ordine dato. */
function finto(risposte: Finta[], altro: {
  prenotazione?: Prenotazione;
  interruttore?: string;
} = {}) {
  const chiamate: { url: URL; headers: Headers }[] = [];
  const prenotati: unknown[] = [];
  const salvati: unknown[] = [];
  const log: string[] = [];
  const deps: Dipendenze = {
    interruttore: altro.interruttore ?? "attivo",
    clientId: "id",
    clientSecret: "segreto",
    ebay: "https://ebay.finto",
    fetch: (url, init) => {
      chiamate.push({
        url: new URL(String(url)),
        headers: new Headers(init?.headers),
      });
      const r = risposte.shift();
      if (!r) throw new Error("chiamata non prevista");
      return r instanceof Error ? Promise.reject(r) : Promise.resolve(r);
    },
    adesso: () => ora,
    prenota: (ip, ricontrollo) => {
      prenotati.push([ip, ricontrollo]);
      return Promise.resolve(
        altro.prenotazione ?? { esito: "ok", token: "salvato" },
      );
    },
    salvaToken: (t, scade) => {
      salvati.push([t, scade.toISOString()]);
      return Promise.resolve();
    },
    segnaEsaurita: (fino) => {
      salvati.push(["esaurita", fino.toISOString()]);
      return Promise.resolve();
    },
    log: (m) => log.push(m),
  };
  const chiedi = (corpo: unknown) =>
    offerteEbay(deps, { ip: "1.2.3.4", corpo });
  return { chiedi, chiamate, prenotati, salvati, log };
}

const cerca = { operazione: "cerca", testo: cercato };
const ricontrolla = { operazione: "ricontrolla", id: "v1|111|0" };

Deno.test("cerca: eBay Italia, categoria fumetti, 50 risultati, solo i campi mostrati", async () => {
  const f = finto([json({ itemSummaries: [voce()], total: 1 })]);

  assertEquals(await f.chiedi(cerca), {
    status: 200,
    corpo: { annunci: [letto] },
  });
  const { url, headers } = f.chiamate[0];
  assertEquals(url.pathname, "/buy/browse/v1/item_summary/search");
  assertEquals(Object.fromEntries(url.searchParams), {
    q: cercato,
    category_ids: "63",
    limit: "50",
    filter: "buyingOptions:{FIXED_PRICE},deliveryCountry:IT",
  });
  assertEquals(headers.get("X-EBAY-C-MARKETPLACE-ID"), "EBAY_IT");
  assertEquals(headers.get("Authorization"), "Bearer salvato");
  assertEquals(f.prenotati, [["1.2.3.4", false]]);
});

Deno.test("cerca per ISBN", async () => {
  const f = finto([json({ total: 0 })]);

  assertEquals(
    await f.chiedi({ operazione: "cerca", isbn: "9788800000000" }),
    { status: 200, corpo: { annunci: [] } },
  );
  assertEquals(f.chiamate[0].url.searchParams.get("gtin"), "9788800000000");
  assertFalse(f.chiamate[0].url.searchParams.has("q"));
});

Deno.test("il testo perde gli operatori di eBay e si ferma a 100 caratteri", async () => {
  const f = finto([json({}), json({})]);

  await f.chiedi({ operazione: "cerca", testo: ' Serie (nuova),  "7"* ' });
  await f.chiedi({ operazione: "cerca", testo: "a".repeat(300) });

  assertEquals(f.chiamate[0].url.searchParams.get("q"), "Serie nuova 7");
  assertEquals(f.chiamate[1].url.searchParams.get("q")!.length, 100);
});

Deno.test("scarta le aste pure e gli annunci senza prezzo", async () => {
  const f = finto([json({
    itemSummaries: [
      voce({ buyingOptions: ["AUCTION"] }),
      voce({ price: undefined }),
      voce({ itemId: "v1|2|0", buyingOptions: ["AUCTION", "FIXED_PRICE"] }),
    ],
  })]);

  const { corpo } = await f.chiedi(cerca);
  assertEquals("annunci" in corpo && corpo.annunci.map((a) => a.id), [
    "v1|2|0",
  ]);
});

Deno.test("spedizione: gratuita, ignota e ritiro a mano sono casi diversi", async () => {
  const costo = (value: string) => ({
    shippingCost: { value, currency: "EUR" },
  });
  const f = finto([json({
    itemSummaries: [
      voce({ shippingOptions: [costo("0.00")] }),
      voce({ shippingOptions: undefined }),
      voce({ shippingOptions: [{ shippingCostType: "CALCULATED" }] }),
      voce({
        shippingOptions: [
          { ...costo("0.00"), type: "Local Pickup" },
          costo("5.00"),
        ],
      }),
    ],
  })]);

  const { corpo } = await f.chiedi(cerca);
  assertEquals("annunci" in corpo && corpo.annunci.map((a) => a.spedizione), [
    0,
    null,
    null,
    5,
  ]);
});

Deno.test("richieste non valide: rifiutate senza consumare nulla", async () => {
  const f = finto([]);
  for (
    const corpo of [
      null,
      "x",
      {},
      { operazione: "altro" },
      { operazione: "cerca" },
      { operazione: "cerca", testo: " () " },
      { operazione: "cerca", isbn: "9771234567890" },
      { operazione: "ricontrolla", id: "../../sell/account" },
    ]
  ) {
    assertEquals(await f.chiedi(corpo), {
      status: 400,
      corpo: { errore: "richiesta_non_valida" },
    });
  }
  assertEquals(f.prenotati, []);
  assertEquals(f.chiamate, []);
});

Deno.test("ricontrolla: disponibile, esaurito, finito", async () => {
  const stock = (s: string) => ({
    estimatedAvailabilities: [{ estimatedAvailabilityStatus: s }],
  });
  const casi: [Response, unknown][] = [
    [json(voce(stock("IN_STOCK"))), { stato: "disponibile", annuncio: letto }],
    [json(voce({ itemEndDate: "2027-01-05T00:00:00Z" })), {
      stato: "disponibile",
      annuncio: letto,
    }],
    [json(voce(stock("OUT_OF_STOCK"))), { stato: "esaurito", annuncio: letto }],
    [json(voce({ buyingOptions: ["AUCTION"] })), {
      stato: "esaurito",
      annuncio: null,
    }],
    // eBay dà ancora IN_STOCK a un annuncio finito da pochi secondi.
    [
      json(voce({ ...stock("IN_STOCK"), itemEndDate: "2026-12-30T11:59:30Z" })),
      { stato: "finito" },
    ],
    [errore(404, 11001), { stato: "finito" }],
  ];
  for (const [risposta, corpo] of casi) {
    const f = finto([risposta]);
    assertEquals(await f.chiedi(ricontrolla), { status: 200, corpo });
    assertEquals(
      f.chiamate[0].url.pathname,
      "/buy/browse/v1/item/v1%7C111%7C0",
    );
    assertEquals(f.prenotati, [["1.2.3.4", true]]);
  }
});

Deno.test('un guasto non diventa mai "finito"', async () => {
  for (
    const risposta of [
      errore(404, 99),
      new Response("non trovato", { status: 404 }),
      errore(500, 11000),
      json({}),
      new Response("<html>"),
      new TypeError("rete"),
    ]
  ) {
    const f = finto([risposta]);
    assertEquals(await f.chiedi(ricontrolla), {
      status: 502,
      corpo: { errore: "errore_ebay" },
    });
  }
});

Deno.test("senza token salvato ne chiede uno e lo conserva", async () => {
  const f = finto([token(), json({})], {
    prenotazione: { esito: "ok", token: null },
  });

  assertEquals((await f.chiedi(cerca)).status, 200);
  assertEquals(
    f.chiamate[0].headers.get("Authorization"),
    `Basic ${btoa("id:segreto")}`,
  );
  assertEquals(f.chiamate[1].headers.get("Authorization"), "Bearer nuovo");
  assertEquals(f.salvati, [["nuovo", "2026-12-30T14:00:00.000Z"]]);
});

Deno.test("token salvato rifiutato: lo rinnova una volta sola", async () => {
  const f = finto([errore(401, 1001), token(), errore(401, 1001)]);

  assertEquals((await f.chiedi(cerca)).status, 502);
  assertEquals(f.chiamate.length, 3);
});

Deno.test("chiavi rifiutate: errore di eBay", async () => {
  const f = finto([json({ error: "invalid_client" }, 401)], {
    prenotazione: { esito: "ok", token: null },
  });

  assertEquals((await f.chiedi(cerca)).corpo, { errore: "errore_ebay" });
  assertEquals(f.log, ["token rifiutato: 401"]);
});

Deno.test("429 con quota finita: ora di ripristino data da eBay, e la ricorda", async () => {
  const f = finto([errore(429, 2001), quota(0)]);

  assertEquals(await f.chiedi(cerca), {
    status: 429,
    corpo: {
      errore: "quota_esaurita",
      riprende_alle: "2026-12-31T08:00:00.000Z",
    },
  });
  assertEquals(f.salvati, [["esaurita", "2026-12-31T08:00:00.000Z"]]);
});

Deno.test("429 con quota disponibile o ignota: solo un errore di eBay", async () => {
  for (const seconda of [quota(1200), errore(500, 1), new TypeError("rete")]) {
    const f = finto([errore(429, 2001), seconda]);
    assertEquals(await f.chiedi(cerca), {
      status: 502,
      corpo: { errore: "errore_ebay" },
    });
    assertEquals(f.salvati, []);
  }
});

Deno.test("prenotazione rifiutata: eBay non viene chiamato", async () => {
  const limite = finto([], {
    prenotazione: { esito: "limite_ip", riprova_tra: 90 },
  });
  assertEquals(await limite.chiedi(cerca), {
    status: 429,
    corpo: { errore: "limite_ip", riprova_tra: 90 },
  });
  const finita = finto([], {
    prenotazione: {
      esito: "quota_esaurita",
      riprende_alle: "2026-12-31T08:00:00Z",
    },
  });
  assertEquals(await finita.chiedi(ricontrolla), {
    status: 429,
    corpo: { errore: "quota_esaurita", riprende_alle: "2026-12-31T08:00:00Z" },
  });
  assertEquals([...limite.chiamate, ...finita.chiamate], []);
});

Deno.test("interruttore: spento e chiuso sono distinti, un valore ignoto spegne", async () => {
  for (
    const [interruttore, status, codice] of [
      ["spento", 503, "ebay_spento"],
      ["", 503, "ebay_spento"],
      ["Chiuso ", 503, "ebay_spento"],
      ["chiuso", 410, "fonte_chiusa"],
    ] as const
  ) {
    const f = finto([], { interruttore });
    assertEquals(await f.chiedi(cerca), { status, corpo: { errore: codice } });
    assertEquals(f.prenotati, []);
  }
});

Deno.test("il testo cercato e l'IP non finiscono nei log", async () => {
  for (
    const risposta of [
      errore(500, 11000),
      errore(429, 2001),
      new TypeError(`error sending request for url (https://x?q=${cercato})`),
    ]
  ) {
    const f = finto([risposta]);
    await f.chiedi(cerca);
    assertFalse(f.log.length === 0);
    assertFalse(/Segreto|1\.2\.3\.4/.test(f.log.join("\n")));
  }
});

Deno.test("indirizzoIp", () => {
  const casi: [Record<string, string>, string][] = [
    [
      { "cf-connecting-ip": "5.6.7.8", "x-forwarded-for": "9.9.9.9" },
      "5.6.7.8",
    ],
    [{ "x-forwarded-for": "9.9.9.9, 10.0.0.1" }, "9.9.9.9"],
    [{ "cf-connecting-ip": "::ffff:5.6.7.8" }, "5.6.7.8"],
    [{ "cf-connecting-ip": "2001:0DB8:1:2:a:b:c:d" }, "2001:db8:1:2"],
    [{ "cf-connecting-ip": "2001:db8::1" }, "2001:db8:0:0"],
    [{}, "ignoto"],
  ];
  for (const [headers, atteso] of casi) {
    assertEquals(indirizzoIp(new Headers(headers)), atteso);
  }
});
