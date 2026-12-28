# Offerta preferita: si conserva il riferimento all'annuncio, non il suo contenuto

L'idea di partenza era che un'Offerta preferita conservasse i dati del momento del salvataggio, prezzo compreso, anche ad annuncio finito. I termini delle fonti non lo permettono: la [licenza eBay](https://developer.ebay.com/join/api-license-agreement) chiede di cancellare i contenuti degli annunci non più pubblici e di non conservare gli ID dei venditori; [Shopify](https://shopify.dev/docs/agents/catalog) limita la cache a 10 minuti per prezzo e disponibilità e a 24 ore per titoli e immagini, e vieta archivi permanenti di prodotti.

Decisione, presa su [#254](https://github.com/saviogiordano/MyComicBrain/issues/254): per tutte le fonti si conservano **solo dati nostri, ID e link dell'annuncio**. Titolo, foto, prezzo, spedizione, venditore e condizione si rileggono dalla fonte quando si apre l'elenco e restano solo in memoria. Non arrivano mai nel database locale né su Supabase.

## Considered Options

- **Conservare i dati del salvataggio**: scartata, contraria ai termini. Con la Sincronizzazione le copie si moltiplicherebbero su Supabase e sugli altri device.
- **Conservare di più per Shopify che per eBay**: scartata, due comportamenti da spiegare all'utente e comunque oltre i termini di Shopify.
- **Cache sul device fino a 6 ore per eBay**: scartata, aggiunge complessità e serve solo senza rete.

## Consequences

- Non si può mostrare la variazione di prezzo dal salvataggio. Aggiungerla in seguito non recupererebbe i prezzi passati.
- Senza rete, o ad annuncio finito, si vedono solo fumetto cercato, fonte e data di salvataggio.
- Ogni apertura dell'elenco consuma la quota eBay condivisa (ADR-0009): si ricontrollano solo le preferite visibili, e la Edge Function dà la precedenza alle ricerche.
- Non è confermato che conservare il solo ID mantenga l'esenzione eBay dalle notifiche di cancellazione account. Si prevede quindi l'endpoint per quelle notifiche fin dall'inizio, e vi si rinuncia solo con una conferma scritta di eBay ([#258](https://github.com/saviogiordano/MyComicBrain/issues/258)).
- Se il contratto con eBay finisce, le Offerte preferite eBay si eliminano da Supabase e, alla prima risposta "fonte chiusa", dai dispositivi, avvisando l'utente. Un dispositivo che non apre l'app le conserva fino all'apertura successiva.
