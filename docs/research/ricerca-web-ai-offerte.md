# Ricerca web via AI come fonte di Offerte: affidabilità e costi

Ricerca per [#250](https://github.com/saviogiordano/MyComicBrain/issues/250), parte della [mappa #248](https://github.com/saviogiordano/MyComicBrain/issues/248). Fonti consultate il 24 dicembre 2026. Nessuna chiamata API a pagamento è stata eseguita: ciò che richiede una prova dal vivo è segnalato.

## In breve

- **Può trovare annunci veri, ma non garantisce che siano attivi né che il prezzo sia corretto.** Tutti e tre i provider restituiscono URL reali delle pagine consultate; nessuno promette freschezza di prezzo o disponibilità.
- **Il costo non è zero.** Una ricerca semplice costa circa 0,01–0,04 $; una con verifica delle pagine circa 0,04–0,27 $ (stime, calcolo sotto).
- **Citazioni e JSON strutturato non convivono bene.** Su Claude il JSON non porta citazioni; su OpenAI ci sono segnalazioni di `annotations` vuote. I link vanno quindi confrontati nel codice con le fonti restituite dallo strumento.
- **I marketplace sono in parte ostili.** Amazon.it blocca per nome i bot di ricerca di Claude e OpenAI. eBay, Vinted e Subito vietano nei termini o nel `robots.txt` l'accesso automatico non autorizzato.
- **La spedizione è il punto debole** per il criterio della mappa ("prezzo totale più basso"): nessuno strumento la espone come campo.

## Tabella comparativa

| | Claude (API diretta) | OpenAI (Responses API) | OpenRouter |
|---|---|---|---|
| Strumento | `web_search` + `web_fetch` [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)][[C2](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)] | `web_search` [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | `openrouter:web_search` + `openrouter:web_fetch`, in **beta** [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)][[R2](https://openrouter.ai/docs/guides/features/server-tools/web-fetch)] |
| Costo per ricerca | 10 $/1.000 + token [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)] | 10 $/1.000 + token [[O2](https://developers.openai.com/api/docs/pricing)] | Exa 7 $, Parallel 1–5 $, Perplexity 5 $ per 1.000; Firecrawl 5 $ + 12,50 $ per 1.000 risultati; nativo al prezzo del provider; + token [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)] |
| Lettura pagina | Senza sovrapprezzo, solo token; niente pagine rese in JavaScript [[C2](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)] | `open_page`, solo modelli reasoning [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | Gratis (motore OpenRouter), 1 $/1.000 (Exa, Parallel) [[R2](https://openrouter.ai/docs/guides/features/server-tools/web-fetch)] |
| Filtro domini | Sì: lista ammessi **o** esclusi [[C3](https://platform.claude.com/docs/en/agents-and-tools/tool-use/server-tools)] | Sì: fino a 100 domini [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | Sì, varia per motore [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)] |
| Paese | `user_location`, anche solo `country` [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)] | `user_location` [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | Solo con ricerca nativa; **ignorato** da Exa, Parallel, Perplexity, Firecrawl [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)] |
| Tetto alle ricerche | `max_uses` [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)] | `max_tool_calls` [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | `max_uses`; con ricerca nativa vale solo per Anthropic [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)] |
| Link verificabili | Citazioni sempre attive + elenco risultati [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)] | `url_citation` + elenco completo `sources` [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | `url_citation` uniformate [[R3](https://openrouter.ai/docs/guides/features/plugins/web-search)] |
| JSON strutturato + ricerca | Richiesta accettata, JSON **senza citazioni**; documentato solo per i modelli successivi a Claude 5.5 [[C4](https://platform.claude.com/docs/en/build-with-claude/structured-outputs)][[C5](https://platform.claude.com/docs/en/build-with-claude/structured-outputs/earlier-models)] | Entrambi supportati dai modelli [[O3](https://developers.openai.com/api/docs/models/gpt-5.6-luna)]; combinazione non descritta nella guida, `annotations` vuote segnalate [[O4](https://community.openai.com/t/web-search-tool-annotations-for-structured-outputs/1145382)][[O5](https://community.openai.com/t/structured-output-breaks-annotation/1365140)] | Structured output documentato [[R4](https://openrouter.ai/docs/guides/features/structured-outputs)]; combinazione non documentata |
| Freschezza | `page_age` sui risultati; `use_cache: false` sul fetch [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)][[C2](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)] | Accesso live predefinito [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | Non dichiarata nella guida |
| Obbligo di visualizzazione | Citare la fonte originale [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)] | Citazioni in linea, **visibili e cliccabili** [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)] | Seguono i termini del modello usato [[R5](https://openrouter.ai/terms)] |

Il provider **Locale** resta fuori: nessuno di questi strumenti ne fa parte.

## Claude

**Funzionamento.** Il modello decide se e quante volte cercare; l'API esegue le ricerche [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)]. Le versioni da `web_search_20260209` filtrano i risultati via codice per ridurre i token, ma solo da Claude 4.6 in poi [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)].

**Modelli dell'app.** `claude-haiku-4-5` (default Testuale), `claude-sonnet-5` e `claude-opus-5` supportano la ricerca [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)]. Per Haiku 4.5 conviene la versione base `web_search_20250305`, perché precede la 4.6.

**Fetch.** Legge solo URL già comparsi nella conversazione, fino a 250 caratteri, e rispetta `robots.txt`: un sito che lo vieta produce `url_not_allowed` [[C2](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)]. Usa una cache, disattivabile con `use_cache: false` da `web_fetch_20260309` [[C2](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool)].

**Struttura e citazioni.** La documentazione dice che con la ricerca web la richiesta strutturata riesce ma il JSON non contiene citazioni [[C4](https://platform.claude.com/docs/en/build-with-claude/structured-outputs)]. La stessa documentazione precisa che questa nota vale **solo per i modelli successivi a Claude 5.5** [[C5](https://platform.claude.com/docs/en/build-with-claude/structured-outputs/earlier-models)]. Per i modelli oggi nell'app il comportamento va provato. L'alternativa documentata per i documenti è una riga per campo, con citazione, da analizzare nel codice [[C6](https://platform.claude.com/docs/en/build-with-claude/citations)].

**Termini.** Se si mostra l'output, va inclusa la citazione alla fonte [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)]. I termini commerciali chiedono anche di avvisare gli utenti che le affermazioni vanno verificate, perché possono essere false o non aggiornate [[C7](https://www.anthropic.com/legal/commercial-terms)].

## OpenAI

**Funzionamento.** L'app usa già la Responses API, che è l'integrazione consigliata per `web_search` [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)]. Oltre alla ricerca, i modelli reasoning possono aprire una pagina e cercarvi dentro [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)].

**Modelli dell'app.** Le schede di `gpt-5.6-luna`, `gpt-5.6-terra`, `gpt-4.1` e `gpt-4o` elencano sia `web_search` sia `structured_outputs` [[O3](https://developers.openai.com/api/docs/models/gpt-5.6-luna)].

**Fonti.** `include: ["web_search_call.action.sources"]` restituisce tutti gli URL consultati, non solo quelli citati [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)]. È il controllo più utile se le `annotations` mancano. Le segnalazioni di `annotations` vuote con schema JSON sono di utenti del forum, del 2025, senza conferma ufficiale trovata [[O4](https://community.openai.com/t/web-search-tool-annotations-for-structured-outputs/1145382)][[O5](https://community.openai.com/t/structured-output-breaks-annotation/1365140)].

**Termini.** Le citazioni devono essere chiaramente visibili e cliccabili [[O1](https://developers.openai.com/api/docs/guides/tools-web-search)]. Il cliente è responsabile di valutare l'accuratezza dell'output [[O6](https://openai.com/policies/services-agreement/)].

## OpenRouter

**Funzionamento.** Con `engine: auto` usa la ricerca nativa del provider se esiste, altrimenti Exa [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)]. Il vecchio plugin `web` e il suffisso `:online` sono **deprecati** [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)]. L'uso è riportato anche per la Chat Completions API, quella che l'app usa già [[R6](https://openrouter.ai/docs/guides/features/server-tools)].

**Italia.** È il punto critico: `user_location` funziona solo con la ricerca nativa [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)]. Con Exa e gli altri motori il paese si può orientare solo con i domini ammessi e con il testo della richiesta.

**Variabilità.** Motore, filtri e limiti cambiano secondo il modello scelto dall'utente [[R1](https://openrouter.ai/docs/guides/features/server-tools/web-search)]. Fissare il motore renderebbe il comportamento più prevedibile.

## Costo stimato per ricerca

Prezzi per milione di token, input/output: Haiku 4.5 1/5 $, Haiku 5.5 0,10/0,50 $, Sonnet 5 2/10 $ [[C8](https://platform.claude.com/docs/en/about-claude/pricing)]; gpt-5.6-luna 0,20/1,20 $, gpt-5.6-terra 2/12 $ [[O2](https://developers.openai.com/api/docs/pricing)].

I volumi di token sono **ipotesi**, non misure:

- **Scenario A, semplice:** 1 ricerca, 8.000 token in ingresso, 800 in uscita. Ordine di grandezza preso dall'esempio Claude (6.039 / 931 [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)]) e dal blocco fisso di 8.000 token che OpenAI applica a due modelli mini [[O2](https://developers.openai.com/api/docs/pricing)].
- **Scenario B, con verifica:** 3 ricerche da 8.000 token, poi 3 pagine da 10.000 lette insieme, 2.500 token in uscita. I risultati si ripagano a ogni passo del ciclo [[C1](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool)], quindi l'ingresso è 500 + 8.500 + 16.500 + 24.500 + 54.500 = **104.500 token**, senza cache.

| Modello | A: token + ricerca | **Totale A** | B: token + ricerche | **Totale B** |
|---|---|---|---|---|
| Claude Haiku 4.5 (default) | 0,0120 + 0,010 | **0,022 $** | 0,1170 + 0,030 | **0,147 $** |
| Claude Haiku 5.5 | 0,0012 + 0,010 | **0,011 $** | 0,0117 + 0,030 | **0,042 $** ¹ |
| Claude Sonnet 5 | 0,0240 + 0,010 | **0,034 $** | 0,2340 + 0,030 | **0,264 $** |
| gpt-5.6-luna (default) | 0,0026 + 0,010 | **0,013 $** | 0,0239 + 0,030 | **0,054 $** |
| gpt-5.6-terra | 0,0256 + 0,010 | **0,036 $** | 0,2390 + 0,030 | **0,269 $** |
| OpenRouter: Haiku 4.5 + Exa | 0,0120 + 0,007 | **0,019 $** | 0,1170 + 0,024 ² | **0,141 $** |

Esempio (Haiku 4.5, A): 8.000 × 1 $/M + 800 × 5 $/M + 0,01 $ = 0,008 + 0,004 + 0,010 = 0,022 $.

¹ Haiku 5.5 costa cinque volte tanto sopra 100.000 token di prompt [[C8](https://platform.claude.com/docs/en/about-claude/pricing)]. Se il ciclo contasse come un prompt unico, B salirebbe a circa 0,089 $.
² 3 ricerche Exa (0,021 $) + 3 letture Exa (0,003 $).

**Effetto scala.** Con Haiku 4.5, cercare 100 Numeri mancanti costa circa 2,20 $ (A) o 14,70 $ (B). Ricontrollare 20 Offerte preferite con una chiamata tipo A costa circa 0,44 $ **a ogni apertura dell'elenco**. L'API Claude non ha un piano gratuito [[C8](https://platform.claude.com/docs/en/about-claude/pricing)].

Con i modelli economici domina il prezzo della ricerca; con gli altri dominano i token.

## Accuratezza: che cosa dicono le prove

Non ho trovato studi su fumetti, usato o mercato italiano. Le prove più vicine:

| Prova | Risultato | Limite |
|---|---|---|
| Which?, ChatGPT su 25 prodotti [[E1](https://www.which.co.uk/news/article/can-you-get-a-good-deal-in-the-sales-using-ai-aJecz4r1AkR4)] | Prezzo più basso e negozio corretti in **8 casi su 25**; almeno un problema nel 68% dei casi (prezzo errato, prodotto sbagliato, dati vecchi) | Regno Unito, prodotti nuovi, app e non API |
| WebMall [[E2](https://arxiv.org/html/2508.13024v3)] | Trovare l'offerta più economica: completamento massimo **63%** | Negozi simulati, agenti browser |
| ShoppingComp [[E3](https://arxiv.org/abs/2511.22978)] | Prestazioni basse anche per i modelli migliori: 17,76% per GPT-5.2 | Richieste con molti vincoli |
| Tow Center, 8 motori AI [[E4](https://www.niemanlab.org/2025/03/ai-search-engines-fail-to-produce-accurate-citations-in-over-60-of-tests/)] | Oltre il **60%** di risposte errate; due chatbot con più link inventati che corretti | Notizie, marzo 2025 |

OpenAI stessa avverte che la sua ricerca acquisti può sbagliare prezzo e disponibilità e invita a controllare sul sito [[E5](https://openai.com/index/chatgpt-shopping-research/)]. Segnala inoltre ritardi nell'aggiornamento di prezzi e spedizione [[E6](https://help.openai.com/en/articles/11128490-shopping-with-chatgpt-search)].

Rischi specifici dei fumetti (deduzione, non fatto documentato): prima edizione confusa con una ristampa, numero giusto ma serie sbagliata, asta scambiata per prezzo fisso, annuncio già venduto.

## I marketplace e i crawler AI

`robots.txt` letti il 24 dicembre 2026:

| Sito | `robots.txt` | Termini |
|---|---|---|
| **Amazon.it** | `Disallow: /` per `Claude-User`, `Claude-SearchBot`, `OAI-SearchBot`, `ChatGPT-User` [[M1](https://www.amazon.it/robots.txt)] | Non verificati |
| **eBay.it** | Blocca `ClaudeBot` e `GPTBot`. I bot di ricerca non sono nominati, quindi vale la regola generale: annunci `/itm/` in genere ammessi, ricerche `/sch/` in gran parte vietate [[M2](https://www.ebay.it/robots.txt)] | Vietati robot, spider e scraper "per qualsiasi motivo" [[M3](https://www.ebay.it/help/policies/member-behaviour-policies/user-agreement?id=4259)]. La versione .com cita i bot basati su LLM, salvo permesso esplicito [[M4](https://www.ebay.com/help/policies/member-behaviour-policies/user-agreement?id=4259)] |
| **Vinted.it** | Blocca `ClaudeBot` e `GPTBot`; per gli altri dichiara `search=yes, ai-input=yes` [[M5](https://www.vinted.it/robots.txt)] | Vietati scraping e crawling [[M6](https://www.vinted.it/terms-and-conditions)] |
| **Subito.it** | Regole tecniche permissive, ma il testo vieta l'accesso automatico senza permesso [[M7](https://www.subito.it/robots.txt)] | Non verificati |

Come si comportano i bot:

- Anthropic dichiara di rispettare `robots.txt`; bloccare `Claude-User` o `Claude-SearchBot` riduce la visibilità del sito [[M8](https://support.claude.com/en/articles/8896518-does-anthropic-crawl-data-from-the-web-and-how-can-site-owners-block-the-crawler)].
- OpenAI usa `OAI-SearchBot` per la ricerca. Per `ChatGPT-User` avverte che `robots.txt` può non applicarsi, e un sito escluso può comunque comparire come link [[M9](https://developers.openai.com/api/docs/bots)].
- Exa rispetta `robots.txt` per l'indice, ma per le letture su richiesta dice che può non applicarsi [[M10](https://exa.ai/docs/admin/crawlers)].

eBay indica l'**API ufficiale** come via per le integrazioni approvate [[M2](https://www.ebay.it/robots.txt)]. Se la violazione dei termini ricada sul provider, sull'app o sull'utente è una questione legale che questa ricerca non risolve.

### Osservazione informale

Ho fatto quattro ricerche di prova (Dylan Dog 1, One Piece 100) con lo strumento di ricerca dell'ambiente di lavoro. **Non è l'API** che l'app userebbe e dichiara copertura solo USA: vale come indizio.

- Sono usciti annunci singoli di eBay.it e Subito.it, ma anche molte pagine di ricerca o catalogo, che non sono Offerte.
- Fra i prezzi eBay ce n'era uno riferito a un'offerta già accettata e uno a un'asta con 46 rilanci: non prezzi acquistabili.
- Amazon.it è comparso nonostante il blocco in `robots.txt`, con prezzi incompleti.
- Senza filtro sui domini sono usciti eBay Germania, Canada e Australia.
- Nessuna sintesi riportava il costo di spedizione dell'annuncio.
- Il tentativo di aprire due annunci eBay e due Subito ha dato errore 403, la scheda Amazon 503. Non ho quindi potuto verificare se fossero attivi.

## Documentato o da provare

| Documentato | Da provare dal vivo |
|---|---|
| Prezzi, filtri domini, parametro paese | Token reali per ricerca, latenza |
| URL delle fonti restituiti dallo strumento | Quota di link ad annunci **singoli e attivi** |
| Structured output sui modelli dell'app | Structured output + ricerca su Haiku 4.5, Sonnet 5, gpt-5.6-luna e via OpenRouter |
| Cache disattivabile sul fetch Claude | Se il fetch apre davvero eBay, Vinted e Subito |
| Regole dei `robots.txt` | Accuratezza di prezzo, spedizione, edizione |

### Prova proposta

1. **Campione:** 10 fumetti, fra cui un Bonelli raro e uno comune, un manga recente e uno esaurito, un Marvel/DC Panini, un Disney, un titolo ambiguo.
2. **Configurazioni:** Haiku 4.5, gpt-5.6-luna, OpenRouter con Exa. Domini ammessi: eBay.it, Vinted.it, Subito.it e 2–3 fumetterie; paese IT; massimo 3 ricerche.
3. **Output:** titolo, numero, prezzo, spedizione (anche "ignota"), venditore, URL.
4. **Controllo a mano entro un'ora:** link attivo, annuncio singolo, fumetto giusto, prezzo esatto, spedizione esatta, URL presente fra le fonti dello strumento.
5. **Costo massimo atteso:** 10 × (0,147 + 0,054 + 0,141) = circa **3,40 $**. Richiede le chiavi e il consenso dell'utente.

Soglie suggerite, da confermare: almeno 90% di link attivi e fumetto corretto, almeno 90% di prezzi esatti, zero URL assenti dalle fonti.

## Raccomandazione (elemento per la decisione, non la decisione)

Le prove **non sostengono** l'uso della ricerca AI come fonte alla pari delle API ufficiali, né per decidere quale Offerta sia la "migliore". Un ruolo difendibile è quello di **aggiunta facoltativa, avviata a mano**, per siti senza API. Se entra, conviene che:

1. sia **separata** dai risultati API, con l'avviso "prezzo da verificare sul sito", e fuori dall'ordinamento per prezzo totale;
2. il codice **scarti ogni URL** non presente fra le fonti dello strumento e non riconducibile a un annuncio singolo;
3. una spedizione non letta resti **ignota**, mai stimata dal modello;
4. ogni ricerca abbia un tetto, e il costo indicativo sia mostrato prima dell'avvio;
5. **non** serva a ricontrollare le Offerte preferite: costa a ogni apertura e non garantisce il dato attuale;
6. la fonte sia sempre un link visibile e cliccabile, come chiedono i provider;
7. eBay passi dalla sua API, non dalla ricerca AI.

Una variante più economica è non estrarre prezzi: l'AI propone solo **link a pagine da controllare**. Riduce il danno di un prezzo errato, ma non produce vere Offerte.

Conviene decidere dopo la prova dal vivo e dopo l'esito di [#249](https://github.com/saviogiordano/MyComicBrain/issues/249): se le API coprono bene il mercato italiano, il beneficio residuo può non valere costo e complessità.

## Fonti

**Claude**

- C1: <https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool>
- C2: <https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-fetch-tool>
- C3: <https://platform.claude.com/docs/en/agents-and-tools/tool-use/server-tools>
- C4: <https://platform.claude.com/docs/en/build-with-claude/structured-outputs>
- C5: <https://platform.claude.com/docs/en/build-with-claude/structured-outputs/earlier-models>
- C6: <https://platform.claude.com/docs/en/build-with-claude/citations>
- C7: <https://www.anthropic.com/legal/commercial-terms>
- C8: <https://platform.claude.com/docs/en/about-claude/pricing>

**OpenAI**

- O1: <https://developers.openai.com/api/docs/guides/tools-web-search>
- O2: <https://developers.openai.com/api/docs/pricing>
- O3: <https://developers.openai.com/api/docs/models/gpt-5.6-luna> (stessa struttura per [terra](https://developers.openai.com/api/docs/models/gpt-5.6-terra), [gpt-4.1](https://developers.openai.com/api/docs/models/gpt-4.1), [gpt-4o](https://developers.openai.com/api/docs/models/gpt-4o))
- O4: <https://community.openai.com/t/web-search-tool-annotations-for-structured-outputs/1145382>
- O5: <https://community.openai.com/t/structured-output-breaks-annotation/1365140>
- O6: <https://openai.com/policies/services-agreement/>

**OpenRouter**

- R1: <https://openrouter.ai/docs/guides/features/server-tools/web-search>
- R2: <https://openrouter.ai/docs/guides/features/server-tools/web-fetch>
- R3: <https://openrouter.ai/docs/guides/features/plugins/web-search>
- R4: <https://openrouter.ai/docs/guides/features/structured-outputs>
- R5: <https://openrouter.ai/terms>
- R6: <https://openrouter.ai/docs/guides/features/server-tools>

**Prove di accuratezza**

- E1: <https://www.which.co.uk/news/article/can-you-get-a-good-deal-in-the-sales-using-ai-aJecz4r1AkR4>
- E2: <https://arxiv.org/html/2508.13024v3>
- E3: <https://arxiv.org/abs/2511.22978>
- E4: <https://www.niemanlab.org/2025/03/ai-search-engines-fail-to-produce-accurate-citations-in-over-60-of-tests/>
- E5: <https://openai.com/index/chatgpt-shopping-research/>
- E6: <https://help.openai.com/en/articles/11128490-shopping-with-chatgpt-search>

**Marketplace e crawler**

- M1: <https://www.amazon.it/robots.txt>
- M2: <https://www.ebay.it/robots.txt>
- M3: <https://www.ebay.it/help/policies/member-behaviour-policies/user-agreement?id=4259>
- M4: <https://www.ebay.com/help/policies/member-behaviour-policies/user-agreement?id=4259>
- M5: <https://www.vinted.it/robots.txt>
- M6: <https://www.vinted.it/terms-and-conditions>
- M7: <https://www.subito.it/robots.txt>
- M8: <https://support.claude.com/en/articles/8896518-does-anthropic-crawl-data-from-the-web-and-how-can-site-owners-block-the-crawler>
- M9: <https://developers.openai.com/api/docs/bots>
- M10: <https://exa.ai/docs/admin/crawlers>
