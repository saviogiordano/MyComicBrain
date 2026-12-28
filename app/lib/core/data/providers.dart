import 'dart:async';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mycomicbrain/core/auth/session_controller.dart';
import 'package:mycomicbrain/core/data/analisi_copertina_pipeline.dart';
import 'package:mycomicbrain/core/data/assistente_client.dart';
import 'package:mycomicbrain/core/data/assistente_orchestrator.dart';
import 'package:mycomicbrain/core/data/claude_assistente_client.dart';
import 'package:mycomicbrain/core/data/claude_cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/comic_vine_client.dart';
import 'package:mycomicbrain/core/data/comics_repository.dart';
import 'package:mycomicbrain/core/data/copertina_downloader.dart';
import 'package:mycomicbrain/core/data/cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/drift_comics_repository.dart';
import 'package:mycomicbrain/core/data/identificazione_pipeline.dart';
import 'package:mycomicbrain/core/data/image_crop_service.dart';
import 'package:mycomicbrain/core/data/locale_assistente_client.dart';
import 'package:mycomicbrain/core/data/locale_cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/data/openai_assistente_client.dart';
import 'package:mycomicbrain/core/data/openai_cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/openrouter_assistente_client.dart';
import 'package:mycomicbrain/core/data/openrouter_cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/preferences_shared_preferences_adapter.dart';
import 'package:mycomicbrain/core/data/price_charting_client.dart';
import 'package:mycomicbrain/core/data/registro_modifiche.dart';
import 'package:mycomicbrain/core/data/repliche_profilo.dart';
import 'package:mycomicbrain/core/data/scansione_storage.dart';
import 'package:mycomicbrain/core/data/secure_storage_flutter_adapter.dart';
import 'package:mycomicbrain/core/data/settings_repository.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/canale_sincronizzazione.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/motore_sincronizzazione.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/sincronizzatore.dart';
import 'package:mycomicbrain/core/data/speech_to_text_service.dart';
import 'package:mycomicbrain/core/data/supabase/archivio_conversazione_supabase.dart';
import 'package:mycomicbrain/core/domain/ai_provider.dart';
import 'package:mycomicbrain/core/domain/analisi_copertina.dart';
import 'package:mycomicbrain/core/domain/conversazione.dart';
import 'package:mycomicbrain/core/domain/edizione_dettaglio.dart';
import 'package:mycomicbrain/core/domain/identificazione.dart';
import 'package:mycomicbrain/core/domain/serie_dettaglio.dart';
import 'package:mycomicbrain/core/domain/serie_lista.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// L'istanza di `SharedPreferences` risolta prima di `runApp` (vedi
/// `main.dart`) e passata come override — usata per la persistenza dei
/// filtri della Collezione (§9, deciso su #85). Il valore di default lancia
/// di proposito: un consumatore che la legge senza che `main.dart` l'abbia
/// sostituita è un errore di bootstrap, non un caso da gestire in UI.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(
    'sharedPreferencesProvider non sostituito prima di runApp',
  ),
);

/// Se l'AI è accesa su questo dispositivo, per i widget: accenderla o
/// spegnerla aggiorna subito Impostazioni, riepilogo, Dashboard e Cerca.
class AiAbilitataNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).aiAbilitata;

  /// Riaccesa, riparte ciò che era rimasto `pending`. Le Scansioni mai
  /// mandate al riconoscimento partono da "Fine" nel riepilogo.
  Future<void> imposta({required bool abilitata}) async {
    state = abilitata;
    await ref
        .read(settingsRepositoryProvider)
        .impostaAiAbilitata(abilitata: abilitata);
    if (abilitata && !ref.read(senzaReteProvider)) {
      unawaited(ref.read(analisiCopertinaPipelineProvider).avviaInAttesa());
    }
  }
}

final aiAbilitataProvider = NotifierProvider<AiAbilitataNotifier, bool>(
  AiAbilitataNotifier.new,
);

final copertinaDownloaderProvider = Provider<CopertinaDownloader>(
  (ref) => CopertinaDownloader(),
);

/// Il `SettingsRepository` (§12, schema deciso su #101, implementato su
/// #105): unico punto di accesso alle Impostazioni per lo schermo omonimo
/// (#107) e per i client AI/ComicVine migrati su #106.
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final repository = SettingsRepository(
    preferences: SharedPreferencesAdapter(ref.watch(sharedPreferencesProvider)),
    secureStorage: const FlutterSecureStorageAdapter(),
  );
  // Semina i due ruoli Visivo/Testuale dalla configurazione singola
  // preesistente al primo avvio dopo lo split (ADR-0001, #127) — stesso
  // pattern fire-and-forget di `comicsRepositoryProvider` sotto.
  unawaited(repository.migraSeNecessario());
  return repository;
});

/// Il catalogo della Modalità locale. Oltre che da [comicsRepositoryProvider]
/// senza sessione, è letto direttamente da ciò che riguarda i dati locali
/// anche con un Profilo autenticato (dati da importare, ADR-0005).
final driftComicsRepositoryProvider = Provider<DriftComicsRepository>((ref) {
  final repository = DriftComicsRepository(
    ref.watch(appDatabaseProvider),
    copertinaDownloader: ref.watch(copertinaDownloaderProvider),
  );
  // Ripara le Serie duplicate create prima della deduplica di
  // `aggiungiSerie` (bug osservato: il contatore "serie" della Dashboard
  // contava una riga per scansione invece che per collana).
  unawaited(repository.unisciSerieDuplicate());
  return repository;
});

/// Il client Supabase, sostituito da `main.dart`; `null` nei test che non
/// lo sostituiscono, dove l'app resta tutta su drift.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) => null);

/// L'id dell'utente Supabase autenticato, `null` in Modalità locale. Segue
/// il Profilo di `SessionController`, l'unico punto in cui la sessione
/// cambia (#171).
final idUtenteSupabaseProvider = Provider<String?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  final email = ref.watch(
    sessionControllerProvider.select((stato) => stato.profilo?.email),
  );
  return email == null ? null : client.auth.currentUser?.id;
});

/// Le Replica locali dei Profili autenticati su questo device (ADR-0008).
final replicheProfiloProvider = Provider<ReplicheProfilo>((ref) {
  final repliche = ReplicheProfilo();
  ref.onDispose(repliche.chiudi);
  return repliche;
});

/// Sceglie il database dalla sessione (ADR-0008): nessuna sessione → la
/// Modalità locale; Profilo autenticato → la sua Replica locale, con la
/// Conversazione su Supabase. Login e logout ricostruiscono tutto ciò che
/// dipende da qui.
final comicsRepositoryProvider = Provider<ComicsRepository>((ref) {
  final userId = ref.watch(idUtenteSupabaseProvider);
  if (userId == null) return ref.watch(driftComicsRepositoryProvider);
  final repliche = ref.watch(replicheProfiloProvider);
  final conversazione = ArchivioConversazioneSupabase(
    ref.watch(supabaseClientProvider)!,
  );
  ref.onDispose(conversazione.chiudi);
  return DriftComicsRepository(
    repliche.database(userId),
    // Le cover salvate sul device stanno nella cartella del Profilo, che il
    // logout cancella.
    copertinaDownloader: CopertinaDownloader(
      baseDirectory: () => repliche.cartellaDati(userId),
    ),
    conversazione: conversazione,
  );
});

/// Le Offerte preferite, nello stesso database di [comicsRepositoryProvider].
final offertePreferiteRepositoryProvider = Provider<OffertePreferiteRepository>(
  (ref) {
    final userId = ref.watch(idUtenteSupabaseProvider);
    return OffertePreferiteRepository(
      userId == null
          ? ref.watch(appDatabaseProvider)
          : ref.watch(replicheProfiloProvider).database(userId),
    );
  },
);

/// Il motore di Sincronizzazione della Replica del Profilo autenticato
/// (ADR-0008), `null` in Modalità locale. Parte appena c'è un Profilo
/// (`MyComicBrainApp` lo tiene vivo) e si ferma al logout.
final motoreSincronizzazioneProvider = Provider<MotoreSincronizzazione?>((
  ref,
) {
  final userId = ref.watch(idUtenteSupabaseProvider);
  final client = ref.watch(supabaseClientProvider);
  if (userId == null || client == null) return null;
  final db = ref.watch(replicheProfiloProvider).database(userId);
  final registro = RegistroModifiche(db);
  final motore = MotoreSincronizzazione(
    sincronizzatore: Sincronizzatore(
      db: db,
      canale: CanaleSupabase(client, userId: userId),
      userId: userId,
      cartellaProfilo: () =>
          ref.read(replicheProfiloProvider).cartellaDati(userId),
      versioneApp: () async {
        final info = await PackageInfo.fromPlatform();
        return '${info.version}+${info.buildNumber}';
      },
    ),
    rete: ReteConnectivity(),
    // Le scritture locali: anche il pull scrive, ma senza registro, quindi
    // conta solo una scrittura che lascia Modifiche in sospeso.
    scritture: db
        .tableUpdates(
          TableUpdateQuery.allOf([
            for (final t in db.allTables)
              if (RegistroModifiche.tabelleReplicate.contains(
                t.actualTableName,
              ))
                TableUpdateQuery.onTable(t),
          ]),
        )
        .asyncMap((_) => registro.conteggio())
        .where((n) => n > 0),
  );
  final ciclo = AppLifecycleListener(
    onResume: motore.tornaInPrimoPiano,
    onHide: motore.vaInBackground,
  );
  ref.onDispose(() {
    ciclo.dispose();
    unawaited(motore.chiudi());
  });
  unawaited(motore.avvia());
  return motore;
});

/// Lo stato della Sincronizzazione per la UI (#217).
final statoSincronizzazioneProvider = StreamProvider<StatoSincronizzazione?>(
  (ref) =>
      ref.watch(motoreSincronizzazioneProvider)?.stati ?? Stream.value(null),
);

final imageCropServiceProvider = Provider<ImageCropService>(
  (ref) => ImageCropService(),
);

/// Cambio della cover di un'Edizione o di una Serie, con gli stessi
/// componenti della Scansione: la fotocamera è lo scanner nativo
/// (`cunning_document_scanner`, il riquadro che aggancia il fumetto), la
/// galleria è `image_picker`; poi la foto passa dall'editor di ritaglio con
/// le proporzioni della cover. Restituisce il file ritagliato (temporaneo,
/// da salvare con `salvaCoverLocale`) o null se l'utente annulla. Gli
/// errori dello scanner (permesso negato) arrivano al chiamante.
/// Sostituibile nei test, dove non ci sono i plugin nativi.
final scegliCoverRitagliataProvider =
    Provider<Future<String?> Function(ImageSource sorgente)>((ref) {
      final ritaglio = ref.watch(imageCropServiceProvider);
      return (sorgente) async {
        final String? scelta;
        if (sorgente == ImageSource.camera) {
          final pagine = await CunningDocumentScanner.getPictures(noOfPages: 1);
          scelta = (pagine == null || pagine.isEmpty) ? null : pagine.first;
        } else {
          scelta = (await ImagePicker().pickImage(source: sorgente))?.path;
        }
        if (scelta == null) return null;
        // Il controller nativo appena chiuso è ancora in animazione: iOS
        // rifiuta di presentare l'editor sopra, che non comparirebbe.
        await Future<void>.delayed(const Duration(milliseconds: 600));
        final ritagliata = await ritaglio.ritagliaFoto(scelta);
        if (sorgente == ImageSource.camera) {
          try {
            await CunningDocumentScanner.cleanCache();
          } on CunningDocumentScannerException {
            // Best-effort: il ritaglio è già un file a parte.
          }
        }
        return ritagliata;
      };
    });

/// Le Scansioni di un Profilo autenticato stanno nella sua cartella, come
/// le cover della sua Replica (ADR-0008).
final scansioneStorageProvider = Provider<ScansioneStorage>((ref) {
  final userId = ref.watch(idUtenteSupabaseProvider);
  if (userId == null) return ScansioneStorage();
  final repliche = ref.watch(replicheProfiloProvider);
  return ScansioneStorage(baseDirectory: () => repliche.cartellaDati(userId));
});

/// Il file sul device dell'immagine di una Scansione, per valore di
/// `Scansioni.image` — da usare per mostrarla, mai il valore grezzo: il
/// percorso assoluto salvato punta al container iOS dell'installazione
/// che l'ha scritto, che cambia a ogni reinstallazione (segnalato da
/// utente: miniature delle Scansioni in sospeso sparite).
final FutureProviderFamily<String, String> fileScansioneProvider =
    FutureProvider.family<String, String>(
      (ref, image) => ref.watch(scansioneStorageProvider).risolvi(image),
    );

final claudeCoverAnalysisClientProvider = Provider<ClaudeCoverAnalysisClient>(
  (ref) => ClaudeCoverAnalysisClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

final openAiCoverAnalysisClientProvider = Provider<OpenAiCoverAnalysisClient>(
  (ref) => OpenAiCoverAnalysisClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

final openRouterCoverAnalysisClientProvider =
    Provider<OpenRouterCoverAnalysisClient>(
      (ref) => OpenRouterCoverAnalysisClient(
        settingsRepository: ref.watch(settingsRepositoryProvider),
      ),
    );

final localeCoverAnalysisClientProvider = Provider<LocaleCoverAnalysisClient>(
  (ref) => LocaleCoverAnalysisClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

/// Il client AI per uno specifico [AiProvider], indipendentemente da quale
/// sia l'attivo (§12, deciso dopo #111: la schermata Impostazioni mostra
/// tutti i provider insieme e deve poter verificare la connessione di
/// ciascuna card anche quando non è quella attiva). Punto di override unico
/// per i test, dato che le implementazioni concrete
/// (`claudeCoverAnalysisClientProvider` e affini) sono tipizzate sulla
/// classe concreta e non sull'interfaccia [CoverAnalysisClient].
final ProviderFamily<CoverAnalysisClient, AiProvider>
coverAnalysisClientPerProvider =
    Provider.family<CoverAnalysisClient, AiProvider>((ref, provider) {
      return switch (provider) {
        AiProvider.openai => ref.watch(openAiCoverAnalysisClientProvider),
        AiProvider.claude => ref.watch(claudeCoverAnalysisClientProvider),
        AiProvider.openRouter => ref.watch(
          openRouterCoverAnalysisClientProvider,
        ),
        AiProvider.locale => ref.watch(localeCoverAnalysisClientProvider),
      };
    });

/// Il client del provider AI configurato per l'Analisi Copertina, letto a
/// runtime dalle Impostazioni (§12, deciso su #101/#102, migrato su #106) —
/// non più a build-time. Default a Claude quando l'utente non ha ancora
/// scelto un provider (nessuno schermo Impostazioni funzionante prima di
/// #107). OpenRouter/Locale hanno un client implementato da #109.
final coverAnalysisClientProvider = Provider<CoverAnalysisClient>((ref) {
  final providerAi =
      ref
          .watch(settingsRepositoryProvider)
          .providerAi(RuoloProviderAi.visivo) ??
      AiProvider.claude;
  return ref.watch(coverAnalysisClientPerProvider(providerAi));
});

final claudeAssistenteClientProvider = Provider<ClaudeAssistenteClient>(
  (ref) => ClaudeAssistenteClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

final openAiAssistenteClientProvider = Provider<OpenAiAssistenteClient>(
  (ref) => OpenAiAssistenteClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

final openRouterAssistenteClientProvider = Provider<OpenRouterAssistenteClient>(
  (ref) => OpenRouterAssistenteClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

final localeAssistenteClientProvider = Provider<LocaleAssistenteClient>(
  (ref) => LocaleAssistenteClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

/// Il client dell'Assistente per uno specifico [AiProvider] (ruolo
/// [RuoloProviderAi.testuale]), indipendentemente da quale sia l'attivo —
/// stesso motivo di [coverAnalysisClientPerProvider] per il ruolo Visivo.
final ProviderFamily<AssistenteClient, AiProvider> assistenteClientPerProvider =
    Provider.family<AssistenteClient, AiProvider>((ref, provider) {
      return switch (provider) {
        AiProvider.openai => ref.watch(openAiAssistenteClientProvider),
        AiProvider.claude => ref.watch(claudeAssistenteClientProvider),
        AiProvider.openRouter => ref.watch(openRouterAssistenteClientProvider),
        AiProvider.locale => ref.watch(localeAssistenteClientProvider),
      };
    });

/// Il client del Provider AI Testuale configurato per l'Assistente (§10),
/// letto a runtime dalle Impostazioni — stesso pattern di
/// [coverAnalysisClientProvider] per il ruolo Visivo. Default a Claude
/// quando l'utente non ha ancora scelto un provider Testuale.
final assistenteClientProvider = Provider<AssistenteClient>((ref) {
  final providerAi =
      ref
          .watch(settingsRepositoryProvider)
          .providerAi(RuoloProviderAi.testuale) ??
      AiProvider.claude;
  return ref.watch(assistenteClientPerProvider(providerAi));
});

/// Speech-to-text on-device per il microfono di Cerca (§10, deciso su #120,
/// implementato su
/// [Integrare lo speech-to-text on-device nell'input di Cerca](https://github.com/saviogiordano/MyComicBrain/issues/138)).
/// Un solo `Provider` semplice, non un `Provider.family`: a differenza dei
/// client AI non dipende dalle Impostazioni, un'unica istanza per tutta
/// l'app basta.
final speechToTextServiceProvider = Provider<SpeechToTextService>(
  (ref) => PluginSpeechToTextService(),
);

/// Orchestratore dell'Assistente (§10, deciso su
/// [Implementare l'orchestratore LLM Testuale con tool-calling](https://github.com/saviogiordano/MyComicBrain/issues/132)):
/// invia i messaggi dell'utente al Provider AI Testuale configurato,
/// esegue le tool call sulle query di `ComicsRepository` e persiste
/// Conversazione/Messaggio.
final assistenteOrchestratorProvider = Provider<AssistenteOrchestrator>((ref) {
  return AssistenteOrchestrator(
    repository: ref.watch(comicsRepositoryProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
    client: ref.watch(assistenteClientProvider),
  );
});

/// `true` se il ruolo Testuale ha i dati minimi per una chiamata (§10,
/// deciso su [UX quando il Provider AI Testuale non è configurato](https://github.com/saviogiordano/MyComicBrain/issues/123)) —
/// pilota il banner bloccante della schermata Cerca (#137). Non un
/// `StreamProvider`: `SettingsRepository` non espone un flusso di modifiche,
/// quindi `impostazioni_page.dart` invalida esplicitamente questo provider
/// dopo ogni scrittura sul ruolo Testuale, soddisfacendo il requisito di
/// reattività "senza refresh manuale" di #123 senza introdurre un
/// osservatore delle Impostazioni a sé.
final assistenteConfiguratoProvider = FutureProvider<bool>((ref) async {
  if (!ref.watch(aiAbilitataProvider)) return false;
  return ref
      .watch(settingsRepositoryProvider)
      .configurato(RuoloProviderAi.testuale);
});

/// Id dell'unica Conversazione dell'Assistente (§10, #128), creandola se non
/// esiste ancora — stesso singleton applicativo di
/// `ComicsRepository.getOrCreaConversazione`.
final conversazioneIdProvider = FutureProvider<int>((ref) {
  return ref.watch(comicsRepositoryProvider).getOrCreaConversazione();
});

/// I Messaggi della Conversazione, per id (#128) — la schermata Cerca (#137)
/// ne osserva il flusso per riflettere in tempo reale sia l'invio
/// dell'utente sia la risposta persistita da [assistenteOrchestratorProvider].
final StreamProviderFamily<List<Messaggio>, int> messaggiProvider =
    StreamProvider.family<List<Messaggio>, int>((ref, conversazioneId) {
      return ref.watch(comicsRepositoryProvider).watchMessaggi(conversazioneId);
    });

final comicVineClientProvider = Provider<ComicVineClient>(
  (ref) => ComicVineHttpClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

/// Il client PriceCharting (§35, ADR-0006) — un'unica istanza per l'intera
/// app, condizione per il throttling per-istanza del rate-limit in
/// `PriceChartingHttpClient._rispettaRateLimit`.
final priceChartingClientProvider = Provider<PriceChartingClient>(
  (ref) => PriceChartingHttpClient(
    settingsRepository: ref.watch(settingsRepositoryProvider),
  ),
);

/// Orchestratore dell'Identificazione (§6.3, #53/#57): genera e persiste i
/// Candidati di una Scansione a partire dalla sua Analisi Copertina già
/// `completata`. Agganciato in automatico da `analisiCopertinaPipelineProvider`
/// (#58) — nessun trigger manuale.
final identificazionePipelineProvider = Provider<IdentificazionePipeline>((
  ref,
) {
  return IdentificazionePipeline(
    repository: ref.watch(comicsRepositoryProvider),
    comicVineClient: ref.watch(comicVineClientProvider),
  );
});

/// Pipeline di analisi copertina di fine batch (§6.1, §6.2, #32, #49),
/// triggerata da "Fine" nel riepilogo. A completamento di ogni Analisi
/// Copertina, aggancia subito l'Identificazione (#58).
final analisiCopertinaPipelineProvider = Provider<AnalisiCopertinaPipeline>((
  ref,
) {
  final settings = ref.watch(settingsRepositoryProvider);
  return AnalisiCopertinaPipeline(
    repository: ref.watch(comicsRepositoryProvider),
    client: ref.watch(coverAnalysisClientProvider),
    identificazionePipeline: ref.watch(identificazionePipelineProvider),
    risolviImmagine: ref.watch(scansioneStorageProvider).risolvi,
    aiAbilitata: () => settings.aiAbilitata,
  );
});

/// Le Scansioni accodate senza rete partono dopo ogni ciclo di
/// Sincronizzazione riuscito (ADR-0008, #210): c'è la rete e le loro
/// immagini sono già su Storage. Vale anche all'apertura dell'app, per
/// quelle accodate prima di chiuderla. Va tenuto vivo finché c'è un
/// Profilo, come [motoreSincronizzazioneProvider].
final avvioScansioniInAttesaProvider = Provider<void>((ref) {
  ref.listen(statoSincronizzazioneProvider, (prima, dopo) {
    final stato = dopo.valueOrNull;
    if (stato == null || stato.fase != FaseSincronizzazione.sincronizzata) {
      return;
    }
    // Lo stesso ciclo si riemette mentre arrivano le cover.
    final precedente = prima?.valueOrNull;
    if (precedente?.fase == FaseSincronizzazione.sincronizzata &&
        precedente?.ultima == stato.ultima) {
      return;
    }
    unawaited(ref.read(analisiCopertinaPipelineProvider).avviaInAttesa());
  });
});

/// Se la Sincronizzazione è senza rete. Sempre false in Modalità locale,
/// dove non c'è un motore: lì il riconoscimento parte subito come prima.
final senzaReteProvider = Provider<bool>(
  (ref) =>
      ref.watch(statoSincronizzazioneProvider).valueOrNull?.fase ==
      FaseSincronizzazione.offline,
);

/// I percorsi immagine delle Scansioni mandate al riconoscimento ma ancora
/// da avviare ("In attesa di rete" nel riepilogo e in Dashboard, #210).
///
/// Con l'AI spenta è vuoto: quelle Scansioni non aspettano più la rete, si
/// compilano a mano.
final scansioniInAttesaProvider = StreamProvider<Set<String>>(
  (ref) => !ref.watch(aiAbilitataProvider)
      ? Stream.value(const <String>{})
      : ref
            .watch(comicsRepositoryProvider)
            .watchScansioniInAttesaDiAnalisi()
            .map((righe) => {for (final r in righe) r.image}),
);

/// Lo stato reale dell'Analisi Copertina di una Scansione, per percorso
/// immagine — usato dal riepilogo per riflettere `In sospeso`/`In corso`/
/// `Completata`/`Fallita` invece di un placeholder statico.
final StreamProviderFamily<StatoAnalisiScansione, String>
statoAnalisiCopertinaProvider =
    StreamProvider.family<StatoAnalisiScansione, String>((ref, image) {
      return ref
          .watch(comicsRepositoryProvider)
          .watchStatoAnalisiCopertina(image);
    });

/// Se una Scansione è già stata confermata (esiste già una `Copia` che la
/// referenzia, deciso in sessione) — usata dal riepilogo per mostrare
/// "Salvata" al posto di "Completata" e impedire una seconda conferma sulla
/// stessa riga. Per percorso immagine, stesso motivo di
/// [statoAnalisiCopertinaProvider].
final StreamProviderFamily<bool, String> scansioneConfermataProvider =
    StreamProvider.family<bool, String>((ref, image) {
      return ref
          .watch(comicsRepositoryProvider)
          .watchScansioneConfermata(image);
    });

/// I percorsi immagine delle Scansioni ancora da confermare (nessuna `Copia`
/// collegata) — usato dalla Dashboard per riproporre un batch lasciato a
/// metà dopo un'uscita che ha perso lo stato in memoria del riepilogo, vedi
/// [ComicsRepository.watchImmaginiScansioniNonConfermate].
final scansioniNonConfermateProvider = StreamProvider<List<String>>((ref) {
  return ref
      .watch(comicsRepositoryProvider)
      .watchImmaginiScansioniNonConfermate();
});

/// L'esito osservabile dell'Identificazione di una Scansione (§6.3, schermo
/// di conferma #59), per id — a differenza di [statoAnalisiCopertinaProvider]
/// (per percorso immagine) usa `scansioneId` perché è la chiave con cui il
/// resto del repository dell'Identificazione già lavora.
final StreamProviderFamily<EsitoIdentificazione, String>
identificazioneProvider = StreamProvider.family<EsitoIdentificazione, String>((
  ref,
  scansioneId,
) {
  return ref.watch(comicsRepositoryProvider).watchIdentificazione(scansioneId);
});

/// L'Analisi Copertina completata di una Scansione, per id — usata da
/// `InserisciManualmentePage` (§6.3, deciso su #63) per precompilare il
/// form col risultato AI invece di lasciarlo vuoto quando né il catalogo
/// interno né ComicVine hanno trovato un candidato affidabile.
final FutureProviderFamily<AnalisiCopertinaTableData, String>
analisiCopertinaProvider =
    FutureProvider.family<AnalisiCopertinaTableData, String>((
      ref,
      scansioneId,
    ) {
      return ref
          .watch(comicsRepositoryProvider)
          .analisiCopertinaPerScansione(scansioneId);
    });

/// L'Edizione con le sue Copie e i suoi Autori per la Scheda del fumetto
/// (§8, deciso su #63/#65/#67/#68), per id — `null` se l'Edizione è stata
/// cancellata.
final StreamProviderFamily<EdizioneDettaglio?, String>
edizioneDettaglioProvider = StreamProvider.family<EdizioneDettaglio?, String>((
  ref,
  edizioneId,
) {
  return ref.watch(comicsRepositoryProvider).watchEdizione(edizioneId);
});

/// L'elenco `/serie` (§11, deciso su #97/#98), raggruppato in tre sezioni.
final serieListaProvider = StreamProvider<SerieLista>((ref) {
  return ref.watch(comicsRepositoryProvider).watchSerieLista();
});

/// Il dettaglio `/serie/:id` (§11, deciso su #97/#99), per id — `null` se
/// la Serie è stata cancellata.
final StreamProviderFamily<SerieDettaglio?, String> serieDettaglioProvider =
    StreamProvider.family<SerieDettaglio?, String>((ref, serieId) {
      return ref.watch(comicsRepositoryProvider).watchSerieDettaglio(serieId);
    });
