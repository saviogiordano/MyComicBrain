# Fonti di Offerte: eBay dietro una Edge Function, Shopify diretto

La ricerca di Offerte ([mappa](https://github.com/saviogiordano/MyComicBrain/issues/248)) ha bisogno di fonti gratuite con un'API ufficiale. Fra quelle esaminate su [#249](https://github.com/saviogiordano/MyComicBrain/issues/249), eBay Browse è la più adatta all'usato e agli arretrati, ma richiede un segreto che non può stare nell'app. ADR-0003 si basava sull'assenza di segreti condivisi e chiedeva di rivedere la scelta se ne fosse comparso uno.

Decisione: si parte con **eBay Browse API** e **Shopify Global Catalog**, dietro un'interfaccia comune. La chiave eBay è **dell'app** e sta in una **Supabase Edge Function**; Shopify non ha segreti e viene chiamato **direttamente dall'app**. ADR-0003 resta valido: nessun backend ospitato a parte, ma ora esiste un segreto condiviso, custodito dentro Supabase.

La Edge Function accetta richieste **senza account**, perché la ricerca deve funzionare in Modalità locale e nella build con `CLOUD_ENABLED=false`. Si difende così: solo le operazioni "cerca" e "ricontrolla annuncio", limite per indirizzo IP, tetto giornaliero sotto le 5.000 chiamate concesse da eBay all'applicazione.

## Considered Options

- **Chiave eBay dell'utente, in Impostazioni** (come ComicVine): scartata, ogni utente dovrebbe registrarsi come sviluppatore eBay e rispettarne la licenza.
- **Edge Function riservata a chi ha un account**: scartata, eBay mancherebbe nella build destinata agli store.
- **App Attest / Play Integrity**: rimandata finché non si osservano abusi; un abuso esaurisce la quota del giorno, ma non espone la chiave.
- **Shopify attraverso la Edge Function**: scartata, un fermo di Supabase bloccherebbe entrambe le fonti.
- **Ricerca web via AI**: esclusa dalla prima versione ([#250](https://github.com/saviogiordano/MyComicBrain/issues/250)): prezzi non garantiti, spedizione non esposta, costo per l'utente.
- **AbeBooks**: rimandata, richiede affiliazione e approvazione.

## Consequences

- Il progetto Supabase deve essere attivo in produzione anche per la build senza cloud. `CLOUD_ENABLED` governa solo account e Sincronizzazione.
- La quota eBay è condivisa fra tutti gli utenti, ricontrollo delle Offerte preferite compreso.
- Per il limite per IP si conserva solo un'impronta dell'indirizzo, calcolata con una chiave che cambia ogni giorno e cancellata entro 24 ore. Il testo cercato non si salva né si scrive nei log. Va dichiarato nell'informativa privacy e negli store.
- La licenza eBay (9.1) vieta di dare accesso alle API da punti diversi dalla nostra app. Senza App Attest / Play Integrity resta un rischio, accettato su [#258](https://github.com/saviogiordano/MyComicBrain/issues/258): la funzione restituisce solo i campi che l'app mostra e ha un interruttore per spegnere eBay. Si riapre se la quota si esaurisce senza un uso che lo spieghi, o se eBay lo chiede.
- La licenza eBay (4.2) chiede un accordo con ogni utente: la ricerca di Offerte parte solo dopo l'accettazione delle condizioni su quel dispositivo.
- Shopify richiede un file di profilo pubblicato a un nostro indirizzo HTTPS.
- L'accesso eBay in produzione è stato provato il 27 dicembre 2026 ([#256](https://github.com/saviogiordano/MyComicBrain/issues/256)). eBay può revocarlo in qualsiasi momento: in quel caso restano Shopify e i collegamenti di ricerca verso altri siti.
