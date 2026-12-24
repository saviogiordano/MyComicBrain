# Fonti di Offerte raggiungibili via API ufficiali

Ricerca per l'issue [#249](https://github.com/saviogiordano/MyComicBrain/issues/249), mappa [#248](https://github.com/saviogiordano/MyComicBrain/issues/248). Data: 24 dicembre 2026.

**Domanda.** Quali fonti hanno un'API ufficiale, gratuita e accessibile a uno sviluppatore indipendente per cercare annunci attivi di fumetti in Italia e UE?

**Livello di verifica**

- **[D]** letto sulla pagina o sul documento ufficiale.
- **[R]** letto solo nel riassunto o nell'estratto di una ricerca sul dominio ufficiale: la pagina rifiuta l'accesso automatico (HTTP 403). Da rileggere nel browser prima di decidere.
- **[P]** osservato con una prova reale.
- **[F]** forum o fonte secondaria.
- **[I]** deduzione di questa ricerca.

## In breve

1. **Tre fonti passano il filtro:** eBay Browse API, Shopify Global Catalog e, se accettano la richiesta, AbeBooks. Tutte restituiscono prezzo e spedizione verso l'Italia, e tutte cercano per testo libero.
2. **eBay** ha una pagina ufficiale secondo cui la Browse API non richiede approvazione aggiuntiva. Il segreto non può però stare nell'app: serve una Edge Function.
3. **Shopify Global Catalog** è la sorpresa: ricerca fra i negozi Shopify senza chiave API. Nelle prove ha trovato fumetterie italiane, con prezzo e spedizione in EUR.
4. **I termini d'uso toccano due vincoli della mappa.** eBay chiede di cancellare i contenuti non più pubblici e di separarli visivamente da quelli di altre fonti. Questo mette in discussione sia l'Offerta preferita "Scaduta" conservata, sia una classifica unica fra fonti.
5. **Amazon, Vinted, Subito, Cardmarket, Trovaprezzi e Google** oggi non sono utilizzabili per questo progetto.

## Confronto

| Fonte | API di ricerca | Accesso per un indipendente | Costo e limiti | Prezzo + spedizione Italia | Edizioni italiane | Ricontrollo del singolo annuncio | Esito |
|---|---|---|---|---|---|---|---|
| **eBay Browse** | Sì, `EBAY_IT` | Account sviluppatore; nessuna approvazione aggiuntiva dichiarata | Gratis, 5.000 chiamate/giorno | Sì, con paese e CAP; può mancare | Attese buone, non misurate | Sì, `getItem` | **Utilizzabile, con backend** |
| **Shopify Global Catalog** | Sì, fra negozi | Nessuna chiave; profilo agente a un URL HTTPS | Gratis; limite non pubblicato | Sì, stimata; a volte assente | Sì nelle prove | Sì, `lookup_catalog` | **Utilizzabile, da provare meglio** |
| **AbeBooks** | Sì | Affiliazione, poi richiesta via email valutata | Gratis; 4-5 richieste/s | Sì, Italia supportata | Non verificata | ID nei risultati, ma nessuna ricerca per ID trovata | **Possibile, su approvazione** |
| **Etsy** | Sì | Chiave da registrare; condizioni non verificate | Limite visibile solo nel portale | Non verificato | Improbabile [I] | Non verificato | Marginale |
| **Amazon Creators API** | Sì | 10 vendite qualificate in 30 giorni | 1 richiesta/s iniziale | Non verificato | Solo nuovo o quasi [I] | Per ASIN | Esclusa in partenza |
| **IBS via Awin** | Feed, non ricerca | Approvazione di IBS | Dipende dal feed | Dipende dal feed | Buona sul nuovo [I] | No | Solo con backend e affiliazione |
| **Trovaprezzi** | Sì, per editori | Sito da 6 mesi, 50.000 visite/mese | Non verificato | Non verificato | Nuovo [I] | Non verificato | Esclusa |
| **Singoli negozi WooCommerce** | Sì, per negozio | Nessuna chiave | Nessun limite documentato | Prezzo sì, spedizione non documentata | Dipende dal negozio | Sì, per negozio | Solo con accordo |
| **Vinted** | No | Solo aziende Pro ammesse | n/d | n/d | n/d | n/d | Esclusa |
| **Subito** | Nessuna trovata | n/d | n/d | n/d | n/d | n/d | Esclusa |
| **Catawiki** | Nessuna pubblica trovata | Rete partner su selezione | n/d | n/d | n/d | n/d | Esclusa |
| **Cardmarket** | Chiusa a nuove richieste | No | n/d | n/d | n/d | n/d | Esclusa |
| **idealo** | API per venditori | Account commerciale | n/d | n/d | n/d | n/d | Esclusa |
| **Google** | Nessuna adatta | No | n/d | n/d | n/d | n/d | Esclusa |

## eBay Browse API

### Accesso e produzione

- Italia supportata per la ricerca (`item_summary`) e per il singolo annuncio (`item`) [D]: <https://developer.ebay.com/api-docs/buy/static/ref-marketplace-supported.html>
- **Le fonti ufficiali non concordano sull'approvazione:**
  - la pagina eBay Partner Network (EPN) dice che la Browse API non richiede approvazione aggiuntiva [D]: <https://partnernetwork.ebay.com/page/ebay-buy-api>
  - un addetto eBay conferma che `search` e `getItem` sono liberi e che solo `getItems` (più annunci insieme) è ristretto. Risposta senza data [F]: <https://community.ebay.com/forum/browse-57957/topic/browse-api-468324/>
  - la pagina generale delle Buy API parla invece di accesso riservato ai partner, domanda tramite EPN e contratti [D]: <https://developer.ebay.com/api-docs/buy/static/buy-requirements.html>
  - lettura più probabile: la pagina generale copre le API ristrette, come quelle di acquisto [I]. Si conferma solo con una chiamata in produzione.

### Token e sicurezza del segreto

- Il flusso client credentials usa `client_id:client_secret` e dà un token valido 7.200 secondi [R]: <https://developer.ebay.com/api-docs/static/oauth-client-credentials-grant.html>
- Il flusso ammette 1.000 richieste di token al giorno per applicazione [R]: <https://developer.ebay.com/api-docs/static/oauth-rate-limits.html>. Il token va quindi riusato.
- Le chiavi sono riservate e non condivisibili con terzi [R]: <https://developer.ebay.com/join/api-license-agreement>. La licenza del 2018 vieta la condivisione senza consenso di eBay [D]: <https://developer.ebay.com/cms/files/api_license_2018-10-26.pdf>
- **Conseguenza [I]:** il segreto non può stare nell'app, da cui è estraibile. Serve una funzione che lo custodisca, tenga il token e inoltri la ricerca. L'ADR 0003 esclude un backend custom, ma il progetto ha già una Edge Function. Va deciso anche come la chiama chi usa la Modalità locale senza account.

### Limiti

- 5.000 chiamate al giorno per i metodi Browse, `getItems` a parte con lo stesso tetto [R]: <https://developer.ebay.com/develop/get-started/api-call-limits>
- L'aumento passa da una verifica gratuita, l'Application Growth Check [R]: <https://developer.ebay.com/grow/application-growth-check>
- Il tetto vale per applicazione, quindi è condiviso fra tutti gli utenti. Ricontrollare N preferite costa N chiamate, perché `getItems` è ristretto [I].

### Ricerca e campi

- Si cerca con `q` (parole chiave) e con `gtin` [R]: <https://developer.ebay.com/updates/blog/browse-api-v1beta70>. Il GTIN comprende UPC, EAN e ISBN [R]: <https://developer.ebay.com/api-docs/buy/browse/types/gct:Item>
- Titolo + numero va scritto in `q`. Non è emerso un campo "numero di albo": serve un filtro nostro sui titoli restituiti [I].
- Filtri utili: `deliveryCountry`, `itemLocationCountry`, `price`, `conditions`, `buyingOptions`, `sellerAccountTypes` [D]: <https://developer.ebay.com/api-docs/buy/static/ref-buy-browse-filters.html>
- **Aste:** senza filtro arrivano solo annunci con prezzo fisso. La documentazione risulta dirlo [R], e un utente lo conferma [F]: <https://community.ebay.com/forum/browse-57957/topic/getting-all-seller-items-from-item_summarysearch-467558/>
- `buyingOptions` va usato con una categoria finale, non principale [D]: stessa pagina dei filtri. Per le aste esistono `currentBidPrice` e `bidCount` [D]: <https://developer.ebay.com/api-docs/buy/browse/release-notes-archive.html>
- L'offerta corrente di un'asta non è un prezzo d'acquisto. Mescolarla ai prezzi fissi falserebbe "la migliore" [I].
- **Spedizione:** per quella calcolata serve l'intestazione `X-EBAY-C-ENDUSERCTX` con `contextualLocation` [D]: <https://developer.ebay.com/api-docs/buy/static/api-browse.html>. Vanno indicati paese e CAP, altrimenti `shippingOptions` può mancare [R]: <https://developer.ebay.com/api-docs/buy/browse/types/gct:Item>. L'app dovrebbe quindi chiedere un CAP o usarne uno generico [I].

### Ricontrollo e annunci finiti

- `getItem` con `fieldgroups=COMPACT` serve a verificare in fretta prezzo e disponibilità. eBay indica di guardare `itemEndDate` e `estimatedAvailabilityStatus`, e di scartare l'annuncio se la data è passata [D]: <https://developer.ebay.com/api-docs/buy/static/api-browse.html>
- `itemEndDate` **non** è restituito per gli annunci "Good 'Til Cancelled" [D]: <https://developer.ebay.com/api-docs/buy/browse/release-notes-archive.html>. La scadenza sarà spesso ignota.
- **Non verificato:** che cosa restituisce `getItem` per un annuncio finito, e per quanto tempo. I forum mostrano un 404 con errore 11001 "item Id was not found", ma anche per ID scritti male [F]: <https://forums.developer.ebay.com/questions/21896/get-item-404-the-specified-item-id-was-not-found.html>
- Prudenza [I]: "Scaduta" con data passata o 404/11001 su un ID già valido. "Esaurito" è uno stato diverso. Un errore di rete o un limite superato non deve mai produrre "Scaduta".

### Licenza: conservazione e visualizzazione

Il testo vigente risponde 403. Le clausole sotto sono lette per intero nella [versione 2018](https://developer.ebay.com/cms/files/api_license_2018-10-26.pdf) [D] e risultano presenti anche nella [versione attuale](https://developer.ebay.com/join/api-license-agreement) [R].

- Un contenuto non più pubblico su eBay va **cancellato** dall'applicazione.
- Un annuncio mostrato non può essere più vecchio di **6 ore** rispetto a eBay, gli altri contenuti di 24. Se è meno aggiornato, l'app deve dichiarare di quanto.
- I contenuti eBay vanno **separati visivamente** da annunci di terzi. La versione 2018 vieta di mescolarli.
- La versione attuale vieta di addestrare sistemi AI con i contenuti eBay [R]. Il passaggio di annunci eBay a un Provider AI, per esempio per filtrare i risultati, va valutato a parte.

### Notifiche di cancellazione account

- Ogni applicazione deve iscriversi alle notifiche, oppure chiedere l'esenzione se **non conserva dati eBay**. Dichiarare il falso può costare l'account; non adempiere, l'accesso [D]: <https://developer.ebay.com/marketplace-account-deletion>
- L'iscrizione richiede un endpoint HTTPS pubblico, con risposta alla sfida iniziale e conferma immediata delle notifiche [D]: stessa pagina.
- **Salvare Offerte preferite eBay fa probabilmente perdere l'esenzione [I].** La stessa domanda, per dati salvati in SQLite, è sul forum senza risposta [F]: <https://community.ebay.com/forum/ebay-developers-program-57950/topic/browse-api-private-internal-application-and-marketplace-account-deletion-exemption-498080/>
- Salvare solo ID, link e dati inseriti dall'utente riduce il problema, ma non è confermato che basti [I].

### Affiliazione (facoltativa)

- Con un `affiliateCampaignId` la risposta include `itemAffiliateWebUrl` [D]: <https://developer.ebay.com/api-docs/buy/static/api-browse.html>
- Promuovere eBay da un'applicazione richiede l'approvazione scritta di EPN. I contenuti vanno segnalati come pubblicità, e i clic sui propri link sono vietati [D]: <https://partnernetwork.ebay.com/page/network-agreement>
- Senza affiliazione questi obblighi EPN non si applicano [I]. Conviene partire senza.

## Shopify Global Catalog

- Ricerca fra i negozi Shopify, senza chiave API. Endpoint `https://catalog.shopify.com/api/ucp/mcp` [D]: <https://shopify.dev/docs/agents/catalog>
- Ogni richiesta indica l'URL di un profilo agente. In produzione va pubblicato a un proprio indirizzo HTTPS; quelli di esempio sono descritti come materiale di prova [D]: <https://shopify.dev/docs/agents/profiles>. Non essendoci un segreto, l'app potrebbe chiamare l'API direttamente [I].
- Filtri per paese di consegna, disponibilità, condizione e prezzo. Risposta con prezzo, link, disponibilità, venditore e spedizione stimata. Il prezzo finale di spedizione si vede solo alla cassa [D]: <https://shopify.dev/docs/agents/catalog/global-catalog>
- La pagina non cita ricerca per codice a barre [D], e nelle prove il campo era assente [P].
- **Ricontrollo:** `lookup_catalog` accetta fino a 50 ID insieme; quelli non risolti tornano come `not_found` [D, P]. Un prodotto esaurito e uno rimosso potrebbero dare risposte diverse: non provato.
- **Limiti:** esistono ma non sono pubblicati, e senza chiave non si possono aumentare [D]: <https://shopify.dev/docs/agents/catalog>
- **Termini** [D], stessa pagina:
  - prezzo e disponibilità in cache per **10 minuti** al massimo, titoli e immagini per 24 ore;
  - vietati la raccolta sistematica e un archivio permanente di prodotti;
  - parametri di attribuzione nei link da lasciare intatti;
  - uso ammesso: mostrare prodotti a chi compra, nella propria app.
- Conservare il prezzo al salvataggio di una preferita va oltre i 10 minuti: compatibilità da chiarire [I].
- Tecnologia recente: la vecchia API REST ha una data di spegnimento al 2 novembre 2026 [R]: <https://shopify.dev/changelog/posts/global-catalog-rest-api-stops-serving-traffic-on-november-2-2026>. Rischio di ulteriori cambiamenti.

### Prova del 24 dicembre 2026 [P]

Quattro ricerche, primi 10 risultati, consegna in Italia, profilo di esempio della documentazione. È un assaggio, non una misura di copertura.

| Ricerca | Che cosa è arrivato |
|---|---|
| "One Piece 1 Star Comics manga italiano" | Più negozi italiani, 4,94-5,90 €, con spedizione. Anche volumi sbagliati (2, 67, 111) |
| "Dylan Dog 1 fumetto Bonelli" | Il n. 1 in prima edizione (720 €) e ristampe, anche usati. Molti da un solo negozio; vari non pertinenti |
| "Topolino 3500 fumetto" | Due versioni speciali del 3500 (80 € e 149,90 €), poi altri numeri |
| "Amazing Spider-Man 300" | Quasi solo facsimile da venditori non italiani, spesso senza spedizione; un prezzo in USD |

Tre osservazioni [I]:

- il filtro su titolo, numero ed edizione è **indispensabile**;
- `ships_to` non garantisce che il costo di spedizione sia presente;
- i tipi di spedizione includono il ritiro in negozio a 0 €, da non confondere con la consegna gratuita.

## AbeBooks Search Web Services

- Prima l'affiliazione, gratuita, tramite Impact [D]: <https://www.abebooks.com/books/affiliateprogram/>. Poi una email con indirizzo IP, URL e ID affiliato; AbeBooks valuta e fornisce la chiave [D]: <https://www.abebooks.com/developer/search-web-services/overview>
- Un account copre anche AbeBooks.it [D]: <https://www.abebooks.com/books/affiliateprogram/>
- Ricerca per ISBN, titolo, autore, parola chiave ed editore. Risposta con ID annuncio, link, condizione dettagliata, prezzo, spedizione e **prezzo totale**, anche ordinabile. L'Italia è fra i paesi di destinazione supportati [D]: <https://assets.brightspot.abebooks.a2z.com/f2/a9/9a5d2cfc494aa8154a7491d553f1/end-user-guide-march-2025.pdf>
- Limite predefinito di 4-5 richieste al secondo [D]: <https://www.abebooks.com/developer/search-web-services/overview>
- Licenza del 2008 [D]: chiave riservata, risultati conservabili per **24 ore** al massimo, link obbligatorio alla scheda AbeBooks: <https://www.abebooks.com/docs/AffiliateProgram/WebServices/terms-printable.shtml>
- **Dubbi:** l'IP richiesto fa pensare a un server con indirizzo fisso, che una Edge Function potrebbe non avere [I]. Il programma parla di un "sito": un'app potrebbe non essere accettata. Nella guida non è emersa una ricerca per ID annuncio. La copertura di fumetti italiani non è stata provata.

## Fonti escluse o marginali

- **Amazon.** La Product Advertising API 5 è dismessa e sostituita dalla Creators API [D]: <https://affiliate-program.amazon.com/creatorsapi/docs/en-us/paapiv5-deprecation>. Anche per amazon.it servono l'affiliazione e **10 vendite qualificate negli ultimi 30 giorni** [D]: <https://programma-affiliazione.amazon.it/creatorsapi/docs/en-us/introduction>. L'accesso si perde senza vendite per 30 giorni [D]: <https://programma-affiliazione.amazon.it/creatorsapi/docs/en-us/concepts/api-rates>. Cache delle offerte: 1 ora [D]: <https://programma-affiliazione.amazon.it/creatorsapi/docs/en-us/concepts/best-programming-practices>.
- **Vinted.** L'API è solo per aziende Pro ammesse e gestisce il proprio inventario [D]: <https://pro-docs.svc.vinted.com/>. I termini vietano bot e scraping senza autorizzazione [D]: <https://www.vinted.it/terms_and_conditions>.
- **Subito.** Nessuna API di ricerca trovata. I termini vietano strumenti automatici per accedere ed estrarre dati [D]: <https://info.subito.it/policies/condizioni-generali.htm>.
- **Cardmarket.** Non accetta richieste di accesso all'API [D]: <https://help.cardmarket.com/en/cardmarket-api>.
- **Catawiki.** Nessuna API pubblica trovata. La rete partner cita feed per siti selezionati [R]: <https://www.catawiki.com/en/partner-network>. Sono comunque aste.
- **Trovaprezzi.** L'API per editori chiede un sito attivo da 6 mesi, 50.000 visite al mese e contenuti editoriali [R]: <https://www.trovaprezzi.it/affiliazioni>.
- **idealo.** Le API trovate servono ai negozi per caricare offerte [R]: <https://partner.idealo.com/uk/learning-center/faq-technical-integration>. Nessuna API per chi cerca; non è esclusa una partnership.
- **Google.** La Custom Search JSON API è chiusa ai nuovi clienti e termina il 1° gennaio 2027 [D]: <https://developers.google.com/custom-search/v1/overview>. La Merchant API gestisce i propri account e prodotti [R]: <https://developers.google.com/merchant/api/overview>.
- **Etsy.** Ha un'API aperta con limiti per chiave [D]: <https://developer.etsy.com/documentation/essentials/rate-limits/>. Annunci mostrabili per 6 ore al massimo [R]: <https://www.etsy.com/legal/api/>. Fumetti italiani probabilmente scarsi [I].
- **IBS e altri rivenditori.** IBS ha un programma su Awin, ad approvazione; la pagina non cita un feed [D]: <https://ui.awin.com/merchant-profile/9777>. I feed Awin sono legati alle partnership, e la presenza di EAN o spedizione dipende dal negozio [D]: <https://success.awin.com/articles/en_US/Knowledge/Product-Data-Feed-FAQ>. Un feed va scaricato e indicizzato su un server: lavoro continuo.
- **Fumetterie ed editori italiani.** Non è emersa un'API pubblica di Panini, Star Comics o Bonelli, ma la ricerca non è stata esaustiva. I negozi WooCommerce espongono di norma un'API prodotti senza chiave [D]: <https://developer.woocommerce.com/docs/apis/store-api/>, con ricerca, prezzo e disponibilità [D]: <https://developer.woocommerce.com/docs/apis/store-api/resources-endpoints/products/>. È pensata per il negozio stesso: usarla da un'app terza richiede di verificare i termini, meglio con un accordo [I].

## Raccomandazione, come contributo alla decisione

Non è una decisione: le alternative restano aperte.

1. **eBay come prima fonte** è l'ipotesi più solida: API matura, mercato italiano, usato e arretrati. Il prezzo è una Edge Function e il rispetto della licenza.
2. **Shopify Global Catalog come seconda fonte** è promettente per novità, manga e fumetterie. Prima di impegnarsi serve una prova su un campione reale di Numeri mancanti.
3. **AbeBooks più avanti**, solo se si accetta di fare la richiesta di affiliazione. Più adatta a volumi con ISBN che ad albi da edicola [I].
4. **Un'interfaccia comune per le fonti** permette di aggiungerne o toglierne una senza toccare il resto.
5. **Un piano di riserva a costo zero:** pulsanti "Cerca su Vinted / Subito / eBay" che aprono il sito con la ricerca già scritta. Non leggono dati e coprono le fonti senza API. I formati dei link sono da verificare.

### Che cosa cambia per le decisioni a valle

- **Offerta preferita.** Il vincolo "conserva i dati del salvataggio e resta Scaduta" è in tensione con eBay (cancellazione), Shopify (10 minuti) e AbeBooks (24 ore). Un'opzione: tenere ID, link, riferimento all'Edizione e dati scritti dall'utente; ricaricare il resto all'apertura; per una "Scaduta" mostrare solo i dati propri.
- **Sincronizzazione.** Condividere una preferita nella Collezione significa conservarne i dati su Supabase: è il caso che più probabilmente attiva l'obbligo di notifica eBay.
- **"La migliore".** La separazione visiva chiesta da eBay suggerisce sezioni per fonte, ciascuna con la propria migliore, invece di una lista unica.
- **Prezzo totale.** La spedizione può mancare o essere stimata in tutte e tre le fonti: va dichiarata, come già previsto. Serve un paese, e per eBay un CAP.
- **Aste.** Escluderle nella prima versione è il comportamento predefinito di eBay.
- **Scadenza.** Spesso ignota: il ricontrollo conta più della data.

## Da verificare prima di costruire

1. Chiamata reale a `search` e `getItem` in produzione con un account nuovo: risolve il dubbio sull'approvazione.
2. Risposta di `getItem` per un annuncio appena finito e per uno finito da settimane.
3. Lettura nel browser della licenza eBay vigente. Domanda al supporto: salvare le preferite è "conservare dati eBay"?
4. Copertura e precisione di eBay e Shopify su 30-50 Numeri mancanti reali.
5. Limiti effettivi di Shopify, e se un prezzo salvato dall'utente è ammesso.
6. AbeBooks: accettano un'app? L'IP deve essere fisso?

Per questa ricerca non è stata fatta alcuna registrazione. eBay e AbeBooks non sono stati provati con chiamate reali; a Shopify sono stati inviati solo titoli di fumetti generici.
