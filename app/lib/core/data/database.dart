import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:mycomicbrain/core/data/database.steps.dart';
import 'package:mycomicbrain/core/data/registro_modifiche.dart';
import 'package:mycomicbrain/core/data/uuid_v7.dart';
import 'package:mycomicbrain/core/domain/analisi_copertina.dart';
import 'package:mycomicbrain/core/domain/conversazione.dart';
import 'package:mycomicbrain/core/domain/copia.dart';
import 'package:mycomicbrain/core/domain/creator.dart';
import 'package:mycomicbrain/core/domain/formato.dart';
import 'package:mycomicbrain/core/domain/genere.dart';
import 'package:mycomicbrain/core/domain/identificazione.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/pulsanti_offerte.dart';
import 'package:mycomicbrain/core/domain/valore_stimato.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// Converter condiviso per le colonne di tag liberi di `AnalisiCopertinaTable`
/// (`characters`, `coverStyleTags`, `visualElementTags`, deciso su #48):
/// liste di stringhe, serializzate come JSON nella colonna testuale.
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List<dynamic>).cast<String>();

  @override
  String toSql(List<String> value) => jsonEncode(value);
}

/// I pulsanti "Cerca Offerte" di un Messaggio (§37.2), in JSON come su
/// Supabase.
class PulsantiOfferteConverter extends TypeConverter<PulsantiOfferte, String> {
  const PulsantiOfferteConverter();

  @override
  PulsantiOfferte fromSql(String fromDb) =>
      PulsantiOfferte.fromJson(jsonDecode(fromDb) as Map<String, dynamic>);

  @override
  String toSql(PulsantiOfferte value) => jsonEncode(value.toJson());
}

/// `Opera`: la storia/testata a prescindere da come è stata pubblicata.
/// Separata da `Edizione` fin dalla v1 (§36), anche se oggi popolata quasi
/// 1:1 — evita una migrazione quando servirà collegare più edizioni alla
/// stessa opera.
class Opere extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get title => text()();
  DateTimeColumn get createdAt => dateTime()();
}

/// `Serie`: raggruppamento facoltativo di edizioni con numerazione
/// progressiva. `totalIssues` è il campo "numeri totali" del glossario —
/// senza di esso la serie non è valutabile per completezza/numeri mancanti.
class SerieTable extends Table {
  @override
  String get tableName => 'serie';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get name => text()();
  IntColumn get totalIssues => integer().nullable()();

  /// ISSN della collana (es. edicola italiana, deciso su #63) — identifica
  /// la testata periodica nel suo complesso, non la singola Edizione: sta
  /// su `Serie`/collana, non su `Edizioni`.
  TextColumn get issn => text().nullable()();

  /// Cover scelta esplicitamente dall'utente per la Serie (override) —
  /// null quando non è mai stata impostata o è stata rimossa: in quel caso
  /// la UI deriva a runtime la cover della prima Edizione posseduta per
  /// numero (`ComicsRepository.watchSerieDettaglio`), stesso principio dei
  /// campi derivati publisher/annoInizio (deciso su #97) ma con la
  /// possibilità di scelta manuale che quei due campi non hanno.
  TextColumn get coverImage => text().nullable()();
}

/// `Edizione`: la pubblicazione specifica di un'opera — l'unità catalogata.
class Edizioni extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get operaId => text().references(Opere, #id)();
  TextColumn get serieId => text().nullable().references(SerieTable, #id)();
  TextColumn get publisher => text().nullable()();

  /// Numero come intero, per il CTE dei numeri mancanti (§17).
  IntColumn get issueNumber => integer().nullable()();

  /// Numero come testo mostrato in UI ("4 Variant", "Annual 1") — una
  /// variant/speciale non genera un proprio buco: copre il numero intero
  /// corrispondente se posseduta.
  TextColumn get issueNumberLabel => text().nullable()();
  TextColumn get coverImage => text().nullable()();

  /// Data di pubblicazione così com'è riportata sulla copertina/testata
  /// (es. "dicembre 2010", deciso su #63) — testo grezzo e non parsato: i
  /// fumetti a periodicità mensile/bimestrale spesso riportano solo
  /// mese/anno, un `DateTimeColumn` costringerebbe a inventare un giorno.
  TextColumn get releaseDate => text().nullable()();

  /// Prezzo di copertina originale (es. "€ 5,30", deciso su #63) — testo
  /// grezzo, non un importo numerico: distinto da `Copia.purchasePrice`
  /// (quanto pagato da chi possiede l'esemplare, spesso diverso dal
  /// prezzo di copertina per usato/sconti).
  TextColumn get coverPrice => text().nullable()();
  IntColumn get pageCount => integer().nullable()();
  TextColumn get language => text().nullable()();

  /// "a colori" / "bianco e nero" — testo libero (deciso su #63): non
  /// un enum, lo spettro reale (seppia, colore parziale, ...) non è
  /// abbastanza vincolato da giustificarne uno.
  TextColumn get color => text().nullable()();

  /// EAN/ISBN riportato sulla copertina (deciso su #63) — un solo campo:
  /// sulle edizioni italiane da edicola è quasi sempre un EAN periodico
  /// (prefisso 977), non un ISBN da libreria; tenerli distinti come in
  /// `AnalisiCopertinaTable` avrebbe richiesto due campi quasi sempre
  /// ridondanti per un dato mai usato per il matching.
  TextColumn get ean => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  /// Volume/raccolta (es. "Vol. 3", "Omnibus 1", §8.1, deciso su #64) — testo
  /// libero come `issueNumberLabel`, non un intero: distinto da
  /// issueNumber/issueNumberLabel (il numero del singolo albo) e da serieId
  /// (la collana/serie periodica).
  TextColumn get volume => text().nullable()();

  /// Descrizione libera dell'edizione (§8.1).
  TextColumn get description => text().nullable()();

  /// Tipo di stampa (§6.4/§8.1, deciso su #71) — vedi il commento gemello su
  /// `AnalisiCopertinaTable.printingType` per il perché del nome.
  TextColumn get printingType => text().nullable()();

  /// Classificazione/rating (§8.1, deciso su #71) — vedi il commento
  /// gemello su `AnalisiCopertinaTable.classificazione`.
  TextColumn get classificazione => text().nullable()();

  /// Anno di pubblicazione (§9, deciso su #81) — campo strutturato a sé,
  /// popolato in scrittura (riconoscimento AI o inserimento manuale): non
  /// derivato a runtime da `releaseDate` (testo grezzo tipo "mese/anno",
  /// troppo fragile da parsare per un asse di organizzazione centrale).
  IntColumn get year => integer().nullable()();

  /// Formato fisico di stampa (§9, deciso su #83) — enum chiuso, valore
  /// singolo, distinto da `printingType`/Tipo di stampa (prima stampa/
  /// ristampa/variant, non la forma fisica).
  TextColumn get format => textEnum<FormatoEdizione>().nullable()();
}

/// `Copia`: un esemplare fisico posseduto di un'edizione. `status` guida
/// tutti i KPI di volume della Dashboard (#2); `readingStatus` non li tocca.
class Copie extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get edizioneId => text().references(Edizioni, #id)();
  TextColumn get status => textEnum<StatoCopia>()();
  TextColumn get readingStatus => textEnum<StatoLettura>().nullable()();
  TextColumn get condition => textEnum<CondizioneCopia>().nullable()();
  RealColumn get purchasePrice => real().nullable()();

  /// Valuta di [purchasePrice] (`null` = EUR, vedi `ValutaPrezzo`) — un
  /// fumetto americano confermato da Scansione (§6.3) arriva con un prezzo
  /// di copertina in dollari, rilevato da `ComicsRepository._prezzoDaAnalisi`.
  TextColumn get purchasePriceCurrency => textEnum<ValutaPrezzo>().nullable()();
  DateTimeColumn get purchaseDate => dateTime().nullable()();
  TextColumn get seller => text().nullable()();

  /// Valutazione inserita manualmente dall'utente in EUR — deliberatamente
  /// **non** lo stesso concetto di `ValoreStimatoTable` (§35, calcolo
  /// automatico via provider esterno, ADR-0006): quel meccanismo resta a sé,
  /// sospeso finché non si sottoscrive un provider a pagamento (mappa #157).
  /// Questo campo è il valore di mercato stimato "a occhio" dal
  /// collezionista, modificabile in qualunque momento dalla Scheda.
  RealColumn get valutazione => real().nullable()();

  /// Campo libero, niente albero: nessuna schermata di questa mappa
  /// richiede una gerarchia di posizioni.
  TextColumn get location => text().nullable()();
  TextColumn get notes => text().nullable()();

  /// Pilota "aggiunti di recente" e il KPI "aggiunti nel mese".
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Scansione da cui questa Copia è nata — conferma di un Candidato o
  /// inserimento manuale (§6.3, deciso su #53). Nullable: le fixture dei test
  /// create direttamente con `ComicsRepository.aggiungiCopia` non passano da
  /// una Scansione.
  TextColumn get scansioneId => text().nullable().references(Scansioni, #id)();

  /// "In vendita" (§9, deciso su #164): l'intenzione del proprietario di
  /// cedere questa copia — indipendente da [status]/[readingStatus], vedi
  /// `CONTEXT.md`. Default `false`, nessuna scelta forzata alla creazione.
  BoolColumn get forSale => boolean().withDefault(const Constant(false))();
}

/// `Scansione`: una fotografia di cover acquisita e confermata, non ancora
/// processata dal riconoscimento AI (§6.3, fuori scope in questa mappa —
/// vedi `CONTEXT.md`). `userId` è un placeholder per l'autenticazione
/// futura. `ocrText`/`recognitionStatus`/`confidence` (placeholder
/// anticipati per errore di design, mai consumati) sono stati rimossi in
/// #32: l'Analisi Copertina vive ora nella propria tabella, vedi
/// `AnalisiCopertinaTable`.
class Scansioni extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  IntColumn get userId => integer().nullable()();

  /// Percorso filesystem dell'immagine salvata (vedi `ScansioneStorage`).
  TextColumn get image => text()();
  DateTimeColumn get createdAt => dateTime()();
}

/// `Analisi Copertina`: risultato dell'estrazione automatica via Claude
/// (OCR §6.1, forma decisa su #31; computer vision §6.2, campi aggiunti su
/// #48/#49 — la tabella si chiamava `AnalisiOcrTable`/`analisi_ocr` prima di
/// coprire anche la computer vision). Relazione 1:1 con `Scansioni` via
/// `scansioneId`, una riga creata quando la pipeline (#32) prende in carico
/// la Scansione. Campi grezzi e non parsati (il parsing verso
/// Opera/Edizione/Serie è §6.3, fuori scope): un campo non trovato/non
/// riconosciuto da Claude resta `null` (valori singoli) o lista vuota
/// (`characters`/`coverStyleTags`/`visualElementTags`). `rawResponse`
/// preserva l'intera risposta strutturata — autori, codici identificativi,
/// posizione del testo — perché nessuna schermata di questa mappa li
/// consuma ancora.
class AnalisiCopertinaTable extends Table {
  @override
  String get tableName => 'analisi_copertina';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get scansioneId => text().references(Scansioni, #id)();
  TextColumn get title => text().nullable()();
  TextColumn get issueNumberLabel => text().nullable()();
  TextColumn get publisher => text().nullable()();
  TextColumn get seriesName => text().nullable()();
  TextColumn get isbn => text().nullable()();
  TextColumn get barcode => text().nullable()();
  TextColumn get price => text().nullable()();

  /// Campi aggiunti per il prefill di `InserisciManualmentePage` (deciso su
  /// #63): stessa filosofia degli altri campi di questa tabella, grezzi e
  /// non parsati. Vedi i commenti gemelli su `Edizioni`/`SerieTable` per il
  /// perché di ciascun formato.
  TextColumn get releaseDate => text().nullable()();

  /// Anno di pubblicazione (§9, deciso su #81) letto dall'AI come campo
  /// strutturato a sé — vedi il commento gemello su `Edizioni.year` per il
  /// perché non è derivato a runtime da [releaseDate].
  IntColumn get year => integer().nullable()();
  IntColumn get pageCount => integer().nullable()();
  TextColumn get language => text().nullable()();
  TextColumn get color => text().nullable()();
  TextColumn get issn => text().nullable()();

  /// Personaggi raffigurati sulla copertina (§6.2, tag liberi — deciso su
  /// #48). Lista vuota se Claude non riconosce nulla con sufficiente
  /// sicurezza, mai `null`.
  TextColumn get characters => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();

  /// Tag di stile/genere artistico o tipologia editoriale della copertina
  /// nel suo complesso (§6.2, deciso su #48), es. "manga", "variant cover".
  TextColumn get coverStyleTags => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();

  /// Elementi visivi concreti e specifici della copertina (§6.2, deciso su
  /// #48) che non descrivono uno stile generale, es. "sfondo con
  /// esplosione".
  TextColumn get visualElementTags => text()
      .map(const StringListConverter())
      .withDefault(const Constant('[]'))();

  /// Logo dell'editore riconosciuto visivamente (§6.2, deciso su #48) —
  /// parallelo a [publisher] (letto testualmente via OCR), ma distinto:
  /// un logo può essere riconosciuto anche quando il nome testuale
  /// dell'editore non è leggibile sulla copertina, e viceversa.
  TextColumn get recognizedPublisherLogo => text().nullable()();

  /// Logo della serie/collana riconosciuto visivamente (§6.2, deciso su
  /// #48) — parallelo a [seriesName] (letto testualmente via OCR), stessa
  /// distinzione di [recognizedPublisherLogo].
  TextColumn get recognizedSeriesLogo => text().nullable()();

  /// Tipo di stampa (§6.4 "edizione/ristampa/variant", deciso su #71) —
  /// testo libero letto in copertina/indicia (es. "Direct Edition"), non un
  /// enum: unifica le tre nozioni di §6.4 in un solo campo. Non collide con
  /// "Edizione", già l'entità stessa nel glossario (vedi `CONTEXT.md`).
  TextColumn get printingType => text().nullable()();

  /// Classificazione/rating (es. "Rated T+", deciso su #71) — testo libero,
  /// stesso pattern di [color]/`volume` su `Edizioni`. Nuovo concetto, non
  /// letto da ComicVine: l'AI è l'unica fonte.
  TextColumn get classificazione => text().nullable()();

  /// Descrizione della storia generata dall'AI dalla propria conoscenza del
  /// fumetto specifico (deciso su #71) — non OCR: a differenza degli altri
  /// campi di questa tabella, rischia di allucinare su fumetti meno noti.
  /// `null` se l'AI non riconosce il fumetto con sufficiente sicurezza,
  /// nessun ripiego su ComicVine.
  TextColumn get description => text().nullable()();

  /// L'intera risposta JSON strutturata di Claude (autori, codici
  /// identificativi, posizione qualitativa/bounding box del testo).
  TextColumn get rawResponse => text().nullable()();
  TextColumn get status => textEnum<StatoAnalisiCopertina>().withDefault(
    Constant(StatoAnalisiCopertina.pending.name),
  )();

  /// Motivo di un fallimento — utile dato che non c'è retry automatico.
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// `Identificazione`: il processo — e la riga che lo traccia, 1:1 con una
/// Scansione via `scansioneId` — che genera i Candidati a partire
/// dall'Analisi Copertina di quella Scansione (§6.3, deciso su #53). Stesso
/// pattern a stati di `AnalisiCopertinaTable`. Riga creata quando la
/// pipeline prende in carico la Scansione dopo il completamento
/// dell'Analisi Copertina.
class IdentificazioneTable extends Table {
  @override
  String get tableName => 'identificazione';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get scansioneId => text().references(Scansioni, #id)();
  TextColumn get status => textEnum<StatoIdentificazione>().withDefault(
    Constant(StatoIdentificazione.pending.name),
  )();

  /// Motivo di un fallimento tecnico — nessun retry, come `AnalisiCopertina`.
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
}

/// `Candidati`: un'ipotesi di corrispondenza fra una Scansione e
/// un'Edizione, proposta durante un'Identificazione (§6.3, deciso su #53).
/// N:1 con `IdentificazioneTable`. Colonne tipizzate, non un blob JSON:
/// `edizioneId` è valorizzato solo per `source = interno` (Edizione già
/// catalogata); i campi grezzi (`title`/`seriesName`/`issueNumberLabel`/
/// `publisher`/`year`/`coverImageUrl`) coprono il caso `esterno`
/// (ComicVine), che non ha ancora una riga Edizione propria. `punteggio` è
/// il Punteggio di confidenza 0-100 (#52). `scelto` marca la riga che ha
/// portato alla conferma, per poter tarare a posteriori pesi/soglie
/// dell'algoritmo (placeholder in #52) su dati reali.
class CandidatiTable extends Table {
  @override
  String get tableName => 'candidati';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get identificazioneId =>
      text().references(IdentificazioneTable, #id)();
  TextColumn get source => textEnum<FonteCandidato>()();
  TextColumn get edizioneId => text().nullable().references(Edizioni, #id)();
  TextColumn get title => text().nullable()();
  TextColumn get seriesName => text().nullable()();
  TextColumn get issueNumberLabel => text().nullable()();
  TextColumn get publisher => text().nullable()();
  IntColumn get year => integer().nullable()();
  TextColumn get coverImageUrl => text().nullable()();
  RealColumn get punteggio => real()();
  BoolColumn get scelto => boolean().withDefault(const Constant(false))();

  /// Colonna morta (deciso su #70, rimossa su #73): il supporto description
  /// di ComicVine è stato eliminato — nessuna Edizione lo usa più come fonte
  /// (vedi `AnalisiCopertinaTable.description`, generata dall'AI). Non
  /// rimossa dallo schema: la rimozione di una colonna SQLite via drift
  /// richiede la ricostruzione della tabella, più rischiosa di lasciarla
  /// inutilizzata.
  TextColumn get description => text().nullable()();
}

/// `Creator`: un autore/artista, condiviso tra Edizioni diverse. Nessun
/// vincolo UNIQUE su `name` (deciso su #64): un constraint rigido
/// romperebbe il caso legittimo degli omonimi e non risolve comunque i
/// typo — la prevenzione dei doppioni è compito della UX di
/// ricerca/autocomplete (vedi "Not yet specified" sulla mappa #63), non
/// dello schema.
class Creator extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get name => text()();
}

/// `ComicCreator`: collega un Creator a un'Edizione con un ruolo (deciso
/// su #64). Chiave univoca su (edizioneId, creatorId, ruolo) — non su
/// (edizioneId, creatorId): un autore può comparire più volte sulla
/// stessa Edizione con ruoli diversi (es. "scritto e disegnato da"), e
/// un'Edizione può avere più Creator con lo stesso ruolo (es. due
/// disegnatori). Blocca solo il duplicato esatto (stesso autore, stesso
/// ruolo, stessa edizione, due volte).
class ComicCreator extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get edizioneId => text().references(Edizioni, #id)();
  TextColumn get creatorId => text().references(Creator, #id)();
  TextColumn get ruolo => textEnum<RuoloCreator>()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {edizioneId, creatorId, ruolo},
  ];
}

/// `Tag`: tag personalizzato definito dall'utente (§9, deciso su
/// [Tag personalizzati: nuova entità Tag](https://github.com/saviogiordano/MyComicBrain/issues/82))
/// — nessun vincolo di univocità sul nome, dedup lasciata all'autocomplete
/// in UI (stesso pattern di [Creator], #64). Nome di classe `TagTable`
/// (non `Tag`) per lo stesso motivo di `SerieTable`.
class TagTable extends Table {
  @override
  String get tableName => 'tag';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get name => text()();
}

/// Relazione many-to-many fra Edizione e Tag (§9, deciso su #82).
class EdizioneTag extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get edizioneId => text().references(Edizioni, #id)();
  TextColumn get tagId => text().references(TagTable, #id)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {edizioneId, tagId},
  ];
}

/// `Character`: personaggio catalogabile (§9, deciso su
/// [Personaggio e Genere: tag liberi o entità catalogabili?](https://github.com/saviogiordano/MyComicBrain/issues/84))
/// — entità dedicata sul modello di [Creator], nessun vincolo di univocità
/// sul nome. Distinto dai "Personaggi raffigurati" letti dall'AI
/// sull'Analisi Copertina (`AnalisiCopertinaTable.characters`): nessun
/// collegamento automatico fra i due, stesso principio già valido per gli
/// autori (vedi `ComicsRepository._creaEdizioneDaCandidato`).
class Character extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get name => text()();
}

/// Relazione many-to-many fra Edizione e Character (§9, deciso su #84) —
/// parallela a [ComicCreator] ma senza `ruolo`.
class ComicCharacter extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get edizioneId => text().references(Edizioni, #id)();
  TextColumn get characterId => text().references(Character, #id)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {edizioneId, characterId},
  ];
}

/// Relazione many-to-many fra Edizione e Genere (§9, deciso su #84) — il
/// Genere è un enum chiuso, non un'entità propria: questa tabella collega
/// direttamente il valore enum all'Edizione, senza una tabella `Genere` a
/// sé (a differenza di [Character]/[TagTable], che sono liberi).
class EdizioneGenere extends Table {
  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get edizioneId => text().references(Edizioni, #id)();
  TextColumn get genere => textEnum<GenereEdizione>()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {edizioneId, genere},
  ];
}

/// `Conversazione`: il thread persistito, unico e continuo, degli scambi fra
/// l'utente e l'Assistente (§10, deciso su #122/#128). Tabella normale — un
/// solo record in pratica, vincolo solo applicativo (nessun precedente di
/// singleton Drift nel codebase: le Impostazioni vivono in
/// `SharedPreferences`/`SecureStorage`, non qui).
class ConversazioneTable extends Table {
  @override
  String get tableName => 'conversazione';

  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get createdAt => dateTime()();
}

/// `Messaggio`: un singolo scambio nella Conversazione — domanda
/// dell'utente, risposta dell'Assistente, o messaggio di sistema (§10/§24,
/// deciso su #124/#128). `sottotipoSistema` valorizzato solo per
/// `ruolo = sistema`, assi ortogonali in colonne separate come
/// `Copie.status`/`readingStatus`. `edizioneIds` è il blocco strutturato di
/// un Messaggio assistente (variante A, #125): riferimento vivo (lista di
/// id Edizione, mai denormalizzato) risolto a runtime via
/// `ComicsRepository`, non una tabella ponte — il blocco è scritto una sola
/// volta, è piccolo (tetto di 30 da `cercaEdizioni`), e nessuna query di
/// questa mappa richiede "trova i Messaggi che citano l'Edizione X".
class MessaggioTable extends Table {
  @override
  String get tableName => 'messaggio';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get conversazioneId =>
      integer().references(ConversazioneTable, #id)();
  TextColumn get ruolo => textEnum<RuoloMessaggio>()();
  TextColumn get sottotipoSistema => textEnum<SottotipoSistema>().nullable()();
  TextColumn get testo => text()();
  TextColumn get edizioneIds =>
      text().nullable().map(const StringListConverter())();
  TextColumn get offerte =>
      text().nullable().map(const PulsantiOfferteConverter())();
  DateTimeColumn get createdAt => dateTime()();
}

/// `ValoreStimato`: il Valore stimato di una Copia (§35, deciso su
/// [Mappa — Valore stimato del fumetto tramite API di pricing](https://github.com/saviogiordano/MyComicBrain/issues/157)),
/// 1:1 con `Copie` via `copiaId` — dato calcolato esternamente, tenuto
/// distinto dai campi personali di `Copie` come `AnalisiCopertinaTable` è
/// distinta da `Scansioni`. A differenza di quel gemello (one-shot per
/// Scansione), qui la stessa riga viene ricalcolata più volte sulla stessa
/// Copia (creazione, ogni cambio Condizione, refresh manuale, §35.3): niente
/// `avvia*` che inserisce sempre una riga nuova, un `uniqueKeys` su
/// `copiaId` garantisce il 1:1. Un fallimento transitorio
/// (`status = fallita`) non cancella un `value`/`completedAt` precedenti
/// (deciso su #161) — un valore già noto resta più utile di nessun valore,
/// anche se non più freschissimo.
class ValoreStimatoTable extends Table {
  @override
  String get tableName => 'valore_stimato';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get copiaId => text().references(Copie, #id)();
  TextColumn get status => textEnum<StatoValoreStimato>()();

  /// Sempre in EUR (§35) — la conversione dalla valuta nativa della fonte
  /// avviene nel client (`PriceChartingClient`), non qui.
  RealColumn get value => real().nullable()();
  TextColumn get errorMessage => text().nullable()();

  /// Il timestamp "Aggiornato il..." mostrato in Scheda (§35.3) — anche per
  /// `nonDisponibile`, per poter mostrare da quando è noto quello stato.
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {copiaId},
  ];
}

/// `OffertaPreferita`: il riferimento a un annuncio salvato (§37.7). Solo
/// dati nostri, id e link: titolo, foto, prezzo, spedizione, venditore e
/// condizione dell'annuncio non devono mai avere una colonna, perché i
/// termini delle fonti vietano di conservarli (ADR-0010).
@DataClassName('OffertaPreferitaData')
class OffertePreferiteTable extends Table {
  @override
  String get tableName => 'offerte_preferite';

  TextColumn get id => text().clientDefault(uuidV7)();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get fonte => textEnum<FonteOfferte>()();

  /// L'id dell'annuncio sulla fonte.
  TextColumn get annuncioId => text()();
  TextColumn get link => text()();

  /// Il fumetto cercato, come Serie o titolo.
  TextColumn get titoloCercato => text()();
  TextColumn get numeroCercato => text().nullable()();

  /// Null: "Qualsiasi", o non riconosciuta.
  TextColumn get linguaCercata => textEnum<LinguaFumetto>().nullable()();

  /// I collegamenti si azzerano se l'Edizione o la Serie viene eliminata: la
  /// preferita resta.
  TextColumn get edizioneId => text().nullable().references(Edizioni, #id)();
  TextColumn get serieId => text().nullable().references(SerieTable, #id)();

  /// I `MotivoCorrispondenza` di un'Offerta "Da verificare", per nome; null
  /// se corrispondeva.
  TextColumn get motiviDaVerificare =>
      text().nullable().map(const StringListConverter())();

  /// Quando l'annuncio è stato visto finito.
  DateTimeColumn get scadutaIl => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  /// Una sola preferita per annuncio in ogni Collezione.
  @override
  List<Set<Column>> get uniqueKeys => [
    {fonte, annuncioId},
  ];
}

/// Una Modifica in sospeso della Replica locale (ADR-0008): una scrittura o
/// un'eliminazione su una tabella replicata, non ancora accolta da Supabase.
/// La scrivono i trigger di `RegistroModifiche`, solo quando il database è
/// aperto come Replica; in Modalità locale resta vuota. [id] è l'id
/// dell'operazione per `applica_modifiche`, [sequenza] l'ordine in cui
/// caricarle. [valori] è un oggetto JSON con i campi scritti (tutti per un
/// inserimento, solo quelli cambiati per una modifica), null per
/// un'eliminazione; tutti i campi di una voce hanno lo stesso [hlc].
///
/// Una voce che `applica_modifiche` ha rifiutato per un errore nei dati è
/// una Modifica rifiutata (#225): resta qui con [rifiutataCodice],
/// [rifiutataMessaggio] e la [rifiutataVersione] dell'app che l'ha
/// inviata, e trattiene le voci successive della stessa riga.
@DataClassName('VoceRegistro')
class RegistroModificheTable extends Table {
  @override
  String get tableName => 'registro_modifiche';

  IntColumn get sequenza => integer().autoIncrement()();
  TextColumn get id => text().unique()();
  TextColumn get tabella => text()();
  TextColumn get riga => text()();
  TextColumn get tipo => textEnum<TipoVoceRegistro>()();
  TextColumn get valori => text().nullable()();
  TextColumn get hlc => text()();
  TextColumn get rifiutataCodice => text().nullable()();
  TextColumn get rifiutataMessaggio => text().nullable()();
  TextColumn get rifiutataVersione => text().nullable()();
}

/// L'orologio ibrido (HLC) della Replica (ADR-0008): una sola riga con l'id
/// del device, generato alla prima apertura come Replica, e l'ultimo
/// timestamp emesso o ricevuto. Lo fanno avanzare i trigger del registro e
/// `RegistroModifiche.ricevi`.
@DataClassName('OrologioHlc')
class OrologioHlcTable extends Table {
  @override
  String get tableName => 'orologio_hlc';

  IntColumn get id => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get dispositivo => text()();
  TextColumn get ultimo => text()();
}

/// Dove è arrivata la Sincronizzazione della Replica (ADR-0008): una sola
/// riga, creata dal primo download riuscito. [cursore] è quello opaco di
/// `cambiamenti_da` da cui riparte il prossimo pull; senza riga la Replica
/// non è ancora stata scaricata. [ultima] è l'istante dell'ultima
/// sincronizzazione completa.
@DataClassName('StatoSincronizzazioneReplica')
class StatoSincronizzazioneTable extends Table {
  @override
  String get tableName => 'stato_sincronizzazione';

  IntColumn get id => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
  TextColumn get cursore => text()();
  DateTimeColumn get ultima => dateTime()();
}

/// La coda dei file della Replica da caricare su Storage (ADR-0008): un
/// file per riga, con il bucket della colonna immagine che lo usa e il
/// percorso come sta nella Replica. La scrivono dei trigger `TEMP` sulle
/// colonne immagine, insieme alla voce del registro, e la svuota la
/// Sincronizzazione prima del push. In Modalità locale resta vuota.
@DataClassName('FileInCoda')
class CodaFileTable extends Table {
  @override
  String get tableName => 'coda_file';

  TextColumn get bucket => text()();
  TextColumn get percorso => text()();

  @override
  Set<Column<Object>> get primaryKey => {bucket, percorso};
}

@DriftDatabase(
  tables: [
    Opere,
    SerieTable,
    Edizioni,
    Copie,
    Scansioni,
    AnalisiCopertinaTable,
    IdentificazioneTable,
    CandidatiTable,
    Creator,
    ComicCreator,
    TagTable,
    EdizioneTag,
    Character,
    ComicCharacter,
    EdizioneGenere,
    ConversazioneTable,
    MessaggioTable,
    ValoreStimatoTable,
    OffertePreferiteTable,
    RegistroModificheTable,
    OrologioHlcTable,
    StatoSincronizzazioneTable,
    CodaFileTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Il costruttore che accetta un [QueryExecutor] opzionale è necessario
  /// per i test in memoria (vedi `test/core/data/comics_repository_test.dart`).
  AppDatabase([QueryExecutor? executor])
    : replica = false,
      super(executor ?? _open());

  /// La Replica locale di un Profilo: a ogni apertura installa i trigger del
  /// registro delle Modifiche in sospeso.
  AppDatabase.replica(super.e) : replica = true;

  /// Se il database è una Replica locale (ADR-0008) e non la Modalità locale.
  final bool replica;

  @override
  int get schemaVersion => 22;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      if (replica) await RegistroModifiche(this).installa();
    },
    onUpgrade: stepByStep(
      from21To22: (m, schema) async {
        await m.addColumn(schema.messaggio, schema.messaggio.offerte);
      },
      from20To21: (m, schema) async {
        await m.createTable(schema.offertePreferite);
        // Il server non ha mai mandato le preferite a questa Replica: si
        // rilegge tutto dall'inizio, eliminazioni comprese.
        await m.database.customStatement(
          "UPDATE stato_sincronizzazione SET cursore = '0'",
        );
      },
      from19To20: (m, schema) async {
        await m.addColumn(
          schema.registroModifiche,
          schema.registroModifiche.rifiutataCodice,
        );
        await m.addColumn(
          schema.registroModifiche,
          schema.registroModifiche.rifiutataMessaggio,
        );
        await m.addColumn(
          schema.registroModifiche,
          schema.registroModifiche.rifiutataVersione,
        );
      },
      from18To19: (m, schema) async {
        await m.createTable(schema.codaFile);
        // Una Replica già sincronizzata ha cover e Scansioni create prima
        // della coda: si caricano al prossimo push. La Modalità locale non
        // ha mai lo stato della Sincronizzazione.
        for (final (tabella, colonna, bucket) in const [
          ('edizioni', 'cover_image', 'covers'),
          ('serie', 'cover_image', 'covers'),
          ('scansioni', 'image', 'scansioni'),
        ]) {
          await m.database.customStatement(
            'INSERT OR IGNORE INTO coda_file (bucket, percorso) '
            "SELECT '$bucket', \"$colonna\" FROM \"$tabella\" "
            'WHERE EXISTS (SELECT 1 FROM stato_sincronizzazione) '
            "AND \"$colonna\" IS NOT NULL AND \"$colonna\" NOT LIKE 'http://%' "
            "AND \"$colonna\" NOT LIKE 'https://%'",
          );
        }
      },
      from17To18: (m, schema) async {
        await m.createTable(schema.statoSincronizzazione);
      },
      from16To17: (m, schema) async {
        await m.createTable(schema.registroModifiche);
        await m.createTable(schema.orologioHlc);
      },
      from15To16: (m, schema) async {
        // Id interi → uuid v7 (ADR-0008, #204). Ogni vecchio id diventa un
        // uuid deterministico: istante 2020-09-13 + id millisecondi (prima
        // di ogni riga nuova, nello stesso ordine), poi l'indice della
        // tabella e l'id nella coda per l'unicità fra tabelle. Le chiavi
        // esterne si convertono con l'indice della tabella riferita.
        const indice = {
          'opere': 1,
          'serie': 2,
          'edizioni': 3,
          'copie': 4,
          'scansioni': 5,
          'analisi_copertina': 6,
          'identificazione': 7,
          'candidati': 8,
          'creator': 9,
          'comic_creator': 10,
          'tag': 11,
          'edizione_tag': 12,
          'character': 13,
          'comic_character': 14,
          'edizione_genere': 15,
          'valore_stimato': 16,
        };
        String uuid(String tabella, String colonna) =>
            'CASE WHEN $colonna IS NULL THEN NULL ELSE '
            "printf('%08x-%04x-7000-8%03x-%012x', "
            '(1600000000000 + $colonna) >> 16, '
            '(1600000000000 + $colonna) & 65535, '
            '${indice[tabella]}, $colonna) END';
        Future<void> converti(
          TableInfo<Table, dynamic> tabella,
          Map<String, String> chiaviEsterne,
        ) async {
          final colonne = {
            for (final c in tabella.$columns) c.$name: c,
          };
          await m.alterTable(
            TableMigration(
              tabella,
              columnTransformer: {
                colonne['id']!: CustomExpression<String>(
                  uuid(tabella.actualTableName, 'id'),
                ),
                for (final MapEntry(key: colonna, value: riferita)
                    in chiaviEsterne.entries)
                  colonne[colonna]!: CustomExpression<String>(
                    uuid(riferita, colonna),
                  ),
              },
            ),
          );
        }

        await converti(schema.opere, {});
        await converti(schema.serie, {});
        await converti(schema.edizioni, {
          'opera_id': 'opere',
          'serie_id': 'serie',
        });
        await converti(schema.scansioni, {});
        await converti(schema.copie, {
          'edizione_id': 'edizioni',
          'scansione_id': 'scansioni',
        });
        await converti(schema.valoreStimato, {'copia_id': 'copie'});
        await converti(schema.analisiCopertina, {'scansione_id': 'scansioni'});
        await converti(schema.identificazione, {'scansione_id': 'scansioni'});
        await converti(schema.candidati, {
          'identificazione_id': 'identificazione',
          'edizione_id': 'edizioni',
        });
        await converti(schema.creator, {});
        await converti(schema.comicCreator, {
          'edizione_id': 'edizioni',
          'creator_id': 'creator',
        });
        await converti(schema.tag, {});
        await converti(schema.edizioneTag, {
          'edizione_id': 'edizioni',
          'tag_id': 'tag',
        });
        await converti(schema.character, {});
        await converti(schema.comicCharacter, {
          'edizione_id': 'edizioni',
          'character_id': 'character',
        });
        await converti(schema.edizioneGenere, {'edizione_id': 'edizioni'});
        await m.database.customStatement(
          'UPDATE messaggio SET edizione_ids = ( '
          'SELECT json_group_array(nuovo) FROM ( '
          "SELECT ${uuid('edizioni', 'value')} AS nuovo "
          'FROM json_each(messaggio.edizione_ids) ORDER BY key)) '
          'WHERE edizione_ids IS NOT NULL',
        );
      },
      from14To15: (m, schema) async {
        await m.addColumn(schema.copie, schema.copie.forSale);
      },
      from13To14: (m, schema) async {
        await m.addColumn(schema.copie, schema.copie.purchasePriceCurrency);
        await m.addColumn(schema.copie, schema.copie.valutazione);
      },
      from12To13: (m, schema) async {
        await m.createTable(schema.valoreStimato);
      },
      from11To12: (m, schema) async {
        await m.createTable(schema.conversazione);
        await m.createTable(schema.messaggio);
      },
      from10To11: (m, schema) async {
        await m.addColumn(schema.serie, schema.serie.coverImage);
      },
      from9To10: (m, schema) async {
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.year,
        );
      },
      from8To9: (m, schema) async {
        await m.addColumn(schema.edizioni, schema.edizioni.year);
        await m.addColumn(schema.edizioni, schema.edizioni.format);
        await m.createTable(schema.tag);
        await m.createTable(schema.edizioneTag);
        await m.createTable(schema.character);
        await m.createTable(schema.comicCharacter);
        await m.createTable(schema.edizioneGenere);
      },
      from7To8: (m, schema) async {
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.printingType,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.classificazione,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.description,
        );
        await m.addColumn(schema.edizioni, schema.edizioni.printingType);
        await m.addColumn(schema.edizioni, schema.edizioni.classificazione);
      },
      from6To7: (m, schema) async {
        await m.addColumn(schema.candidati, schema.candidati.description);
      },
      from5To6: (m, schema) async {
        await m.createTable(schema.creator);
        await m.createTable(schema.comicCreator);
        await m.addColumn(schema.edizioni, schema.edizioni.volume);
        await m.addColumn(schema.edizioni, schema.edizioni.description);
      },
      from4To5: (m, schema) async {
        await m.addColumn(schema.serie, schema.serie.issn);
        await m.addColumn(schema.edizioni, schema.edizioni.releaseDate);
        await m.addColumn(schema.edizioni, schema.edizioni.coverPrice);
        await m.addColumn(schema.edizioni, schema.edizioni.pageCount);
        await m.addColumn(schema.edizioni, schema.edizioni.language);
        await m.addColumn(schema.edizioni, schema.edizioni.color);
        await m.addColumn(schema.edizioni, schema.edizioni.ean);
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.releaseDate,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.pageCount,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.language,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.color,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.issn,
        );
      },
      from1To2: (m, schema) async {
        await m.dropColumn(schema.scansioni, 'ocr_text');
        await m.dropColumn(schema.scansioni, 'recognition_status');
        await m.dropColumn(schema.scansioni, 'confidence');
        await m.createTable(schema.analisiOcr);
      },
      from2To3: (m, schema) async {
        await m.renameTable(schema.analisiCopertina, 'analisi_ocr');
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.characters,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.coverStyleTags,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.visualElementTags,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.recognizedPublisherLogo,
        );
        await m.addColumn(
          schema.analisiCopertina,
          schema.analisiCopertina.recognizedSeriesLogo,
        );
      },
      from3To4: (m, schema) async {
        await m.createTable(schema.identificazione);
        await m.createTable(schema.candidati);
        await m.addColumn(schema.copie, schema.copie.scansioneId);
      },
    ),
  );

  static QueryExecutor _open() => driftDatabase(
    name: 'mycomicbrain',
    native: const DriftNativeOptions(
      // Il default è Documents, che su iOS finisce nel backup iCloud ed è
      // esposto all'utente. Application Support è la scelta corretta per
      // un database interno.
      databaseDirectory: getApplicationSupportDirectory,
    ),
  );
}
