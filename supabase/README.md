# Supabase

Schema Postgres, policy RLS e bucket Storage dei profili autenticati (ADR-0004, ADR-0007). Progetto remoto: `ojfwicezfctlwpouudsa`.

- `migrations/`: migrazioni versionate, applicate in ordine di timestamp. Non modificare una migrazione già applicata al remoto: aggiungine una nuova (`supabase migration new <nome>`).
- `tests/database/`: test pgTAP delle policy. `helpers.psql` contiene gli helper condivisi (`\ir helpers.psql` in ogni file).
- `functions/`: Edge Function (Deno). `elimina-account` cancella l'account dall'app (#172): file Storage, revoca del token Apple, poi `auth.admin.deleteUser`, che fa scattare il trigger di ADR-0004. `offerte-ebay` cerca e ricontrolla gli annunci eBay senza account, custodendo la chiave dell'app (ADR-0009). `ebay-cancellazione-account` risponde alle notifiche eBay di cancellazione account (§37.8).

## Locale

Richiede la [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started) e Docker.

```sh
supabase start      # stack locale, applica le migrazioni
supabase test db    # esegue i test pgTAP
supabase db reset   # ricrea il DB locale da zero dalle migrazioni
supabase db lint    # controlli statici su funzioni e schema
```

Per uno stack più leggero bastano DB, Auth e Storage:
`supabase start -x realtime,studio,imgproxy,edge-runtime,logflare,vector,supavisor,mailpit,postgres-meta`.

## Suite di contratto di `ComicsRepository`

La stessa suite gira su drift (sempre, con `flutter test`) e su `SupabaseComicsRepository` contro lo stack locale (ADR-0007):

```sh
scripts/test-contratto-supabase.sh   # avvia lo stack se serve, poi flutter test
```

Lo script passa a `flutter test` l'URL e la chiave pubblicabile dello stack (`SUPABASE_TEST_URL`, `SUPABASE_TEST_PUBLISHABLE_KEY`); senza queste variabili i test su Supabase vengono saltati. Ogni test registra un utente nuovo, con la sua Collezione creata dal trigger di signup; `supabase db reset` li cancella. Le aree portate si aggiungono in `app/test/core/data/contratto/supabase_contratto_test.dart`.

## Remoto

```sh
supabase login
supabase link --project-ref ojfwicezfctlwpouudsa   # chiede la password del DB
supabase db push --dry-run                          # mostra le migrazioni da applicare
supabase db push
```

## Edge Function

```sh
# test della logica (senza Deno installato: via Docker)
docker run --rm -v "$PWD/supabase/functions:/f" -w /f/elimina-account denoland/deno:2.5.6 test
supabase functions serve                     # in locale, sullo stack avviato
supabase functions deploy elimina-account    # sul remoto (dopo `supabase link`)
supabase functions deploy offerte-ebay       # richiede prima `supabase db push`
supabase functions deploy ebay-cancellazione-account
```

`elimina-account` richiede i secret Apple per revocare il token Sign in with Apple. Il client è il bundle id, perché l'app manda il code del foglio Apple nativo; la chiave è la stessa `.p8` del provider Apple:

```sh
supabase secrets set \
  APPLE_TEAM_ID=5Y43GX53B5 \
  APPLE_KEY_ID=DN59A5Z8HZ \
  APPLE_CLIENT_ID=com.saviogiordano.mycomicbrain.mycomicbrain \
  APPLE_PRIVATE_KEY="$(cat ~/.mycomicbrain-secrets/apple-signin/AuthKey_DN59A5Z8HZ.p8)"
```

`offerte-ebay` richiede le chiavi eBay di produzione, qui lette dal Portachiavi macOS, e l'interruttore:

```sh
supabase secrets set \
  EBAY_CLIENT_ID="$(security find-generic-password -a ebay -s mcb-ebay-client-id -w)" \
  EBAY_CLIENT_SECRET="$(security find-generic-password -a ebay -s mcb-ebay-client-secret -w)" \
  EBAY_INTERRUTTORE=attivo
```

`EBAY_INTERRUTTORE` si cambia senza rifare il deploy:

- `attivo`: risponde;
- `spento`: eBay sospeso per un po', non si elimina nulla. Vale anche se il valore manca o è sbagliato;
- `chiuso`: contratto eBay finito. **Le app elimineranno le Offerte preferite eBay**: non usarlo per una sospensione.

I limiti (chiamate al giorno e per indirizzo IP) sono costanti di `public.ebay_prenota`. Il consumo si legge con `select * from private.ebay_consumi order by giorno desc`.

### Notifiche eBay di cancellazione account

`ebay-cancellazione-account` richiede un token scelto da noi, da 32 a 80 lettere, cifre, `-` o `_`:

```sh
security add-generic-password -a ebay -s mcb-ebay-notifiche-token -w "$(openssl rand -hex 32)"
supabase secrets set EBAY_NOTIFICHE_TOKEN="$(security find-generic-password -a ebay -s mcb-ebay-notifiche-token -w)"
```

Dopo il deploy si registra nel portale sviluppatori eBay, alla voce sulle notifiche di cancellazione account: lo stesso token e l'indirizzo `https://ojfwicezfctlwpouudsa.supabase.co/functions/v1/ebay-cancellazione-account`, scritto esattamente così perché entra nella verifica. Salvando, eBay chiama subito la funzione; poi "Send Test Notification" deve andare a buon fine. Solo dopo si disattiva l'esenzione.

### Fine del contratto eBay

Le preferite eBay vanno eliminate da Supabase **entro 10 giorni** (§37.8). Non serve per una sospensione, per cui basta `EBAY_INTERRUTTORE=spento`.

1. **Il giorno stesso**: `supabase secrets set EBAY_INTERRUTTORE=chiuso`. Da qui ogni app che cerca o ricontrolla elimina le preferite eBay dal dispositivo e avvisa l'utente.
2. **Entro il decimo giorno**, dall'SQL Editor: `select private.chiudi_fonte('ebay');`. Elimina quelle rimaste e restituisce quante erano. Aspettare qualche giorno dal passo 1 serve a far vedere l'avviso: chi riceve prima l'eliminazione con la Sincronizzazione non lo vede.
3. Controllo, deve dare 0: `select count(*) from public.offerte_preferite where fonte = 'ebay';`.
4. I backup di Supabase le contengono fino alla loro scadenza: verificarne la durata nel dashboard. Dopo un ripristino si ripete il passo 2.

Da quel momento il database scarta ogni preferita eBay, anche da un dispositivo rimasto offline o da un'importazione. `offerte-ebay` resta pubblicata con `chiuso`: serve ai dispositivi che non si sono ancora aperti. Per riaprire la fonte: `delete from private.fonti_chiuse where fonte = 'ebay';` ed `EBAY_INTERRUTTORE=attivo`.

## Provider di login

Si configurano dal dashboard, non con `supabase config push`, che sovrascriverebbe tutta la configurazione Auth remota con quella di `config.toml`. Le wizard guidano i passi manuali e salvano gli identificatori in un env file in home, fuori dal repo:

- `scripts/setup-apple-signin.sh`: Sign in with Apple (`~/.mycomicbrain-apple-signin.env`).
- `scripts/setup-google-signin.sh`: Google Sign-In (`~/.mycomicbrain-google-signin.env`). Rilanciala quando esisterà la chiave di release Android, per aggiungere il relativo client.
