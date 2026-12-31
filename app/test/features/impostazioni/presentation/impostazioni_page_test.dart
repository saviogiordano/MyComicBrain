import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/auth/session_controller.dart';
import 'package:mycomicbrain/core/config/funzionalita.dart';
import 'package:mycomicbrain/core/data/assistente_client.dart';
import 'package:mycomicbrain/core/data/comic_vine_client.dart';
import 'package:mycomicbrain/core/data/comics_repository.dart';
import 'package:mycomicbrain/core/data/cover_analysis_client.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/drift_comics_repository.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/data/settings_repository.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/ai_provider.dart';
import 'package:mycomicbrain/core/domain/conversazione.dart';
import 'package:mycomicbrain/features/impostazioni/application/esportazione_service.dart';
import 'package:mycomicbrain/features/impostazioni/presentation/impostazioni_page.dart';

import '../../../core/auth/fake_auth_gateway.dart';
import '../../../core/data/ai_abilitata_fissa.dart';

/// [EsportazioneService] finto che fallisce sempre (§16, deciso su #140):
/// verifica il percorso di errore di "Importa/Esporta dati" senza dipendere
/// dai plugin di piattaforma `path_provider`/`share_plus`, non mockati nei
/// widget test. Il `ComicsRepository` passato al costruttore non è mai
/// letto — [prepara] è sovrascritto per non chiamarlo.
class _EsportazioneServiceCheFallisce extends EsportazioneService {
  _EsportazioneServiceCheFallisce(ComicsRepository repository)
    : super(repository);

  @override
  Future<EsportazionePronta> prepara(FormatoEsportazione formato) {
    throw Exception('errore finto');
  }
}

/// [EsportazioneService] finto la cui generazione resta in sospeso finché
/// il test non completa [completer] — per verificare la dialog di attesa.
/// [condividi] non chiama `share_plus` (plugin non mockato nei widget test).
class _EsportazioneServiceInSospeso extends EsportazioneService {
  _EsportazioneServiceInSospeso(ComicsRepository repository)
    : super(repository);

  final completer = Completer<EsportazionePronta>();
  EsportazionePronta? condivisa;

  @override
  Future<EsportazionePronta> prepara(FormatoEsportazione formato) =>
      completer.future;

  @override
  Future<void> condividi(EsportazionePronta esportazione) async {
    condivisa = esportazione;
  }
}

/// [CoverAnalysisClient] finto per "Verifica connessione" (#108/#111): non
/// implementa [estraiCopertina] (non usato da questo schermo).
class _FakeCoverAnalysisClient implements CoverAnalysisClient {
  _FakeCoverAnalysisClient({this.eccezione});

  final CoverAnalysisException? eccezione;

  @override
  Future<CoverAnalysisResult> estraiCopertina(Uint8List immagineJpeg) =>
      throw UnimplementedError();

  @override
  Future<void> verificaConnessione() async {
    final eccezione = this.eccezione;
    if (eccezione != null) throw eccezione;
  }
}

/// [ComicVineClient] finto per "Verifica connessione" (#108/#111): non
/// implementa [cercaIssue] (non usato da questo schermo).
class _FakeComicVineClient implements ComicVineClient {
  _FakeComicVineClient({this.eccezione});

  final ComicVineException? eccezione;

  @override
  Future<List<ComicVineIssueMatch>> cercaIssue({
    required String? title,
    required String? seriesName,
    required String? issueNumberLabel,
    required String? publisher,
  }) => throw UnimplementedError();

  @override
  Future<void> verificaConnessione() async {
    final eccezione = this.eccezione;
    if (eccezione != null) throw eccezione;
  }
}

/// [AssistenteClient] finto per "Verifica connessione" del ruolo Testuale
/// (#129): non implementa [chiedi] (non usato da questo schermo).
class _FakeAssistenteClient implements AssistenteClient {
  _FakeAssistenteClient({this.eccezione});

  final AssistenteException? eccezione;

  @override
  Future<String> chiedi({
    required List<TurnoConversazione> storico,
    required Future<Map<String, Object?>> Function(
      String nomeTool,
      Map<String, Object?> argomenti,
    )
    eseguiTool,
  }) => throw UnimplementedError();

  @override
  Future<void> verificaConnessione() async {
    final eccezione = this.eccezione;
    if (eccezione != null) throw eccezione;
  }
}

void main() {
  late SettingsRepository repo;

  setUp(() {
    repo = SettingsRepository.inMemoria();
  });

  Future<void> pumpImpostazioni(
    WidgetTester tester, {
    AiProvider? aiClientPer,
    CoverAnalysisClient? aiClient,
    AiProvider? assistenteClientPer,
    AssistenteClient? assistenteClient,
    ComicVineClient? comicVineClient,
    EsportazioneService? esportazioneService,
    PreferencesInMemoria? preferenze,
    bool cloud = true,
    bool ai = true,
  }) async {
    // Viewport ingrandita (§12, dopo #111): con le 4 card provider AI sempre
    // espanse il contenuto eccede gli 800x600 di default e lo `SliverList`
    // non costruisce affatto i widget fuori dall'area visibile+cache — non
    // solo non li fa colpire dal tap, proprio non esistono nell'albero — per
    // cui servirebbe scrollare prima di ogni asserzione/tap. Più semplice
    // rendere l'intera schermata visibile in un colpo solo.
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiAbilitata(abilitata: ai),
          settingsRepositoryProvider.overrideWithValue(repo),
          cloudAbilitatoProvider.overrideWithValue(cloud),
          authGatewayProvider.overrideWithValue(FakeAuthGateway()),
          accountPreferencesProvider.overrideWithValue(
            (preferenze ?? PreferencesInMemoria())
              ..valori['account.benvenutoSuperato'] = 'true',
          ),
          haDatiLocaliProvider.overrideWithValue(() async => false),
          if (aiClient != null)
            coverAnalysisClientPerProvider(
              aiClientPer ?? AiProvider.claude,
            ).overrideWithValue(aiClient),
          if (assistenteClient != null)
            assistenteClientPerProvider(
              assistenteClientPer ?? AiProvider.claude,
            ).overrideWithValue(assistenteClient),
          if (comicVineClient != null)
            comicVineClientProvider.overrideWithValue(comicVineClient),
          if (esportazioneService != null)
            esportazioneServiceProvider.overrideWithValue(esportazioneService),
        ],
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: GoRouter(
            initialLocation: '/impostazioni',
            routes: [
              GoRoute(
                path: '/impostazioni',
                builder: (context, state) => const ImpostazioniPage(),
              ),
              GoRoute(
                path: '/dashboard',
                builder: (context, state) =>
                    const Scaffold(body: Text('Dashboard')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// La sezione (Visivo/Testuale, #129) identificata dalla `Key` che
  /// [ImpostazioniPage] assegna a ciascuna — necessaria perché le due
  /// sezioni mostrano le stesse quattro etichette di provider ("Claude",
  /// "OpenAI", ...), quindi `find.text` da solo non basta più a distinguerle.
  Finder sezioneRuolo({bool testuale = false}) => find.byKey(
    ValueKey(
      testuale ? 'sezione-provider-ai-testuale' : 'sezione-provider-ai-visivo',
    ),
  );

  /// Individua la riga [titoloRiga] (es. "API key", "Attivo") dentro la card
  /// del provider AI [labelProvider] (es. "Claude") nella sezione Visivo o
  /// Testuale (#129) — con tutte e quattro le card sempre visibili (§12,
  /// dopo #111), `find.text('API key')` da solo non basta più a identificare
  /// quella di un provider specifico.
  Finder rigaProvider(
    String labelProvider,
    String titoloRiga, {
    bool testuale = false,
  }) {
    final card = find
        .descendant(
          of: sezioneRuolo(testuale: testuale),
          matching: find.ancestor(
            of: find.text(labelProvider),
            matching: find.byType(AppCard),
          ),
        )
        .first;
    return find.descendant(of: card, matching: find.text(titoloRiga));
  }

  testWidgets(
    'senza provider salvato mostra il default Claude su entrambi i ruoli '
    '(#129), ciascuno col proprio modello di default',
    (tester) async {
      await pumpImpostazioni(tester);

      // Una card "Claude" per sezione (Visivo + Testuale).
      expect(find.text('Claude'), findsNWidgets(2));
      // Modello di default indipendente per ruolo (#121/#127).
      expect(find.text('claude-sonnet-5'), findsOneWidget);
      expect(find.text('claude-haiku-4-5'), findsOneWidget);
      // 4 card provider AI per sezione (×2) + ComicVine, nessuna con API
      // key impostata.
      expect(find.text('Non impostata'), findsNWidgets(9));
    },
  );

  testWidgets(
    'entrambe le sezioni provider AI mostrano "Verifica connessione" '
    '(#129: il Testuale ha ora un client Assistente da interrogare, come '
    'il Visivo)',
    (tester) async {
      await pumpImpostazioni(tester);

      expect(
        find.descendant(
          of: sezioneRuolo(testuale: true),
          matching: find.text('Verifica connessione'),
        ),
        findsNWidgets(4),
      );
      expect(
        find.descendant(
          of: sezioneRuolo(),
          matching: find.text('Verifica connessione'),
        ),
        findsNWidgets(4),
      );
    },
  );

  testWidgets(
    'modificare la API key del Provider AI Testuale la persiste separata '
    'da quella Visivo (#129, indipendenza dei ruoli decisa su #127)',
    (tester) async {
      await pumpImpostazioni(tester);

      await tester.tap(rigaProvider('Claude', 'API key', testuale: true));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'chiave-claude-testuale');
      await tester.tap(find.text('Salva'));
      await tester.pumpAndSettle();

      expect(
        await repo.apiKeyAi(RuoloProviderAi.testuale, AiProvider.claude),
        'chiave-claude-testuale',
      );
      expect(
        await repo.apiKeyAi(RuoloProviderAi.visivo, AiProvider.claude),
        isNull,
      );
      // Solo la card Testuale mostra la chiave mascherata: quella Visivo
      // resta "Non impostata".
      expect(find.text('••••••••'), findsOneWidget);
    },
  );

  testWidgets('modificare la API key AI la persiste nel repository', (
    tester,
  ) async {
    await pumpImpostazioni(tester);

    await tester.tap(rigaProvider('Claude', 'API key'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chiave-claude');
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect(find.text('••••••••'), findsOneWidget);
    expect(
      await repo.apiKeyAi(RuoloProviderAi.visivo, AiProvider.claude),
      'chiave-claude',
    );
  });

  testWidgets(
    'selezionare "Attivo" su un altro provider persiste la scelta',
    (
      tester,
    ) async {
      await repo.impostaApiKeyAi(
        RuoloProviderAi.visivo,
        AiProvider.openai,
        'chiave-openai',
      );
      await pumpImpostazioni(tester);

      await tester.tap(rigaProvider('OpenAI', 'Attivo'));
      await tester.pumpAndSettle();

      expect(repo.providerAi(RuoloProviderAi.visivo), AiProvider.openai);
      expect(find.text('••••••••'), findsOneWidget);
      expect(find.text('gpt-5.6-terra'), findsOneWidget);
    },
  );

  testWidgets(
    'selezionare "Attivo" su un altro provider Visivo cambia il client usato '
    "dall'Analisi Copertina (segnalato da utente: restava quello letto al "
    'primo accesso, fallendo con "Configura provider" pur verificato)',
    (tester) async {
      final client = _FakeCoverAnalysisClient();
      await pumpImpostazioni(
        tester,
        aiClientPer: AiProvider.openai,
        aiClient: client,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ImpostazioniPage)),
      );
      // Già letto prima della scelta, come fa la pipeline all'avvio.
      expect(container.read(coverAnalysisClientProvider), isNot(client));

      await tester.tap(rigaProvider('OpenAI', 'Attivo'));
      await tester.pumpAndSettle();

      expect(container.read(coverAnalysisClientProvider), client);
    },
  );

  testWidgets(
    'selezionare "Attivo" su un altro provider Testuale cambia il client '
    "usato dall'Assistente",
    (tester) async {
      final client = _FakeAssistenteClient();
      await pumpImpostazioni(
        tester,
        assistenteClientPer: AiProvider.openai,
        assistenteClient: client,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ImpostazioniPage)),
      );
      expect(container.read(assistenteClientProvider), isNot(client));

      await tester.tap(rigaProvider('OpenAI', 'Attivo', testuale: true));
      await tester.pumpAndSettle();

      expect(container.read(assistenteClientProvider), client);
    },
  );

  testWidgets(
    'URL non valido per il provider Locale mostra un errore e non salva',
    (
      tester,
    ) async {
      await repo.impostaProviderAi(RuoloProviderAi.visivo, AiProvider.locale);
      await pumpImpostazioni(tester);

      // Locale mostra "URL API" in entrambe le sezioni (#129): la riga non
      // dipende dal provider "Attivo", solo dal provider Locale stesso.
      await tester.tap(rigaProvider('Locale', 'URL API'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'non-una-url');
      await tester.tap(find.text('Salva'));
      await tester.pump();

      expect(find.textContaining('URL non valido'), findsOneWidget);
      expect(repo.urlLocale(RuoloProviderAi.visivo), isNull);

      await tester.enterText(
        find.byType(TextField),
        'http://localhost:11434/v1',
      );
      await tester.tap(find.text('Salva'));
      await tester.pumpAndSettle();

      expect(
        repo.urlLocale(RuoloProviderAi.visivo),
        'http://localhost:11434/v1',
      );
      expect(find.text('http://localhost:11434/v1'), findsOneWidget);
    },
  );

  testWidgets('modificare la API key ComicVine la persiste nel repository', (
    tester,
  ) async {
    await pumpImpostazioni(tester);

    await tester.tap(find.text('API key').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chiave-comicvine');
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    expect(await repo.apiKeyComics, 'chiave-comicvine');
  });

  group(
    '"Verifica connessione" (#111/#112: test reale del provider, per card)',
    () {
      testWidgets(
        'con AI raggiungibile mostra "OK" solo sulla card verificata',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            aiClientPer: AiProvider.claude,
            aiClient: _FakeCoverAnalysisClient(),
            comicVineClient: _FakeComicVineClient(),
          );

          // 4 card Visivo + 4 card Testuale + ComicVine, nessuna ancora
          // verificata.
          expect(find.text('Non verificata'), findsNWidgets(9));

          await tester.tap(rigaProvider('Claude', 'Verifica connessione'));
          await tester.pumpAndSettle();

          expect(find.text('OK'), findsOneWidget);
          expect(find.text('Non verificata'), findsNWidgets(8));
        },
      );

      testWidgets(
        'con la chiave AI non valida mostra il motivo del fallimento',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            aiClientPer: AiProvider.claude,
            aiClient: _FakeCoverAnalysisClient(
              eccezione: CoverAnalysisException(
                'Claude API 401: chiave non valida',
              ),
            ),
            comicVineClient: _FakeComicVineClient(),
          );

          await tester.tap(rigaProvider('Claude', 'Verifica connessione'));
          await tester.pumpAndSettle();

          // Il motivo del fallimento compare per esteso in un popup (oltre che,
          // troncato, nella riga) — un messaggio lungo nella sola riga a una
          // riga con ellissi risultava illeggibile. Il titolo del popup è il
          // nome del provider verificato (#112: più card verificabili
          // singolarmente, non più un titolo fisso "Provider AI").
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Claude'),
            ),
            findsOneWidget,
          );
          expect(
            find.textContaining('Claude API 401: chiave non valida'),
            findsNWidgets(2),
          );

          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );

      testWidgets(
        'con il Provider AI Testuale raggiungibile mostra "OK" solo sulla '
        'card verificata (#129, stessa card della sezione Testuale)',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            assistenteClientPer: AiProvider.claude,
            assistenteClient: _FakeAssistenteClient(),
          );

          await tester.tap(
            rigaProvider('Claude', 'Verifica connessione', testuale: true),
          );
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: sezioneRuolo(testuale: true),
              matching: find.text('OK'),
            ),
            findsOneWidget,
          );
          // La card Claude del Visivo, indipendente, resta "Non verificata".
          expect(
            find.descendant(
              of: sezioneRuolo(),
              matching: find.text('Non verificata'),
            ),
            findsNWidgets(4),
          );
        },
      );

      testWidgets(
        'con il Provider AI Testuale non raggiungibile mostra il copy '
        'centrale di errore condiviso con AssistenteOrchestrator (§24/#124)',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            assistenteClientPer: AiProvider.claude,
            assistenteClient: _FakeAssistenteClient(
              eccezione: AssistenteException(
                SottotipoSistema.erroreProvider,
                'dettaglio tecnico qualsiasi, mai mostrato',
              ),
            ),
          );

          await tester.tap(
            rigaProvider('Claude', 'Verifica connessione', testuale: true),
          );
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsOneWidget);
          expect(
            find.textContaining(
              'Il Provider AI Testuale non risponde correttamente',
            ),
            findsNWidgets(2),
          );

          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );

      testWidgets(
        'con ComicVine raggiungibile mostra "OK" solo nella sezione ComicVine',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            comicVineClient: _FakeComicVineClient(),
          );

          await tester.tap(find.text('Verifica connessione').last);
          await tester.pumpAndSettle();

          expect(find.text('OK'), findsOneWidget);
          // Le 4 card Visivo + 4 card Testuale restano "Non verificata".
          expect(find.text('Non verificata'), findsNWidgets(8));
        },
      );

      testWidgets(
        'con la chiave ComicVine non valida mostra il motivo del fallimento',
        (
          tester,
        ) async {
          await pumpImpostazioni(
            tester,
            aiClient: _FakeCoverAnalysisClient(),
            comicVineClient: _FakeComicVineClient(
              eccezione: ComicVineException(
                'ComicVine status_code 100: chiave non valida',
              ),
            ),
          );

          await tester.tap(find.text('Verifica connessione').last);
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.text('Provider fumetti'), findsOneWidget);
          expect(
            find.textContaining('ComicVine status_code 100'),
            findsNWidgets(2),
          );

          await tester.tap(find.text('OK'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
        },
      );
    },
  );

  group('Importa/Esporta dati (§16, deciso su #139/#140/#141/#145)', () {
    testWidgets(
      'mostra le righe "Esporta in CSV", "Esporta in JSON", '
      '"Esporta in Excel" e "Esporta in PDF (catalogo stampabile)"',
      (tester) async {
        await pumpImpostazioni(tester);
        // `SectionHeader` mostra l'etichetta in maiuscolo.
        await tester.scrollUntilVisible(
          find.text('IMPORTA/ESPORTA DATI'),
          200,
        );

        expect(find.text('IMPORTA/ESPORTA DATI'), findsOneWidget);
        expect(find.text('Esporta in CSV'), findsOneWidget);
        expect(find.text('Esporta in JSON'), findsOneWidget);
        expect(find.text('Esporta in Excel'), findsOneWidget);
        expect(
          find.text('Esporta in PDF (catalogo stampabile)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'un export fallito mostra il popup di errore con lo stesso stile '
      'di "Verifica connessione"',
      (tester) async {
        final db = AppDatabase(
          DatabaseConnection(
            NativeDatabase.memory(),
            closeStreamsSynchronously: true,
          ),
        );
        addTearDown(db.close);

        await pumpImpostazioni(
          tester,
          esportazioneService: _EsportazioneServiceCheFallisce(
            DriftComicsRepository(db),
          ),
        );
        await tester.scrollUntilVisible(find.text('Esporta in CSV'), 200);

        await tester.tap(find.text('Esporta in CSV'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Esportazione'), findsOneWidget);
        expect(
          find.textContaining('Esportazione non riuscita'),
          findsOneWidget,
        );

        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        // Torna tappabile: nessuno stato "In corso…" residuo.
        expect(find.text('Esporta in CSV'), findsOneWidget);
      },
    );

    for (final formato in FormatoEsportazione.values) {
      testWidgets(
        "durante l'export in ${formato.label} mostra una dialog di attesa "
        'col formato scelto, chiusa prima della condivisione',
        (tester) async {
          final db = AppDatabase(
            DatabaseConnection(
              NativeDatabase.memory(),
              closeStreamsSynchronously: true,
            ),
          );
          addTearDown(db.close);
          final servizio = _EsportazioneServiceInSospeso(
            DriftComicsRepository(db),
          );

          await pumpImpostazioni(tester, esportazioneService: servizio);
          final riga = switch (formato) {
            FormatoEsportazione.csv => 'Esporta in CSV',
            FormatoEsportazione.json => 'Esporta in JSON',
            FormatoEsportazione.excel => 'Esporta in Excel',
            FormatoEsportazione.pdf => 'Esporta in PDF (catalogo stampabile)',
          };
          await tester.scrollUntilVisible(find.text(riga), 200);

          await tester.tap(find.text(riga));
          await tester.pump();

          final titolo = find.text('Esportazione in ${formato.label}');
          expect(titolo, findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(CircularProgressIndicator),
            ),
            findsOneWidget,
          );

          // Non chiudibile toccando fuori.
          await tester.tapAt(const Offset(5, 5));
          await tester.pump();
          expect(titolo, findsOneWidget);

          final pronta = EsportazionePronta(
            formato: formato,
            bytes: Uint8List(0),
            nomeFile: 'finto',
          );
          servizio.completer.complete(pronta);
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsNothing);
          expect(servizio.condivisa, same(pronta));
        },
      );
    }
  });

  testWidgets('"Condizioni delle Offerte": si accettano e si revocano', (
    tester,
  ) async {
    await pumpImpostazioni(tester);
    expect(find.text('Non accettate'), findsOneWidget);

    await tester.tap(find.text('Condizioni delle Offerte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accetta'));
    await tester.pumpAndSettle();
    expect(find.text('Accettate'), findsOneWidget);
    expect(repo.accettazioneOfferte, isNotNull);

    await tester.tap(find.text('Condizioni delle Offerte'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Accettate il '), findsOneWidget);
    await tester.tap(find.text('Revoca'));
    await tester.pumpAndSettle();
    expect(find.text('Non accettate'), findsOneWidget);
    expect(repo.accettazioneOfferte, isNull);
  });

  testWidgets('Aiuto → "Come aggiungere un fumetto" riarma il Tutorial di '
      'inserimento e torna alla Dashboard', (tester) async {
    final preferenze = PreferencesInMemoria()
      ..valori['tutorial.inserimento.fase'] = 'visto'
      ..valori['tutorial.inserimento.tappaRiepilogoMostrata'] = 'true';
    await pumpImpostazioni(tester, preferenze: preferenze);

    await tester.tap(find.text('Come aggiungere un fumetto'));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(preferenze.valori['tutorial.inserimento.fase'], 'daMostrare');
    expect(
      preferenze.valori['tutorial.inserimento.tappaRiepilogoMostrata'],
      'false',
    );
  });

  testWidgets("senza cloud la sezione Account non c'è", (tester) async {
    await pumpImpostazioni(tester, cloud: false);

    expect(find.text('Crea account o accedi'), findsNothing);
    expect(sezioneRuolo(), findsOneWidget);
  });

  testWidgets("con il cloud la sezione Account propone l'accesso", (
    tester,
  ) async {
    await pumpImpostazioni(tester);

    expect(find.text('Crea account o accedi'), findsOneWidget);
  });

  testWidgets("l'interruttore AI mostra e nasconde i Provider AI", (
    tester,
  ) async {
    await pumpImpostazioni(tester, ai: false);

    final visivo = find.byKey(const ValueKey('sezione-provider-ai-visivo'));
    final testuale = find.byKey(const ValueKey('sezione-provider-ai-testuale'));
    expect(visivo, findsNothing);
    expect(testuale, findsNothing);
    expect(find.text('PROVIDER FUMETTI'), findsOneWidget);

    final interruttore = find.byKey(const ValueKey('interruttore-ai'));

    // Senza consenso resta spenta (§20).
    await tester.tap(interruttore);
    await tester.pumpAndSettle();
    expect(find.textContaining('OpenRouter'), findsOneWidget);
    await tester.tap(find.text('Non ora'));
    await tester.pumpAndSettle();
    expect(visivo, findsNothing);

    await tester.tap(interruttore);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accetta e abilita'));
    await tester.pumpAndSettle();
    expect(visivo, findsOneWidget);
    expect(testuale, findsOneWidget);

    // Spegnerla non chiede nulla; riaccenderla richiede il consenso.
    await tester.tap(interruttore);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(visivo, findsNothing);
    await tester.tap(interruttore);
    await tester.pumpAndSettle();
    expect(find.text('Accetta e abilita'), findsOneWidget);
  });
}
