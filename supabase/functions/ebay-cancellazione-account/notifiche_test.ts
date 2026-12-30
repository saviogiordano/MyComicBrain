import { assertEquals } from "jsr:@std/assert@1.0.14";
import { notificheEbay } from "./notifiche.ts";

const indirizzo = "https://p.example/functions/v1/ebay-cancellazione-account";
const token = "a".repeat(32);

/** Risponde come la funzione, raccogliendo tutto ciò che finisce nei log. */
async function chiedi(req: Request, conToken = token) {
  const log: unknown[] = [];
  const metodi = ["log", "info", "warn", "error", "debug"] as const;
  const originali = metodi.map((m) => console[m]);
  metodi.forEach((m) => console[m] = (...a: unknown[]) => log.push(...a));
  try {
    const risposta = await notificheEbay({ token: conToken, indirizzo }, req);
    return { risposta, log };
  } finally {
    metodi.forEach((m, i) => console[m] = originali[i]);
  }
}

Deno.test("verifica iniziale: SHA-256 di codice, token e indirizzo", async () => {
  // Per eBay conta l'indirizzo registrato, non quello con cui arriva.
  const { risposta } = await chiedi(
    new Request("http://interno/x?challenge_code=codice123"),
  );
  assertEquals(risposta.status, 200);
  assertEquals(risposta.headers.get("content-type"), "application/json");
  // Calcolato a parte, con shasum.
  assertEquals(await risposta.json(), {
    challengeResponse:
      "a3d6184f870f6dc4dc85076aafd8b041e4b84e7c39a08dbe74a55e83360241bd",
  });
});

Deno.test("verifica senza codice, o con un token non configurato", async () => {
  const senza = await chiedi(new Request(indirizzo));
  assertEquals(senza.risposta.status, 400);
  const verifica = indirizzo + "?challenge_code=c";
  for (const cattivo of ["", "corto", "a".repeat(31) + "!"]) {
    const { risposta } = await chiedi(new Request(verifica), cattivo);
    assertEquals(risposta.status, 500);
  }
});

Deno.test("conferma ogni notifica, senza scrivere nulla nei log", async () => {
  const notifica = JSON.stringify({
    metadata: { topic: "MARKETPLACE_ACCOUNT_DELETION" },
    notification: {
      data: { username: "utente-segreto", userId: "id-segreto" },
    },
  });
  for (const body of [notifica, "non è json", undefined]) {
    // Anche senza token: una notifica respinta verrebbe ripetuta da eBay.
    for (const t of [token, ""]) {
      const { risposta, log } = await chiedi(
        new Request(indirizzo, { method: "POST", body }),
        t,
      );
      assertEquals(risposta.status, 204);
      assertEquals(log, []);
    }
  }
});

Deno.test("altri metodi rifiutati", async () => {
  const { risposta } = await chiedi(new Request(indirizzo, { method: "PUT" }));
  assertEquals(risposta.status, 405);
});
