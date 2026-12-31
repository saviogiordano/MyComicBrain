# Requisiti funzionali e tecnici — App Catalogo Personale Fumetti

## 1. Obiettivo del prodotto

Realizzare un'applicazione mobile/web per consentire a un collezionista di:

- catalogare la propria collezione di fumetti;
- acquisire rapidamente un fumetto tramite fotografia della copertina;
- utilizzare l'AI per riconoscere titolo, serie, numero e altri elementi identificativi;
- recuperare automaticamente i metadati da fonti esterne;
- verificare e correggere i dati prima del salvataggio;
- organizzare, filtrare e ricercare la propria collezione;
- tenere traccia delle copie fisicamente possedute;
- individuare duplicati e numeri mancanti;
- gestire informazioni personali come stato di conservazione, posizione e prezzo di acquisto.

L'obiettivo principale è rendere l'inserimento di un nuovo fumetto un'operazione di pochi secondi.

---

# 2. Utente target

## Utente principale

Collezionista privato di fumetti, manga, graphic novel e albi.

L'utente può possedere:

- singoli albi;
- serie complete;
- serie incomplete;
- ristampe;
- variant cover;
- edizioni italiane e straniere;
- copie multiple dello stesso albo;
- fumetti acquistati nuovi o usati.

---

# 3. User journey principale

Il flusso principale deve essere:

**Fotografa → Riconosci → Cerca → Verifica → Salva**

### Esempio

1. L'utente apre "Aggiungi fumetto".
2. Seleziona "Scansiona cover".
3. Inquadra la copertina.
4. L'app acquisisce la fotografia.
5. L'AI analizza l'immagine.
6. Vengono estratti:
   - titolo;
   - numero albo;
   - editore;
   - eventuale autore;
   - personaggi;
   - eventuale ISBN/barcode;
   - altri testi presenti sulla cover.
7. L'app esegue una ricerca sui database disponibili.
8. Presenta i possibili risultati ordinati per probabilità.
9. L'utente seleziona il risultato corretto.
10. L'app mostra una schermata di conferma.
11. L'utente aggiunge eventuali dati personali.
12. Il fumetto viene salvato nella collezione.

---

# 4. Funzionalità principali

## 4.1 Dashboard

La home deve mostrare:

- numero totale di fumetti;
- numero di serie;
- numero di fumetti aggiunti recentemente;
- eventuali duplicati;
- serie incomplete;
- ultimi fumetti scansionati;
- statistiche della collezione;
- valore stimato, se disponibile (§35);
- stato delle scansioni in sospeso.

Esempio:

> La tua collezione
> 1.248 fumetti
> 87 serie
> 14 serie complete
> 23 duplicati
> 37 numeri mancanti

---

# 5. Catalogazione tramite AI

## 5.1 Acquisizione della cover

L'app deve permettere di:

- scattare una fotografia;
- selezionare una foto dalla galleria;
- acquisire più cover consecutivamente;
- utilizzare la fotocamera in modalità scanner.

L'interfaccia deve fornire una guida per:

- allineamento della cover;
- distanza corretta;
- illuminazione;
- messa a fuoco;
- riduzione dei riflessi.

### Miglioramento automatico

Prima dell'analisi l'app dovrebbe poter:

- ritagliare automaticamente la cover;
- correggere prospettiva;
- correggere luminosità;
- aumentare contrasto;
- ridurre riflessi;
- ruotare l'immagine.

## 5.2 Tutorial di inserimento

Un nuovo utente deve essere guidato, sulle schermate reali, a inserire il primo fumetto. Il tutorial è distinto dalla guida all'acquisizione di §5.1 e non dà consigli di ripresa (dettaglio in [PRD — Tutorial di inserimento di un nuovo fumetto](https://github.com/saviogiordano/MyComicBrain/issues/242)).

Il tutorial deve:

- partire da solo al primo ingresso nella Dashboard su quel dispositivo, in Modalità locale o dopo l'accesso, mai sopra benvenuto, importazione o primo download;
- presentare una scheda introduttiva con i modi di aggiungere un fumetto (fotografare la cover, più cover di fila, inserimento a mano quando nessun Candidato è giusto), con "Mostrami" e "Salta";
- con "Mostrami", evidenziare sulle schermate reali il pulsante per aggiungere un fumetto, la Fotocamera, la Galleria e "Fine";
- alla prima Scansione vera, spiegare nel Riepilogo che il riconoscimento è partito e che una riga si apre quando è "Completata" (solo con il Provider AI Visivo configurato), e in "Possibile corrispondenza" come confermare un Candidato o inserire a mano; senza Candidati, indicare solo l'inserimento a mano;
- essere sempre saltabile con un tocco: saltato o interrotto conta come visto;
- ricordare il "già visto" per dispositivo, senza sincronizzarlo;
- non comparire in automatico a chi usava già l'app prima della sua introduzione;
- essere riapribile per intero da Impostazioni (§12).

Esempio:

> **Aggiungi il tuo primo fumetto**
> 📷 Fotografa la cover: riconosco io il fumetto e ti propongo le corrispondenze.
> 📚 Ne hai tanti? Scatta più cover di fila, poi tocca "Fine".
> ✍️ Non trovo quello giusto? Lo inserisci a mano.
> [Mostrami] [Salta]

---

# 6. Analisi AI della copertina e identificazione

Il motore AI deve analizzare l'immagine per individuare gli elementi utili alla catalogazione, identificare il fumetto corrispondente e recuperarne i metadati bibliografici.

## 6.1 OCR

L'OCR deve cercare:

- titolo;
- numero dell'albo;
- editore;
- nome della collana;
- autori;
- ISBN;
- barcode;
- prezzo;
- eventuali codici identificativi.

La tecnologia OCR dovrebbe restituire anche la posizione del testo nell'immagine, così da poter distinguere gli elementi più importanti.

## 6.2 Computer vision

L'AI dovrebbe cercare di riconoscere:

- personaggi;
- logo dell'editore;
- logo della serie;
- stile/copertina;
- elementi visivi caratteristici;
- eventuale barcode.

## 6.3 Identificazione del fumetto

Il sistema deve combinare i segnali raccolti dall'analisi della cover (OCR, computer vision, eventuale barcode/ISBN) con il catalogo interno e con un database esterno di fumetti, per generare uno o più candidati di corrispondenza.

Il punteggio di confidenza di ciascun candidato è calcolato **combinando più segnali**, non con una cascata di livelli che si ferma al primo segnale disponibile:

- **segnale testuale dominante**: somiglianza tra i campi letti (titolo, numero, editore, nome collana) e i campi del candidato;
- **boost secondario da computer vision**: personaggi raffigurati, tag di stile copertina, tag di elementi visivi caratteristici, loghi riconosciuti — corrobora un match testuale già presente, non lo genera da solo;
- **bonus di contesto**: la stessa serie è già presente in collezione con un numero adiacente o mancante tra le copie possedute (vedi esempio in §11).

Barcode/ISBN letti in fase di OCR non contribuiscono oggi al punteggio come chiave di ricerca autonoma.

Ogni candidato deve riportare:

- edizione proposta (titolo, numero, editore, anno, ...);
- punteggio di confidenza;
- provenienza: catalogo interno (un'edizione già posseduta — confermarlo aggiunge una nuova copia) oppure database esterno (un'edizione non ancora catalogata — confermarlo crea opera/edizione/copia da zero).

Esempio:

```text
Possibile corrispondenza

Batman
Numero 42
DC Comics
2019

Confidenza: 96%

[ Conferma ]
[ Scegli un altro risultato ]
[ Inserisci manualmente ]
```

L'AI non deve modificare automaticamente la collezione senza controllo dell'utente: ogni candidato richiede conferma esplicita, e l'utente deve poter modificare qualsiasi campo prima del salvataggio, scegliere un'alternativa tra i candidati proposti o inserire i dati manualmente (vedi anche le soglie di confidenza in §23).

## 6.4 Acquisizione dei metadati

Quando l'utente conferma un candidato proveniente da un database esterno, il sistema deve recuperare i metadati bibliografici completi da quella fonte.

### Metadati da acquisire

#### Identificazione

- titolo;
- titolo originale;
- serie;
- numero;
- volume;
- edizione;
- lingua;
- paese;
- editore;
- data pubblicazione;
- ISBN;
- UPC/EAN;
- codice prodotto.

#### Creatori

- sceneggiatore;
- disegnatore;
- colorista;
- copertinista;
- traduttore;
- altri contributori.

#### Contenuto

- descrizione;
- personaggi;
- universo narrativo;
- generi;
- tag;
- arco narrativo.

#### Informazioni editoriali

- numero di pagine;
- formato;
- tipo di copertina;
- edizione;
- ristampa;
- variant;
- serie/volume.

#### Immagini

- cover originale;
- eventuali immagini aggiuntive;
- thumbnail.

### Fonte dei dati

Il recupero avviene tramite un database esterno di fumetti (oggi ComicVine). La fonte è associata al candidato nel suo complesso, non tracciata per singolo campo: non è richiesto un layer di astrazione multi-provider, ma l'architettura non preclude l'aggiunta di ulteriori fonti in futuro.

---

# 7. Gestione manuale

Deve essere sempre possibile inserire un fumetto senza AI.

Campi principali:

- titolo;
- serie;
- numero;
- volume;
- editore;
- anno;
- lingua;
- ISBN/UPC;
- autori;
- descrizione;
- note;
- cover;
- categoria;
- tag.

---

# 8. Scheda del fumetto

Ogni fumetto (edizione) deve avere una propria scheda, punto di accesso a tutte le informazioni e a tutte le operazioni su quella edizione e sulle sue copie.

## 8.1 Informazioni bibliografiche

- cover;
- titolo;
- serie;
- numero;
- volume;
- editore;
- data;
- lingua;
- ISBN/UPC;
- autori;
- descrizione;
- classificazione.

## 8.2 Informazioni personali

- posseduto;
- numero di copie;
- prezzo di acquisto;
- data di acquisto;
- negozio/venditore;
- stato di conservazione;
- posizione fisica;
- note personali.

## 8.3 Stato

Possibili valori:

- Da leggere
- In lettura
- Letto
- Da rileggere
- Prestato
- Venduto
- Mancante

## 8.4 Operazioni disponibili dalla scheda

Oltre alla sola visualizzazione, la scheda deve permettere:

**Modifica**

- modificare qualsiasi campo bibliografico e personale (§8.1, §8.2);
- correggere manualmente i dati proposti dall'AI anche dopo il salvataggio, non solo in fase di conferma del candidato (§6.3).

**Gestione delle copie**

- aggiungere una nuova copia alla stessa edizione (§8.5);
- modificare condizione, prezzo, data di acquisto, venditore e posizione di ogni singola copia;
- cambiare lo stato di una copia (§8.3);
- rimuovere una singola copia, mantenendo l'edizione se restano altre copie.

**Cancellazione**

- eliminare una singola copia;
- eliminare l'intera edizione (tutte le copie), con richiesta di conferma esplicita se sono presenti più copie o dati personali già inseriti (prezzo, note, ...);
- l'app deve avvisare chiaramente prima di un'eliminazione, in quanto non è garantito poterla annullare.

**Offerte**

- cercare Offerte sul web per l'edizione (§37).

## 8.5 Gestione delle copie

Il modello dati deve distinguere il **fumetto/edizione** dalla **copia fisica**.

Esempio:

```text
Spider-Man #42
        │
        ├── Copia 1
        │   ├── acquistata: 2024
        │   ├── prezzo: €5
        │   └── condizione: VG
        │
        └── Copia 2
            ├── acquistata: 2026
            ├── prezzo: €12
            └── condizione: NM
```

Questo permette di gestire correttamente i duplicati.

## 8.6 Condizione del fumetto

Deve essere possibile selezionare una condizione standardizzata.

Esempio:

- Mint;
- Near Mint;
- Very Fine;
- Fine;
- Very Good;
- Good;
- Fair;
- Poor.

L'utente può anche aggiungere una valutazione personale.

In una fase successiva l'AI potrebbe stimare automaticamente la condizione della copia a partire dalle fotografie, ma questa funzione deve essere considerata **sperimentale** e non sostitutiva della valutazione del collezionista.

---

# 9. Organizzazione della collezione

La schermata "Collezione" è la vista di sfoglio del catalogo: una voce fissa della navigazione principale (accanto a Dashboard, Scansione, Cerca, Impostazioni) che mostra tutte le Edizioni possedute in una griglia di copertine, filtrabile e ordinabile. Dalla Dashboard, i punti di accesso con un intento esplicito (es. "aggiunti nel mese corrente") aprono la Collezione già pre-filtrata di conseguenza; aperta senza un intento, mostra l'intero catalogo.

L'utente deve poter filtrare e ordinare i fumetti attraverso:

- serie (incluse le edizioni senza serie, come valore filtrabile a parte);
- editore;
- autore;
- personaggio;
- genere;
- lingua;
- anno;
- formato;
- stato di lettura;
- condizione;
- posizione;
- tag personalizzati.

I filtri attivi restano visibili come chip rimovibili sotto l'intestazione; un pannello dedicato permette di comporne di nuovi e di scegliere l'ordinamento (di default per titolo). Ogni card mostra copertina, titolo, numero ed eventuale indicatore di copie duplicate; toccarla apre la Scheda del fumetto (§8). Se il catalogo non contiene fumetti, la schermata invita a scansionare il primo; se un filtro non produce risultati, invita a rimuoverlo.

Esempio:

> Collezione — 42 di 187 fumetti
> Filtri attivi: Serie: Batman × · Formato: Spillato ×
> [griglia di copertine]

---

# 10. Ricerca

L'unica funzione di ricerca **nella collezione** è l'**Assistente**: un'interfaccia conversazionale (testo o voce), raggiungibile esclusivamente dalla voce "Cerca" della bottom nav, che ospita anche la ricerca di Offerte sul web (§37) in una sezione distinta — non esiste una schermata di ricerca a campi separata, né un pulsante/schermo AI distinto altrove (in particolare il pulsante AI in alto a destra sulla Dashboard è eliminato, senza sostituto). Fonde in sé quello che nelle versioni precedenti di questo documento era descritto separatamente come §14 "AI Assistant" — vedi [Mappa — Ricerca conversazionale e Assistente](https://github.com/saviogiordano/MyComicBrain/issues/118).

L'Assistente deve poter rispondere a richieste sia di filtro puntuale sia di analisi/aggregazione sulla collezione, operando sempre sui dati reali dell'utente — non deve mai inventare informazioni mancanti. Copre almeno la ricerca per:

- titolo;
- numero;
- autore;
- editore;
- personaggio;
- ISBN;
- serie;
- tag;
- testo libero.

Esempi:

> "Batman numeri 1-50 che mi mancano"

> "Quali numeri di Dylan Dog mi mancano?"

> "Quanti fumetti Marvel ho?"

> "Quali sono le serie quasi complete?"

> "Trova i duplicati."

Essendo un'interfaccia conversazionale mediata da un modello linguistico, l'Assistente richiede in generale una connessione attiva (o un Provider AI Testuale Locale raggiungibile in rete — vedi §12): a differenza della ricerca a campi della versione precedente di questo documento, non è garantito un funzionamento offline (vedi §19 Offline mode).

La conversazione è multi-turno (l'Assistente mantiene il contesto degli scambi precedenti) ed è persistita: un'unica conversazione continua, che sopravvive alla chiusura dell'app e non ha scadenza automatica — nessun concetto di "nuova conversazione" o cronologia di più conversazioni distinte. L'utente può cancellarla esplicitamente in qualsiasi momento (azione dedicata, indipendente dall'eliminazione dell'account — vedi §20 Privacy); la cancellazione svuota l'intera conversazione, mai singoli messaggi. Deciso su [Memoria conversazionale e persistenza della cronologia chat dell'Assistente](https://github.com/saviogiordano/MyComicBrain/issues/122).

---

# 11. Serie e numeri mancanti

Una funzionalità importante è la gestione delle serie.

Esempio:

```text
The Amazing Spider-Man

Posseduti:
#1 ✓
#2 ✓
#3 ✓
#4 ✗
#5 ✓
#6 ✓
#7 ✗

Mancano:
#4
#7
```

L'app deve poter calcolare automaticamente:

- numeri posseduti;
- numeri mancanti;
- numeri duplicati;
- percentuale di completamento.

Da un numero mancante si possono cercare Offerte sul web (§37.2).

---

# 12. Impostazioni

L'app deve fornire una schermata di impostazioni personalizzate che permetta all'utente di configurare i provider esterni usati dall'AI e dal recupero metadati, senza dover modificare la build dell'app.

## AI abilitata

Un interruttore abilita o disabilita tutta l'AI dell'app (Analisi Copertina e Assistente). È una preferenza del dispositivo ed è **disabilitato di default**.

A ogni accensione un avviso dice che cosa si invia (foto delle cover, domande all'Assistente e parti della collezione) e a chi, con "Accetta e abilita" e "Non ora": è il consenso richiesto da §20. Spegnere l'AI lo revoca. Chi l'aveva accesa prima che l'avviso esistesse la ritrova spenta.

Da disabilitato:

- le sezioni Provider AI non sono visibili; le configurazioni restano salvate e tornano attive riabilitando l'AI;
- la Scansione non passa dal riconoscimento (§6): nel riepilogo ogni riga è "Da compilare" e apre l'inserimento manuale (§6.3), con la foto come cover;
- le Scansioni con un'Analisi Copertina già completata restano confermabili, senza poterla rieseguire;
- le Scansioni in attesa di riconoscimento restano ferme e si possono compilare a mano; riabilitando l'AI riprendono;
- la voce Cerca resta visibile, ma l'Assistente (§10) è bloccato e rimanda alle Impostazioni: l'app non offre altre ricerche nella collezione. La sezione "Offerte" della stessa voce (§37) funziona normalmente;
- il Tutorial di inserimento (§5.2) descrive la compilazione a mano e si chiude sulla tappa del riepilogo.

## Provider AI

Il Provider AI **non è un'unica selezione**: l'app distingue due ruoli indipendenti, ciascuno configurabile separatamente, per ottimizzare costo e latenza delle chiamate in base al tipo di richiesta (vedi [ADR-0001](../docs/adr/0001-provider-ai-visivo-testuale-separati.md)):

- **Provider AI Visivo** — usato dall'Analisi Copertina (§6): richiede un modello capace di computer vision e structured output;
- **Provider AI Testuale** — usato dall'Assistente (§10): comprensione del linguaggio naturale e orchestrazione delle richieste sui dati locali, senza bisogno di capacità di visione — può quindi usare un modello più economico, anche di un brand diverso da quello Visivo.

Per ciascuno dei due ruoli, indipendentemente:

- provider: OpenAI, Claude, OpenRouter, locale (LLM self-hosted);
- API key del provider selezionato;
- modello LLM da utilizzare (dipende dal provider scelto);
- URL dell'API, richiesto solo quando il provider è locale.

I due ruoli possono condividere lo stesso brand o differire liberamente (es. Visivo su un provider cloud, Testuale su un provider locale). Alla prima configurazione, entrambi i ruoli partono dalla stessa impostazione (nessuno dei due richiede una configurazione separata per iniziare a funzionare).

## Provider database fumetti

- provider dei metadati bibliografici (default: ComicVine);
- API key del provider selezionato.

Le impostazioni sostituiscono, per l'utente finale, la configurazione oggi fissata a build-time (vedi §6.4). L'app deve continuare a funzionare senza richiedere una nuova build ogni volta che l'utente cambia provider o chiave.

Esempio:

```text
Impostazioni

Provider AI Visivo: [ Claude ▾ ]
API key: ••••••••••••
Modello: [ claude-sonnet-4.5 ▾ ]

Provider AI Testuale: [ Claude ▾ ]
API key: ••••••••••••
Modello: [ claude-haiku-4.5 ▾ ]

Provider fumetti: [ ComicVine ▾ ]
API key: ••••••••••••
```

Le chiavi API sono dati sensibili e devono essere conservate in modo sicuro sul device (vedi §27 Sicurezza).

## Offerte

- "Condizioni delle Offerte": permette di rileggere e revocare le condizioni accettate per cercare Offerte (§37.8). Le fonti non richiedono configurazione.

## Aiuto

- "Come aggiungere un fumetto": riapre per intero il Tutorial di inserimento (§5.2).

---

# 13. Rilevamento duplicati

Durante una nuova scansione il sistema deve verificare se l'edizione è già presente.

Esempio:

> ⚠️ Questo fumetto sembra già presente nella tua collezione.

```text
Spider-Man #42
Marvel — 2019

Possiedi già 2 copie.
```

L'utente può scegliere:

- aggiungi nuova copia;
- annulla;
- salva comunque come nuova edizione.

---

# 14. Statistiche

Dashboard statistiche:

- totale fumetti;
- totale copie;
- totale serie;
- serie complete;
- serie incomplete;
- distribuzione per editore;
- distribuzione per anno;
- distribuzione per genere;
- distribuzione per lingua;
- numero di duplicati;
- valore di acquisto totale;
- valore stimato, se disponibile (§35) — non ancora implementato in questa schermata: §35 copre solo l'aggregato in Dashboard, Statistiche resta un placeholder.

---

# 15. Posizione fisica

L'utente deve poter indicare dove è conservato ogni fumetto.

Struttura consigliata:

```text
Casa
 └── Studio
      └── Libreria 2
           └── Scaffale 4
                └── Box 03
```

La posizione deve essere ricercabile.

---

# 16. Importazione ed esportazione

L'app deve supportare:

### Import

- CSV;
- Excel;
- JSON;
- eventualmente database di altre applicazioni.

### Export

- CSV;
- Excel;
- JSON;
- PDF/catalogo stampabile.

---

# 17. Gestione multiutente

L'app deve supportare più utenti, sia come profili indipendenti sullo stesso dispositivo sia come collaboratori su una collezione condivisa.

## 17.1 Profili multipli sullo stesso dispositivo

Più utenti possono usare la stessa installazione dell'app, ciascuno con un proprio account e una propria collezione, completamente separati e privati l'uno dall'altro salvo condivisione esplicita (§17.2).

Requisiti:

- switch rapido tra profili, senza dover disinstallare/reinstallare l'app;
- ogni profilo ha le proprie impostazioni (§12: provider AI, chiavi API, provider database fumetti);
- nessuna visibilità incrociata dei dati (collezione, conversazione con l'Assistente, impostazioni) tra profili diversi sullo stesso dispositivo;
- il logout di un profilo non deve cancellare i dati locali/offline degli altri profili presenti sul dispositivo.

## 17.2 Collezioni condivise

Il proprietario di una collezione può invitare altri account a collaborare sulla stessa collezione (es. coppia di collezionisti, famiglia).

Ruoli disponibili:

- **Proprietario**: gestione completa della collezione, incluso invitare/rimuovere collaboratori ed eliminare la collezione;
- **Editor**: può aggiungere, modificare ed eliminare fumetti e copie (§8), ma non gestisce i collaboratori;
- **Visualizzatore**: accesso in sola lettura alla collezione.

Requisiti:

- invito tramite email o codice/link condivisibile;
- l'invitato può accettare o rifiutare l'invito;
- un collaboratore può lasciare una collezione condivisa in autonomia, in qualsiasi momento;
- le modifiche di un collaboratore devono essere visibili agli altri dopo la sincronizzazione (§18);
- ogni modifica alla collezione deve essere tracciata con autore e timestamp, coerentemente con l'audit delle modifiche richiesto in §27 Sicurezza.

Esempio:

```text
Collezione di Marco

Marco       — Proprietario
Giulia      — Editor
Luca        — Visualizzatore
```

## 17.3 Isolamento e permessi

- ogni operazione sulla collezione deve verificare che l'utente che la richiede abbia il ruolo necessario;
- il modello dati (§22) deve poter associare una collezione a più utenti con ruoli distinti, non solo a un singolo proprietario;
- l'eliminazione dell'account di un collaboratore (§20 Privacy) rimuove i suoi permessi sulla collezione condivisa, ma non elimina la collezione né i dati inseriti dagli altri collaboratori.

## 17.4 Modalità locale e migrazione dei dati

L'app resta completamente usabile senza account (Modalità locale, vedi `CONTEXT.md`): scansione e catalogazione funzionano su drift/sqlite locale, senza mai richiedere l'autenticazione. Decisione e motivazione complete in [ADR-0005](docs/adr/0005-migrazione-dati-drift-supabase.md) (ticket [#155](https://github.com/saviogiordano/MyComicBrain/issues/155)).

Requisiti:

- qualunque autenticazione su un device (creazione di un account nuovo o login su uno esistente) con dati ancora in Modalità locale mostra un prompt esplicito di importazione (default "sì", rifiutabile — scarta i dati locali di quel device);
- se l'account è nuovo, i dati locali migrano nella Collezione appena creata; se l'account esiste già (login da un altro device), i dati locali si uniscono (merge) alla Collezione remota esistente, senza deduplica automatica;
- solo il primo account creato su un device eredita i suoi dati locali: un secondo Profilo (§17.1) creato sullo stesso device parte con una Collezione vuota;
- migrano il catalogo confermato (Opere/Edizioni/Copie/Serie/Creator/Personaggi/Tag) e le Scansioni/Analisi Copertina/Identificazione/Candidati non ancora risolti in una Copia, comprese le immagini (caricate su Supabase Storage); la Conversazione con l'Assistente non migra;
- migrano anche le Offerte preferite (§37.7), senza doppioni dello stesso annuncio;
- a migrazione riuscita, i dati della Modalità locale vengono svuotati: da quel momento il Profilo lavora sulla propria Replica locale, sincronizzata con Supabase (§18/§19, [ADR-0008](docs/adr/0008-replica-locale-e-sincronizzazione.md));
- un errore di migrazione blocca l'accesso pieno all'account finché l'utente non completa un nuovo tentativo (mai un fallimento silenzioso in background).

---

# 18. Sincronizzazione

La collezione deve essere sincronizzata tra:

- smartphone;
- tablet;
- web app.

Il sistema deve supportare:

- account utente;
- backup automatico;
- sincronizzazione cloud;
- recupero dati dopo reinstallazione.

---

# 19. Offline mode

Le funzioni fondamentali devono essere utilizzabili offline:

- visualizzazione collezione;
- modifica;
- aggiunta manuale;
- visualizzazione delle cover.

La ricerca (§10, l'Assistente conversazionale) **non** rientra in questo elenco: richiede in generale una connessione attiva verso il Provider AI Testuale configurato (o un provider Locale raggiungibile in rete) — non esiste più un percorso di ricerca deterministico che funzioni del tutto offline.

Le funzioni AI e il recupero dei metadati possono richiedere connessione. La ricerca di Offerte (§37) la richiede sempre; senza rete, le Offerte preferite mostrano solo i dati conservati.

Le operazioni effettuate offline devono essere sincronizzate successivamente.

Questo requisito riguarda i Profili già autenticati, distinto dalla Modalità locale di §17.4 che copre l'uso *prima* di qualunque autenticazione. Ogni Profilo autenticato lavora su una Replica locale della propria Collezione: senza rete si vedono collezione e cover, si modifica, si aggiunge a mano e si scattano Scansioni, analizzate al ritorno della rete dal device che le ha scattate. I conflitti si risolvono campo per campo (vince l'ultima modifica fatta) e l'eliminazione prevale. Il logout cancella la Replica, avvisando se ci sono modifiche non sincronizzate. Architettura in [ADR-0008](docs/adr/0008-replica-locale-e-sincronizzazione.md).

---

# 20. Privacy

L'utente deve avere il controllo sulle proprie fotografie e sui propri dati.

Requisiti:

- consenso esplicito all'invio di immagini, domande e dati della collezione al Provider AI (§12);
- nome e Profilo visibili solo a chi condivide una Collezione con l'utente; l'email non fa mai da nome;
- possibilità di eliminare le fotografie;
- possibilità di cancellare la cronologia della conversazione con l'Assistente (§10), azione dedicata indipendente dall'eliminazione dell'account (che comunque la include);
- possibilità di eliminare completamente l'account;
- esportazione dei propri dati;
- cifratura dei dati sensibili;
- gestione GDPR;
- informativa sul trattamento dei dati, compresi quelli usati per cercare Offerte (§37.8);
- possibilità di scegliere se conservare o meno le immagini originali.

Per utenti europei sarebbe inoltre opportuno prevedere una configurazione dell'infrastruttura che consenta, quando supportato dal provider, di mantenere elaborazione e storage nell'UE.

---

# 21. Architettura tecnica

Nessun backend API custom: l'app Flutter parla direttamente a Supabase (Postgres + Auth) via SDK, con autorizzazione enforced da Row Level Security. Le funzioni Postgres `SECURITY DEFINER` e le Supabase Edge Function coprono la logica che RLS da sola non esprime (es. inviti a una collezione condivisa, audit trail) — restano dentro il progetto Supabase, senza un servizio ospitato a parte. Decisione e motivazione: [ADR-0003](docs/adr/0003-accesso-diretto-a-supabase-senza-backend-custom.md). L'unico segreto condiviso è la chiave eBay per la ricerca di Offerte (§37.1), custodito in una Edge Function: [ADR-0009](adr/0009-fonti-di-offerte-e-chiave-ebay-in-edge-function.md).

```text
                MOBILE / WEB APP
                       │
                       ▼
              SUPABASE (Postgres + Auth)
              RLS · RPC/Edge Function
                       │
                       ▼
              (chiamate dirette dal client,
               con le proprie chiavi API)
                       │
              ┌────────┼─────────┐
              ▼        ▼         ▼
             OCR    Vision AI   LLM
              │        │         │
              └────────┼─────────┘
                       ▼
                Recognition Engine
                       │
                       ▼
               Metadata Aggregator
                       │
            ┌──────────┼──────────┐
            ▼          ▼          ▼
         Provider    Provider    Provider
```

---

# 22. Modello dati principale

## Comic

```text
id
title
original_title
series_id
issue_number
volume
publisher
publication_date
language
country
isbn
ean
upc
description
page_count
format
cover_url
cover_image
created_at
updated_at
```

## Series

```text
id
name
publisher
language
start_year
end_year
description
```

## Creator

```text
id
name
role
```

## ComicCreator

```text
comic_id
creator_id
role
```

## PhysicalCopy

```text
id
comic_id
condition
purchase_price
purchase_date
seller
location_id
status
notes
```

## Collection

Un utente possiede esattamente una Collection, creata automaticamente alla registrazione; l'appartenenza multiutente con ruoli (§17.2/§17.3) passa da una tabella di giunzione `collection_members` (`collection_id`, `user_id`, `role`), non da una colonna `user_id` singola su `Collection`. Schema Postgres + RLS completo, inviti e audit trail: [ADR-0004](docs/adr/0004-schema-postgres-rls-collezioni-condivise.md).

```text
id
name
```

## Location

```text
id
user_id
name
parent_id
```

## Scan

```text
id
user_id
image
ocr_text
recognition_status
confidence
created_at
```

## RecognitionCandidate

```text
id
scan_id
comic_id
provider
confidence
matched_fields
```

---

# 23. Requisiti AI

Il sistema AI deve:

1. ricevere la fotografia;
2. verificare che sia una cover di fumetto;
3. correggere/normalizzare l'immagine;
4. estrarre il testo;
5. identificare gli elementi significativi;
6. generare possibili identificazioni;
7. interrogare le fonti metadata;
8. confrontare i risultati;
9. calcolare un punteggio di affidabilità;
10. presentare i risultati all'utente;
11. non salvare automaticamente dati con bassa affidabilità.

### Soglie indicative

**> 95%**

Salvataggio rapido possibile, previa conferma.

**80–95%**

Richiedere conferma esplicita.

**< 80%**

Mostrare più candidati e richiedere intervento manuale.

Le soglie dovranno essere calibrate con dati reali durante il beta testing.

---

# 24. Learning loop

Il sistema deve poter imparare dalle correzioni dell'utente.

Esempio:

AI:

> Spider-Man #42 — 92%

Utente:

> No, è Spider-Man #42 Variant Edition.

Il sistema registra la correzione per migliorare:

- ranking dei risultati;
- riconoscimento delle variant;
- associazione cover → edizione;
- gestione degli editori locali.

Importante: il sistema deve distinguere tra apprendimento globale del modello e semplice personalizzazione della collezione dell'utente.

---

# 25. Gestione degli errori

L'app deve gestire:

- cover non riconosciuta;
- fotografia sfocata;
- cover parzialmente visibile;
- più fumetti nella stessa fotografia;
- dati discordanti tra fonti;
- nessun risultato;
- più risultati con stessa probabilità;
- API esterne non disponibili;
- connessione assente.

Esempio:

> Non riesco a identificare con sufficiente sicurezza questo fumetto.

Azioni:

**[ Riprova foto ]**

**[ Cerca manualmente ]**

**[ Inserisci dati ]**

## Assistente (§10)

L'Assistente gestisce separatamente gli errori del flusso conversazionale, distinti dagli scenari di scansione sopra — assenza di configurazione del Provider AI Testuale è coperta a parte (§10, stato bloccante):

- provider AI Testuale irraggiungibile (nessuna connessione);
- provider AI Testuale che risponde con un errore (chiave non valida, quota esaurita, risposta inattesa);
- query dell'utente non interpretabile o senza un tool call corrispondente disponibile.

In tutti i casi il messaggio appare come un Messaggio di sistema nella Conversazione (persistito con la cronologia, mai un dialogo separato) e non è previsto alcun retry automatico né un'azione dedicata di "riprova" — l'utente reinvia semplicemente il messaggio, stesso principio già in uso per Analisi Copertina e Identificazione.

Esempi:

> Connessione assente. Riprova quando sei di nuovo online.

> Il Provider AI Testuale non risponde correttamente. Verifica la configurazione in Impostazioni.
>
> **[ Vai a Impostazioni ]**

> Non sono riuscito a trovare questa informazione nella tua collezione. Puoi provare a riformulare?

Un'ultima categoria non è un errore ma un avviso informativo con la stessa superficie (Messaggio di sistema in chat): quando lo speech-to-text ricade sul riconoscimento in rete invece che on-device (Android, sotto API 31 o senza modello scaricato), l'Assistente lo segnala esplicitamente prima del testo trascritto:

> Ho usato il riconoscimento vocale in rete perché quello offline non è disponibile sul tuo dispositivo.

Deciso su [Gestione errori dell'Assistente (provider irraggiungibile, query non interpretabile)](https://github.com/saviogiordano/MyComicBrain/issues/124).

## Offerte (§37)

Stati ed errori della ricerca di Offerte sono in §37.6, quelli delle Offerte preferite in §37.7.

---

# 26. Performance

Obiettivi MVP:

- apertura schermate principali < 2 secondi;
- ricerca locale praticamente istantanea;
- preview della fotografia immediata;
- feedback visivo durante l'elaborazione AI;
- processo di riconoscimento percepito come asincrono;
- possibilità di mettere in coda più scansioni.

Per l'inserimento massivo è consigliato un sistema di elaborazione batch:

```text
Scan 1 → processing
Scan 2 → processing
Scan 3 → waiting
Scan 4 → waiting
```

---

# 27. Sicurezza

Il backend deve prevedere:

- autenticazione sicura;
- gestione sessioni/token;
- autorizzazione per collezione;
- isolamento dei dati tra utenti;
- cifratura in transito;
- cifratura dei dati sensibili;
- rate limiting;
- logging;
- audit delle modifiche;
- backup automatici.

---

# 28. MVP

Per la prima versione eviterei di implementare tutto.

### MVP consigliato

**1. Account**

- registrazione;
- login;
- profilo.

**2. Collezione**

- lista fumetti;
- ricerca;
- filtri;
- scheda fumetto.

**3. Scanner AI**

- fotocamera;
- acquisizione cover;
- OCR;
- riconoscimento;
- ricerca metadata.

**4. Conferma**

- risultati AI;
- modifica dati;
- salvataggio.

**5. Organizzazione**

- serie;
- numeri;
- tag;
- stato;
- posizione.

**6. Duplicati**

- rilevamento copie già presenti.

**7. Backup**

- sincronizzazione cloud.

---

# 29. Funzioni per la versione 2

Dopo aver validato il flusso principale:

- scansione batch;
- riconoscimento automatico di più fumetti;
- serie mancanti;
- statistiche avanzate;
- import CSV/Excel;
- export;
- gestione prestiti;
- notifiche;
- wishlist;
- ricerca di fumetti mancanti — specificata in §37 come ricerca di Offerte sul web;
- integrazione con marketplace (acquisto/vendita tramite provider) — resta idea distinta, non specificata da §35; lo scambio fra utenti senza aspetti economici è specificato in §36;
- valutazione economica — specificata in §35, non più una semplice idea di v2;
- stima della condizione tramite AI.

---

# 30. Funzioni avanzate future

## Riconoscimento della variant

L'AI deve distinguere:

```text
Spider-Man #1
Standard Cover

Spider-Man #1
Variant Cover A

Spider-Man #1
Variant Cover B
```

## Riconoscimento dell'edizione

La stessa storia può avere:

- prima edizione;
- ristampa;
- nuova numerazione;
- edizione italiana;
- edizione USA;
- variant;
- collected edition.

Il database deve quindi trattare **edizione** e **storia/opera** come concetti distinti.

---

# 31. Requisito fondamentale: separare opera, edizione e copia

Questa è una scelta architetturale molto importante.

Il modello dovrebbe essere:

```text
OPERA
  │
  ├── EDIZIONE ITALIANA
  │       │
  │       ├── COPIA 1
  │       └── COPIA 2
  │
  └── EDIZIONE USA
          │
          └── COPIA 1
```

In questo modo l'app non considera erroneamente due versioni diverse dello stesso fumetto come duplicati.

---

# 32. Criteri di successo del prodotto

Il progetto può essere considerato riuscito se un utente riesce a:

**1. prendere un fumetto dalla libreria**

↓

**2. fotografarlo**

↓

**3. ottenere automaticamente una proposta corretta**

↓

**4. confermare**

↓

**5. vedere immediatamente il fumetto nella propria collezione**

in meno di **30 secondi** nella maggioranza dei casi.

Il KPI principale dell'MVP dovrebbe quindi essere:

> **% di fumetti correttamente catalogati con una sola scansione e una sola conferma dell'utente.**

Altri KPI:

- tempo medio di catalogazione;
- accuratezza del riconoscimento;
- % di risultati corretti;
- % di inserimenti manuali;
- numero medio di fumetti catalogati per sessione;
- tasso di correzione dei metadati;
- utilizzo della scansione rispetto all'inserimento manuale.

---

# 33. Priorità delle funzionalità

| Funzionalità | Priorità |
|---|---|
| Catalogo personale | P0 |
| Scheda fumetto | P0 |
| Fotocamera/scansione cover | P0 |
| OCR | P0 |
| Riconoscimento AI | P0 |
| Recupero metadati | P0 |
| Conferma risultato AI | P0 |
| Ricerca | P0 |
| Serie | P0 |
| Gestione copie | P1 |
| Duplicati | P1 |
| Tag | P1 |
| Posizione fisica | P1 |
| Import/export | P1 |
| Statistiche | P1 |
| Impostazioni | P1 |
| Scansione batch | P2 |
| Stima valore (§35) | P2 |
| Offerte (§37) | P2 |
| Valutazione condition tramite AI | P3 |
| Scambio fumetti (§36) | P3 |
| Marketplace (acquisto/vendita) | P3 |

---

# 34. Principio UX principale

L'app non dovrebbe sembrare un database da compilare.

Dovrebbe sembrare uno **scanner intelligente per collezionisti**.

Il percorso ideale è:

> **"Fammi vedere il fumetto."**

> 📷

> **"Credo sia questo."**

> 🧠

> **"Confermi?"**

> ✓

> **"Aggiunto alla tua collezione."**

---

# 35. Valore stimato

Consolida in un'unica sezione le menzioni sparse di "valore stimato"/"valutazione economica" già presenti in §4.1, §14, §29 e §33 (deciso su [Mappa — Valore stimato del fumetto tramite API di pricing](https://github.com/saviogiordano/MyComicBrain/issues/157)).

Il Valore stimato è il valore di mercato indicativo di una **Copia** (non dell'Edizione: due Copie della stessa Edizione hanno ciascuna il proprio Valore stimato), calcolato tramite un servizio esterno di pricing interrogato per titolo + numero + editore dell'Edizione, modulato dalla Condizione della Copia (§8.6) quando impostata dall'utente. Se la Condizione non è impostata, si assume **Very Fine** come riferimento — un valore singolo, non un range. Il valore è sempre convertito e mostrato in **EUR**, indipendentemente dalla valuta nativa della fonte. Distinto dal "prezzo di acquisto" (§8.2), che è un dato personale sul costo effettivamente sostenuto, non una stima di mercato — vedi anche `CONTEXT.md`.

## 35.1 Provider di valutazione

Nuovo ruolo "Provider valutazione" in Impostazioni (§12), con lo stesso pattern grafico semplice già usato per "Provider fumetti" (non il pattern a dropdown multi-brand di Provider AI Visivo/Testuale, perché oggi esiste un solo provider praticabile): un campo Provider (oggi solo **PriceCharting**, l'unico servizio con un'API self-serve reale — vedi ADR-0006) e un campo API key.

Se il provider non è configurato, non è uno stato bloccante: ovunque comparirebbe il Valore stimato si mostra un placeholder/invito a configurarlo in Impostazioni, senza impedire l'uso del resto dell'app.

## 35.2 Condizione e copertura

Mapping fisso e non configurabile, per nome, fra la Condizione (§8.6) e la scala di grading numerica CGC/Overstreet usata dalla fonte:

| Condizione | Grado di riferimento |
|---|---|
| Mint | 9.9–10 |
| Near Mint | 9.2–9.8 |
| Very Fine (anche default se Condizione non impostata) | 7.5–9.0 |
| Fine | 5.5–7.0 |
| Very Good | 3.5–5.0 |
| Good | 2.0–3.0 |
| Fair | 1.0–1.5 |
| Poor | 0.5 |

Se l'Edizione (o la variant specifica) non è coperta dalla fonte, il Valore stimato di quella Copia è "non disponibile" — stesso principio non bloccante del provider non configurato. Nessun fallback automatico a un'altra edizione/variant della stessa Opera: mostrerebbe un prezzo non pertinente come se fosse accurato.

## 35.3 Innesco del calcolo

Il Valore stimato è un campo **persistito** per Copia, non ricalcolato dal vivo a ogni visualizzazione. Si (ri)calcola:

- automaticamente alla **creazione** della Copia;
- automaticamente a ogni salvataggio che **modifica la Condizione** di una Copia esistente (la Condizione modula direttamente il valore: non ricalcolare sarebbe attivamente sbagliato, non solo datato);
- su **azione manuale** "Aggiorna valore stimato" nella Scheda (§8.4), che serve sia da refresh volontario che da retry esplicito sugli errori transitori (§35.4).

Nessun refresh periodico in background: nessun altro flusso dell'app usa polling/cron, e un job periodico su tutta la collezione moltiplicherebbe le chiamate a un'API a pagamento senza un bisogno espresso. Per lo stesso motivo, l'importazione massiva (§16) non innesca il calcolo riga per riga — le Copie importate restano valutabili singolarmente con l'azione manuale.

La chiamata al provider è **asincrona**: mentre attende la risposta, la Scheda mostra uno stato "Calcolo in corso" senza bloccare l'utente, stesso pattern già in uso per le altre chiamate esterne (Analisi Copertina, Identificazione, §6). Il valore mostrato è accompagnato da un timestamp discreto ("Aggiornato il...") — non essendoci refresh periodico, l'utente deve poter giudicare se vale la pena premere il refresh manuale. Nessuna logica di scadenza/invalidazione automatica.

## 35.4 Stati ed errori

Coerentemente con la Gestione degli errori generale (§25), tre stati sono visivamente distinti nella Scheda:

- **Non disponibile**: provider non configurato (§35.1) o Edizione/variant non coperta (§35.2). Placeholder permanente, non bloccante, nessuna azione di retry dedicata — si ritenta solo al prossimo trigger naturale (§35.3), nessuna cache negativa permanente.
- **Errore transitorio**: chiamata al provider fallita (rete, timeout, errore HTTP) o quota/rate-limit superata. Comunica che il dato potrebbe esistere ma non è stato ottenuto ora; l'azione manuale "Aggiorna valore stimato" funge da retry esplicito — nessun retry automatico, stesso principio già in uso per l'Assistente (§10/§25).
- **Completato**: valore disponibile, con il timestamp di cui sopra.

## 35.5 Aggregazione in Dashboard

"Valore stimato della collezione": somma dei Valori stimati delle Copie con `status` posseduta o prestata (stesso criterio di Copia posseduta usato ovunque nell'app — venduta/persa escluse), limitata alle Copie con un valore disponibile. Mostrata in Dashboard (§4.1) come elemento dedicato, distinto dalla griglia KPI fissa a 6 celle, con una nota esplicita di copertura parziale quando non tutte le Copie hanno un valore (es. "Valore stimato: €4.230 — calcolato su 112 di 130 copie").

L'aggregato equivalente in Statistiche (§14) resta fuori scope finché quella schermata, oggi un placeholder, non viene costruita come sforzo separato.

## Fuori scope

- Integrazione con marketplace (acquisto/vendita) — resta idea distinta (§29), non specificata qui. Lo scambio fra utenti senza aspetti economici è in §36.
- Storico/andamento del valore nel tempo (grafico trend) — richiede persistenza di snapshot periodici, sforzo separato non richiesto dalla richiesta originale.

Questa semplicità deve essere il principale criterio di progettazione del prodotto.

---

# 36. Scambio fumetti

Lo Scambio fumetti permette a un utente di cercare e consultare le Copie "In vendita" (vedi `CONTEXT.md`) di altri utenti e di inviare loro una **proposta di scambio**, con un canale di messaggi dedicato per accordarsi sui dettagli. L'app mette in contatto gli utenti e traccia l'esito della proposta, ma **non gestisce alcun aspetto economico**: nessun pagamento, nessun provider di pagamento, nessuna commissione, nessuna gestione di spedizioni o garanzie. Lo scambio fisico avviene fuori dall'app, sotto la responsabilità degli utenti coinvolti.

Si tratta di una funzione distinta dall'integrazione con un marketplace (acquisto/vendita tramite provider, §29), che resta un'idea separata e non specificata.

Richiede un account autenticato e una connessione attiva: non è disponibile in Modalità locale (§17.4) né offline (§19).

## 36.1 Pubblicazione delle copie "In vendita"

Oggi il flag "In vendita" di una Copia è un'intenzione privata del proprietario. Renderla visibile ad altri utenti deve essere una scelta **esplicita e separata**:

- un'impostazione di Profilo "Partecipa agli scambi", disattivata di default; finché è disattivata nessuna Copia del Profilo è visibile ad altri, anche se marcata "In vendita";
- con l'impostazione attiva, sono visibili agli altri utenti solo le Copie con `inVendita = true` e `status` posseduta — una Copia prestata, venduta o persa non compare;
- togliere il flag "In vendita", cambiare lo `status` della Copia o disattivare "Partecipa agli scambi" la rimuove immediatamente dai risultati degli altri utenti;
- per ogni Copia pubblicata il proprietario può aggiungere una **nota per lo scambio** (es. "preferisco scambi con Bonelli", "solo consegna a mano"), distinta dalle note personali (§8.2).

Dati visibili agli altri utenti per ciascuna Copia pubblicata:

- dati bibliografici dell'Edizione (§8.1) e cover;
- Condizione (§8.6), se impostata;
- nota per lo scambio;
- nickname pubblico del proprietario (§36.5) e, se indicata, la sua zona (città/provincia).

Non sono mai visibili: prezzo e data di acquisto, venditore, posizione fisica, note personali, Valore stimato (§35), le altre Copie e il resto della Collezione, le fotografie delle Scansioni.

## 36.2 Ricerca delle copie di altri utenti

Una schermata dedicata nell'area Scambi permette di cercare fra le Copie pubblicate da altri utenti, con filtri strutturati:

- titolo, serie, numero;
- editore, autore, personaggio;
- Condizione minima;
- zona del proprietario.

Requisiti:

- i risultati escludono sempre le Copie dell'utente stesso (e quelle delle Collezioni condivise di cui è membro, §17.2);
- i risultati sono raggruppati per Edizione, con il numero di Copie disponibili e l'elenco dei proprietari;
- l'app evidenzia i risultati che corrispondono a **numeri mancanti** delle serie dell'utente (§11) — es. un badge "Ti manca" — e, quando esisterà, alla wishlist (§29);
- dalla scheda di un'Edizione della propria collezione o dall'elenco dei numeri mancanti di una serie (§11) è possibile aprire direttamente la ricerca Scambi prefiltrata su quell'Edizione;
- dal risultato si apre la scheda della Copia pubblicata (in sola lettura) e il profilo pubblico del proprietario, con l'elenco delle sue altre Copie pubblicate.

Questa ricerca è distinta dall'Assistente (§10), che opera solo sulla collezione dell'utente.

## 36.3 Proposta di scambio

Un utente può inviare a un altro utente una proposta composta da:

- **copie richieste**: una o più Copie pubblicate del destinatario;
- **copie offerte**: zero o più Copie dell'utente stesso, scelte fra le proprie Copie possedute (marcarle "In vendita" non è obbligatorio, ma la proposta le rende visibili al destinatario limitatamente ai dati di §36.1);
- un **messaggio** iniziale facoltativo.

Una proposta senza copie offerte è ammessa (es. "cosa ti interessa in cambio?"): la trattativa prosegue nei messaggi (§36.4).

Stati della proposta:

| Stato | Significato | Chi lo imposta |
|---|---|---|
| Inviata | in attesa di risposta | mittente, all'invio |
| Accettata | entrambi d'accordo, scambio da effettuare | destinatario |
| Rifiutata | chiusa senza accordo | destinatario |
| Ritirata | annullata prima della risposta | mittente |
| Annullata | accordo saltato dopo l'accettazione | uno dei due |
| Conclusa | scambio fisico avvenuto | conferma di entrambi |
| Non più disponibile | una copia coinvolta non è più pubblicata/posseduta | sistema |

Requisiti:

- il destinatario può rispondere con una **controproposta** (copie diverse, richieste o offerte): la proposta originale passa a Rifiutata e ne nasce una nuova a parti invertite, collegata alla precedente nello storico;
- accettare una proposta **non blocca** le Copie coinvolte: altre proposte sulle stesse Copie restano aperte, ma entrambe le parti vedono un avviso;
- quando una proposta diventa Conclusa, le altre proposte aperte che coinvolgono le stesse Copie passano a Non più disponibile;
- a proposta Conclusa l'app propone (con conferma esplicita, default "sì") di aggiornare la collezione:
  - le Copie cedute passano a `status` venduta (§8.3) e perdono il flag "In vendita";
  - per ogni Copia ricevuta viene creata una nuova Copia della stessa Edizione nella propria Collezione (§8.5), con la Condizione dichiarata dal cedente come valore iniziale, modificabile;
- l'utente ha uno storico delle proprie proposte (inviate e ricevute), filtrabile per stato.

## 36.4 Messaggi

Ogni proposta ha un proprio **thread di messaggi** fra le due parti, usato per accordarsi su modalità di consegna, verifica della condizione, eventuali conguagli concordati fuori dall'app.

Requisiti:

- non esiste una chat libera fra utenti: il thread nasce solo con una proposta e resta legato ad essa (riduce lo spam e mantiene il contesto della trattativa);
- messaggi di testo; possibilità di allegare fotografie della Copia, utili a verificarne la condizione;
- il thread resta consultabile dopo la chiusura della proposta, ma non accetta nuovi messaggi quando la proposta è Rifiutata, Ritirata o Non più disponibile;
- notifiche (push e badge in-app) per nuova proposta, cambio di stato e nuovo messaggio, disattivabili in Impostazioni (§12);
- l'app non mostra mai l'email dell'utente: i recapiti personali (indirizzo, telefono) vengono condivisi solo se gli utenti scelgono di scriverli nei messaggi.

## 36.5 Profilo pubblico

Per partecipare agli scambi l'utente imposta un profilo pubblico, distinto dai dati dell'account:

- **nickname** univoco (obbligatorio);
- avatar (facoltativo);
- zona — città/provincia (facoltativa), mai l'indirizzo.

Il profilo pubblico mostra solo nickname, avatar, zona, data di iscrizione e Copie pubblicate.

## 36.6 Sicurezza e moderazione

- un utente può **bloccare** un altro utente: non vede più le sue Copie, non riceve proposte né messaggi da lui;
- un utente può **segnalare** un altro utente, una proposta o un messaggio;
- rate limiting sull'invio di proposte e messaggi (§27);
- l'accesso ai dati è enforced da RLS (§21, ADR-0003): le Copie di altri utenti sono leggibili solo se pubblicate secondo §36.1, e solo con i campi elencati lì; proposte e messaggi sono leggibili solo dalle due parti;
- l'app mostra un avviso esplicito che non è parte dello scambio e non ne garantisce l'esito.

## 36.7 Privacy

Coerentemente con §20:

- l'esportazione dei dati include proposte e messaggi dell'utente;
- l'eliminazione dell'account rimuove profilo pubblico, Copie pubblicate e proposte aperte (che passano a Non più disponibile per l'altra parte); nei thread già esistenti i messaggi dell'utente eliminato vengono sostituiti da un segnaposto "Utente eliminato";
- disattivare "Partecipa agli scambi" nasconde subito profilo pubblico e Copie, senza cancellare lo storico delle proposte.

## 36.8 Modello dati indicativo

Da formalizzare in un ADR dedicato, coerente con lo schema Postgres + RLS di ADR-0004.

```text
PublicProfile
  user_id
  nickname
  avatar_url
  area
  trading_enabled

PhysicalCopy (campi aggiuntivi)
  trade_note

TradeProposal
  id
  from_user_id
  to_user_id
  status
  previous_proposal_id   -- controproposta
  created_at / updated_at

TradeProposalItem
  proposal_id
  physical_copy_id
  side                   -- richiesta | offerta

TradeMessage
  id
  proposal_id
  author_user_id
  text
  attachment_url
  created_at

UserBlock / UserReport
```

## Questioni aperte

- **Collezioni condivise** (§17.2): chi può pubblicare una Copia di una Collezione condivisa e a nome di chi riceve le proposte — solo il Proprietario, o anche gli Editor?
- **Prezzo indicativo**: se ammettere un campo "prezzo richiesto" sulla Copia pubblicata, pur senza gestire il pagamento, o lasciare ogni accordo economico ai messaggi.
- **Ricerca tramite Assistente**: se in futuro l'Assistente (§10) debba poter cercare anche fra le Copie pubblicate da altri ("chi ha Dylan Dog #4 in scambio?"), in deroga al principio di §10 che lo limita alla propria collezione.
- **Moderazione delle segnalazioni**: chi le gestisce e con quali strumenti, dato che non esiste un backend custom (§21).

## Fuori scope

- pagamenti, provider di pagamento, commissioni, escrow;
- spedizioni, etichette, tracciamento;
- feedback/reputazione fra utenti dopo uno scambio concluso — possibile evoluzione successiva;
- aste e offerte a tempo;
- ricerca per distanza geografica precisa (geolocalizzazione).


---

# 37. Offerte

L'app cerca sul web le **Offerte** per un fumetto (annunci di vendita attivi su siti esterni) e permette di salvarle fra le **Offerte preferite**. Il caso principale è un Numero mancante di una Serie (§11), ma si può cercare anche per un'Edizione in catalogo o per un fumetto scritto a mano.

L'app mostra l'Offerta e apre il sito: **l'acquisto avviene sempre fuori**. È una funzione distinta dal Valore stimato (§35, una stima e non qualcosa che si può comprare), dallo Scambio fumetti (§36, fra utenti dell'app) e dalla wishlist (§29, il desiderio di un fumetto a prescindere da un annuncio). I termini Offerta, Fonte di Offerte e Offerta preferita sono definiti in `CONTEXT.md`.

Principi:

- funziona senza account, in Modalità locale (§17.4) e nella build con `CLOUD_ENABLED=false`;
- è identica con AI abilitata accesa o spenta (§12), salvo l'ingresso dall'Assistente (§37.2);
- non costa nulla all'utente e non richiede configurazione;
- dà priorità a Italia e UE, con prezzi in EUR.

Deciso su [Mappa — Ricerca di Offerte sul web e Offerte preferite](https://github.com/saviogiordano/MyComicBrain/issues/248).

## 37.1 Fonti

Le Fonti di Offerte stanno dietro un'interfaccia comune: se una non risponde, l'altra funziona comunque. Motivazioni e alternative scartate in [ADR-0009](adr/0009-fonti-di-offerte-e-chiave-ebay-in-edge-function.md).

| Fonte | Accesso | Note |
|---|---|---|
| eBay (Browse API, `EBAY_IT`) | Supabase Edge Function, che custodisce la chiave dell'app | solo categoria fumetti (`category_ids=63`); aste pure escluse |
| Shopify Global Catalog | chiamata diretta dall'app, senza chiave | richiede un file di profilo pubblicato a un nostro indirizzo HTTPS |

In Impostazioni non c'è alcuna configurazione delle fonti, solo la riga sulle condizioni (§37.8).

**Edge Function eBay:**

- accetta richieste senza account, per due sole operazioni: "cerca" e "ricontrolla annuncio";
- restituisce solo i campi che l'app mostra;
- applica un limite per indirizzo IP e un tetto giornaliero sotto le 5.000 chiamate che eBay concede all'applicazione, condivise fra tutti gli utenti;
- oltre 4.000 chiamate nel giorno smette di ricontrollare le Offerte preferite e tiene il resto per le ricerche (soglia stimata, da ritoccare con l'uso);
- restituisce errori distinguibili: quota giornaliera esaurita (con l'ora di ripristino indicata da eBay), limite per IP, errore di eBay, eBay spento temporaneamente, fonte chiusa (§37.8);
- ha un interruttore lato server per spegnere eBay.

**Siti senza API** (es. Vinted, Subito): pulsanti "Cerca anche su" che aprono il sito con la ricerca già scritta. L'app non ne legge gli annunci, che quindi non sono Offerte e non si possono salvare.

## 37.2 Punti d'ingresso

| Da dove | Come |
|---|---|
| Numero mancante di una Serie (§11) | il tocco sul numero, nella griglia o nella vista a copertine, apre un foglio con il numero, "Non è nella tua collezione" e "Cerca Offerte" |
| Scheda (§8.4) | comando "Cerca Offerte" nella barra in alto |
| A mano | voce Cerca, divisa in "Assistente" e "Offerte": titolo, numero facoltativo, lingua ("Qualsiasi" all'inizio) |
| Assistente (§10) | pulsante in chat che apre la ricerca già compilata |

Il foglio di conferma evita che un tocco sbagliato consumi la quota eBay condivisa. Una Serie senza numero totale non ha Numeri mancanti: si usa la ricerca a mano.

**Assistente.** Prepara la ricerca ma non legge i risultati, quindi continua a consultare solo la collezione:

- il pulsante compare solo se l'utente chiede di trovare, cercare o comprare un fumetto, non quando chiede quali numeri gli mancano;
- un pulsante per numero, al massimo 5, in ordine di numero; oltre, l'Assistente dice quanti ne restano e aggiunge "Apri la Serie". Non esiste un "cerca tutti";
- vale anche per fumetti già posseduti o fuori dalla collezione: basta il titolo. Se corrisponde una sola Serie o Edizione si usano i suoi dati, lingua compresa; se nessuna, le parole dell'utente e la lingua "Qualsiasi", salvo che l'abbia indicata; se più d'una, l'Assistente chiede quale. Non inventa mai titolo o numero;
- il tocco avvia subito la ricerca, senza foglio di conferma;
- nella Conversazione restano solo titolo, numero, lingua ed eventuale collegamento a Edizione o Serie. Toccare il pulsante in seguito avvia una ricerca nuova; se il collegamento non esiste più, si usano titolo e numero;
- alla domanda su quali Offerte siano salvate, indica l'elenco delle Offerte preferite (§37.7) senza leggerlo.

Serve un tool aggiuntivo rispetto ai cinque di [ADR-0002](adr/0002-tool-calling-a-bassa-granularita.md): prepara il pulsante, non esegue la ricerca.

## 37.3 Che cosa si cerca

| Partenza | Testo | Lingua |
|---|---|---|
| Edizione con Serie | Serie + numero | quella dell'Edizione |
| Edizione senza Serie | titolo, più il numero se c'è | quella dell'Edizione |
| Numero mancante | Serie + numero | la più frequente fra le Edizioni della Serie |
| A mano | titolo, più il numero se c'è | quella scelta, "Qualsiasi" all'inizio |

- Con lingua ignota o "Qualsiasi" non si filtra per lingua.
- Su Shopify si aggiunge al testo "fumetto italiano" o "comic", secondo la lingua; "fumetto" se è ignota, "Qualsiasi" o un'altra. Editore e anno non entrano nel testo.
- Per un'Edizione senza numero con ISBN (978/979), su eBay si cerca anche per codice, con una seconda chiamata. Non vale per i codici degli albi da edicola.
- Per il resto si fa una chiamata per fonte: 50 risultati su eBay e 10 su Shopify, il massimo concesso senza registrazione, senza "carica altri". La schermata dice che "la migliore" vale fra gli annunci letti.
- "Modifica ricerca" corregge titolo, numero e lingua solo per quella ricerca, senza toccare Edizione o Serie.

## 37.4 Corrispondenza

Ogni annuncio riceve un esito, ricavato quasi solo dal suo titolo. Le regole a volte sbaglieranno: nel dubbio l'annuncio è "Da verificare".

| Esito | Dove si vede | Può essere "la migliore" | Si può salvare |
|---|---|---|---|
| Corrispondente | in classifica | sì | sì |
| Da verificare | sotto la classifica, con il motivo | no | sì, l'avviso resta |
| Scartato | dietro "Mostra N annunci scartati" | no | no, si apre solo sul sito |

| Aspetto | Corrispondente | Da verificare | Scartato |
|---|---|---|---|
| Titolo | tutte le parole significative | parole in più che fanno pensare a una serie affine ("Dragon Ball Super") | parole mancanti |
| Numero | esatto, in ogni forma comune (700, n.700, N°700, #700, nr 700) | più numeri plausibili ("Zenith 451 (Zagor 400)") | assente o diverso |
| Fumetto senza numero | tutte le parole del titolo | l'annuncio riporta un numero di volume | parole mancanti |
| Lingua, se nota | uguale, oppure non dichiarata (con nota) | – | ne dichiara un'altra |
| Tipo di stampa | originale; variant, con etichetta | ristampa, facsimile, replica | – |
| Lotti e "scegli il numero" | – | il numero è citato o compreso nell'intervallo | il numero non c'è |
| Articolo | albo | cofanetto, incompleto, senza copertina | carte, puzzle, poster, buste, solo copertina |

- Prezzi in lire ("L.700"), sconti ("50%"), anni, annate ("Anno IX") e "Vol. 1" della serie non contano come numero. "699.1" non equivale a "699".
- Se il numero cercato sembra un anno e l'annuncio non lo introduce con "n." o "#" ("Topolino 2000"), è Da verificare.
- Partendo da un'Edizione che è una ristampa o una variant, sono Corrispondenti gli annunci dello stesso tipo; gli altri sono Da verificare.
- Per i lotti si scrive "prezzo dell'annuncio, non del singolo albo", senza dividerlo per il numero di albi.
- L'elenco di parole che escludono un articolo è breve e sta in un solo punto del codice. Una parola presente nel titolo cercato non esclude.

## 37.5 Ordine e risultati

**La migliore** è l'Offerta corrispondente con il prezzo totale più basso, spedizione inclusa, **all'interno di ciascuna fonte**. La licenza eBay vieta di combinare i suoi contenuti con altri: niente classifica unica né riepilogo comune.

1. Le Offerte di ogni fonte sono ordinate per prezzo totale. La condizione si mostra ma non pesa sull'ordine.
2. **Spedizione ignota:** dopo tutte quelle con totale noto, per prezzo, con "+ spedizione da verificare". Su Shopify il ritiro in negozio a 0 € conta come spedizione ignota; un punto di ritiro a pagamento è una consegna. Se nessuna ha un totale noto, non si indica una migliore.
3. **Valuta diversa da EUR:** si ordina sul valore convertito e si mostra anche l'originale ("circa 12 € (13 USD)"). Senza cambio disponibile l'Offerta va in fondo, con il prezzo originale.
4. **Fuori UE (eBay):** l'Offerta resta in classifica con "Da fuori UE: possibili dazi e IVA", ma la migliore è la più economica fra quelle UE, se ce n'è una.
5. **Shopify non indica il paese:** un solo avviso per riquadro, "Paese del venditore non indicato: possibili dazi e IVA".
6. Un'asta con "Compralo subito" si considera a quel prezzo.

**Filtri**, spenti all'inizio e applicati ai risultati già scaricati: solo venditori UE (nasconde anche quelli di paese ignoto, quindi tutto Shopify, e lo dice), solo spedizione nota, nuovo/usato (nasconde anche gli annunci che non lo dichiarano). Con un filtro attivo la migliore si ricalcola fra le Offerte visibili; se i filtri nascondono tutto, il riquadro dice quante sono nascoste.

**Schermata:**

- in alto fumetto cercato, lingua, "Modifica ricerca", "Aggiorna" e i filtri;
- un riquadro separato per fonte, eBay e poi Shopify. Chiuso, mostra solo la migliore: immagine, totale in evidenza, prezzo + spedizione, titolo, venditore, paese se noto, condizione, avvisi, e i pulsanti "Salva" e "Apri su eBay" / "Apri su Shopify";
- "Vedi altre N, M da verificare" apre nel riquadro le altre Offerte, poi il gruppo "Da verificare", poi "Mostra N annunci scartati". Senza altre Offerte, il comando degli scartati è subito visibile;
- nelle altre righe il tocco apre il sito e il cuore salva. Non esiste una schermata di dettaglio;
- il sito si apre nella sua app, se installata, altrimenti nel browser;
- in fondo "Cerca anche su", in primo piano quando non c'è nessuna Offerta da mostrare.

Riferimento visivo: [prototipo](https://github.com/saviogiordano/MyComicBrain/blob/prototype/offerte-253/prototype/offerte-253/offerte.html), da aprire con `?ingressi=B&risultati=C`.

## 37.6 Stati ed errori

Ogni fonte compare appena risponde, senza aspettare l'altra. L'attesa massima è di 15 secondi per fonte.

| Stato | Quando | Riprova |
|---|---|---|
| Connessione assente | nessuna rete | quando si è di nuovo online |
| Fonte non disponibile ora | Edge Function irraggiungibile, timeout, errore della fonte, limite per IP | pulsante "Riprova" |
| Limite giornaliero raggiunto | quota eBay esaurita | nessun pulsante: "eBay torna disponibile alle 9:00", con l'ora data da eBay nel fuso dell'utente |

La causa tecnica precisa resta nei log, senza il testo cercato (§37.8).

- **Una fonte fallisce:** avviso non bloccante nel suo riquadro ("eBay non ha risposto: potrebbero esserci altre Offerte").
- **Falliscono tutte:** un solo messaggio, "Non riesco a cercare Offerte in questo momento".
- **Nessuna Offerta trovata:** si dice solo se tutte le fonti hanno risposto; altrimenti "Nessuna Offerta su Shopify, eBay non ha risposto".
- **Annunci trovati, nessuno corrispondente né da verificare:** "Nessuna Offerta corrisponde a Tex 700", con "Mostra 8 annunci scartati".
- **"Riprova"** richiama solo le fonti fallite, tranne quelle con quota esaurita, e lascia intatti gli altri risultati.
- **Unico ritentativo automatico**, in deroga a §25 e §35.4: se la fonte chiede un'attesa di pochi secondi, l'app la rispetta e ritenta una volta, mostrando ancora il caricamento.
- **"Modifica ricerca"** compare solo se almeno una fonte ha risposto.
- **Senza rete** "Cerca Offerte" resta attivo e l'avviso compare nei risultati; "Cerca anche su" è nascosto. Al ritorno della rete la ricerca non riparte da sola.
- **Riuso:** la stessa ricerca ripetuta entro 10 minuti riusa i risultati, tenuti solo in memoria, anche senza rete. "Aggiorna" la rifà. Gli errori non si conservano.

## 37.7 Offerte preferite

Un'Offerta preferita conserva **il riferimento all'annuncio, non il suo contenuto**, per rispettare i termini delle fonti: vedi [ADR-0010](adr/0010-offerta-preferita-solo-riferimento.md).

| Conservati | Riletti all'apertura, solo in memoria |
|---|---|
| fumetto cercato (Serie o titolo, numero, lingua), collegamento facoltativo a Edizione o Serie, fonte, ID e link dell'annuncio, data di salvataggio, motivo "Da verificare", eventuale "Scaduta" con la sua data | titolo, foto, prezzo, spedizione, venditore, condizione, disponibilità |

Non esistono quindi variazione di prezzo dal salvataggio, ordine per prezzo o note dell'utente. Non c'è un limite al numero di preferite.

**Salvataggio e legame con il fumetto**

- Una sola preferita per annuncio: il cuore è già pieno in qualunque ricerca, e toccarlo di nuovo la toglie. Un lotto resta legato al primo fumetto con cui è stato salvato.
- Se l'Edizione o la Serie viene eliminata, la preferita resta e perde solo il collegamento. Finché il collegamento esiste, si mostra il nome attuale della Serie.

**Ricontrollo**

| Esito | Quando | Comportamento |
|---|---|---|
| Disponibile | annuncio attivo | dati attuali |
| Esaurita | l'annuncio esiste ma la quantità è zero, senza una data di fine passata | può tornare disponibile |
| Scaduta | eBay: `itemEndDate` passata, oppure errore 404/11001. Shopify: `not_found` con `filters.available: false` | resta finché l'utente non la elimina |
| Non verificabile ora | assenza di rete, errore, quota | temporaneo, non cambia l'ultimo esito noto |

- Si ricontrollano da sole le preferite visibili, le altre scorrendo. L'esito vale 10 minuti in memoria. Niente in background né all'avvio.
- Su eBay "Scaduta" è definitiva e non si ricontrolla più; su Shopify si continua a ricontrollare.
- Una Scaduta non si trasforma in una ricerca di altre Offerte.

**Elenco.** Si apre dalla voce Cerca, sezione "Offerte", con una riga che dice quante preferite sono salvate e quante scadute, senza ricontrollarle.

- Un blocco per Serie (o titolo cercato), in ordine alfabetico; dentro, un riquadro separato per fonte e una riga per annuncio, in ordine di numero. Le preferite senza numero stanno in testa al blocco.
- Ogni riga mostra in evidenza il numero cercato, con la lingua se indicata; poi titolo dell'annuncio, venditore, paese se noto, condizione, totale con spedizione e avvisi. L'avviso sul paese di Shopify compare una volta, in cima all'elenco.
- Il tocco apre il sito. Il menu "⋯" contiene "Apri su eBay" / "Apri su Shopify" ed "Elimina dalle preferite", senza conferma ma con "Annulla" per qualche secondo. "Aggiorna" è nella barra in alto.

| Stato | Come appare |
|---|---|
| Ricontrollo in corso | numero cercato visibile, segnaposto al posto di annuncio e prezzo |
| Esaurita | dati attuali, prezzo attenuato, etichetta "Esaurita" |
| Scaduta | al suo posto, attenuata, con i soli dati conservati e la data in cui è stata vista finita; il tocco non apre nulla |
| Non verificabile ora | dati conservati e trattino al posto del prezzo; l'annuncio si apre lo stesso |
| eBay non risponde o quota esaurita | un solo avviso in cima; "Riprova" nel primo caso, l'ora di ripristino nel secondo |
| Senza rete | un solo avviso in cima, soli dati conservati, niente "Aggiorna" |
| Nessuna preferita | spiegazione breve e pulsante "Cerca Offerte" |

Riferimento visivo: [prototipo](https://github.com/saviogiordano/MyComicBrain/blob/prototype/offerte-255/prototype/offerte-255/preferite.html), da aprire con `?posizione=A&elenco=B`.

**Quando il fumetto entra in collezione** la preferita resta, con l'etichetta **"Ora in collezione"**. L'app non sa se è stato comprato proprio da quell'annuncio, quindi non elimina e non propone nulla, nemmeno di registrare la Copia.

- L'etichetta compare se esiste una Copia posseduta (`prestata` compresa) di quel fumetto creata dopo il salvataggio, da qualunque via sia entrata. Sparisce se la Copia viene venduta, persa o eliminata.
- Si calcola all'apertura dell'elenco con i soli dati nostri, quindi anche senza rete, e può stare accanto a "Esaurita" o "Scaduta".
- Limite noto: l'importazione da file (§16) mantiene la data "Aggiunto il" del file. Se precede il salvataggio, l'etichetta non compare.

| Preferita | Conta come lo stesso fumetto |
|---|---|
| collegata a un'Edizione | solo quell'Edizione; variant e ristampe no |
| da Numero mancante o ricerca a mano, o con Edizione eliminata | stessa Serie (o titolo) e stesso numero, più la lingua se era indicata; variant e ristampe sì |
| senza numero | l'intero titolo uguale, più la lingua se era indicata |

Nei casi dubbi, nessuna etichetta.

**Personali.** Le preferite sono solo dell'utente che le salva: non si condividono, nemmeno in una Collezione condivisa (§17.2), dove Editor e Visualizzatore non le vedono. Se la proprietà della Collezione passa a un altro, si eliminano.

**Dati fra dispositivi.** Le preferite si sincronizzano fra i dispositivi dell'utente (§18, [ADR-0008](adr/0008-replica-locale-e-sincronizzazione.md)), limitatamente ai dati conservati; lo stesso annuncio salvato offline da due dispositivi ne lascia una sola. Si importano dalla Modalità locale (§17.4) senza doppioni. Sono escluse da importazione ed esportazione su file (§16), che ha una riga per Copia.

## 37.8 Condizioni, privacy e obblighi verso le fonti

**Condizioni d'uso**

- Si accettano alla **prima ricerca di Offerte**, con o senza account: un foglio con due righe di sintesi, il link al testo completo e "Accetta e cerca". Vale da ogni ingresso, Assistente compreso; non si accettano in chat.
- L'accettazione (data e versione) si registra solo sul dispositivo e non si sincronizza. Si richiede di nuovo solo se cambia la sostanza.
- Chi rifiuta non può cercare Offerte su nessuna fonte; "Cerca anche su" e il resto dell'app funzionano. Il foglio ricompare al tentativo successivo.
- La riga "Condizioni delle Offerte" in Impostazioni permette di rileggerle e revocarle. La revoca non elimina le preferite.
- Senza accettazione su quel dispositivo, le preferite mostrano solo i dati conservati, senza ricontrollo, con l'invito ad accettare. Vale anche per il Visualizzatore.
- Il testo vincola l'utente ai termini eBay, indica eBay come terzo beneficiario, è revocabile in ogni momento e dice che l'app non è affiliata né approvata da eBay o Shopify.

**Privacy (§20)**

- Dell'indirizzo IP si conserva solo un'impronta, calcolata con una chiave che cambia ogni giorno e cancellata entro 24 ore.
- La Edge Function non salva il testo cercato né lo scrive nei log; viaggia nel corpo della richiesta, non nell'indirizzo. Il fumetto cercato si conserva solo se l'utente salva un'Offerta preferita (§37.7) o nella Conversazione con l'Assistente (§37.2).
- L'informativa cita anche i log tecnici di Supabase e il fatto che Shopify riceve direttamente IP e testo cercato.
- Nessun annuncio viene inviato a un Provider AI.

**Obblighi verso le fonti**

- **Attribuzione:** solo i nomi "eBay" e "Shopify" come testo, senza loghi; venditore sempre visibile; link intatti, parametri di Shopify compresi.
- **Notifiche di cancellazione account eBay:** l'endpoint esiste fin dall'inizio, risponde alla verifica iniziale e conferma le notifiche. Non c'è nulla da cancellare, e nome utente e ID ricevuti non vanno nei log. Vi si rinuncia solo con una conferma scritta dell'esenzione.
- **Fine del contratto eBay:** le preferite eBay si eliminano da Supabase entro 10 giorni e dai dispositivi alla prima risposta "fonte chiusa", avvisando l'utente. Un dispositivo che non apre l'app le conserva fino all'apertura successiva. eBay spento temporaneamente non elimina nulla.

## 37.9 Modello dati

```text
offerte_preferite
  id
  collection_id          -- solo su Supabase
  fonte                  -- ebay | shopify
  annuncio_id            -- unico per Collezione + fonte
  link
  titolo_cercato         -- Serie o titolo cercato
  numero_cercato         -- facoltativo
  lingua_cercata         -- facoltativa
  edizione_id            -- facoltativo, si azzera se l'Edizione è eliminata
  serie_id               -- facoltativo, si azzera se la Serie è eliminata
  motivi_da_verificare   -- facoltativi, anche più d'uno
  scaduta_il             -- facoltativa
  created_at
```

Titolo, prezzo, foto, venditore, spedizione e condizione dell'annuncio non hanno un campo: non si conservano mai.

## 37.10 Da verificare e da fare

**In implementazione**

- il limite di frequenza di Shopify: con 4 richieste in parallelo molte sono state respinte, una alla volta sono riuscite;
- la precisione delle regole di §37.4 su titoli reali;
- i formati dei link di ricerca verso i siti senza API;
- `ExchangeRateClient` oggi converte solo da USD e, senza risposta, usa 0,92 senza segnalarlo: va esteso alle altre valute, e le Offerte non devono usare quel ripiego;
- la risposta di eBay a quota esaurita e un prodotto Shopify davvero rimosso, mai osservati.

**Prima del rilascio**

- creare un'email dedicata e pubblicare su un unico sito statico HTTPS informativa, condizioni e profilo Shopify, con i link in Impostazioni;
- scrivere le condizioni sul testo vigente della [licenza eBay](https://developer.ebay.com/join/api-license-agreement);
- tenere attivo il progetto Supabase in produzione anche per la build senza cloud, con le chiavi eBay fra i segreti della Edge Function;
- attivare l'endpoint delle notifiche e disattivare l'esenzione eBay usata per la prova;
- verificare la durata dei log di Supabase, compilare le dichiarazioni degli store e aggiornare `docs/rilascio-store.md`.

## Fuori scope

- acquisto e pagamento dentro l'app;
- ricerca web via AI come fonte: prezzi e spedizione non sono affidabili;
- lettura dei risultati da parte dell'Assistente: richiede prima chiarimenti scritti da eBay e Shopify;
- AbeBooks: richiede affiliazione e approvazione;
- App Attest / Play Integrity: si aggiungono se la quota si esaurisce senza un uso che lo spieghi, o se eBay lo chiede;
- controlli in background e notifiche di calo prezzo;
- scraping dei siti;
- pubblicazione di annunci delle proprie Copie su siti esterni.
