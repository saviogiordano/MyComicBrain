import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/drift_comics_repository.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/data/settings_repository.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/copia.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/condizioni_offerte.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/application/preferite_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/cerca_offerte_sezione.dart';
import 'package:mycomicbrain/features/offerte/presentation/offerte_preferite_page.dart';
import 'package:mycomicbrain/features/offerte/presentation/stato_fonti.dart';

class _Fonte implements FonteOfferteClient {
  /// Gli id chiesti, una lista per richiesta.
  final chiesti = <List<String>>[];
  Future<Map<String, AnnuncioRiletto>> Function(List<String>) rispondi =
      (ids) async => {
        for (final id in ids)
          id: AnnuncioTrovato(_annuncio(id), disponibile: true),
      };

  @override
  FonteOfferte get fonte => FonteOfferte.shopify;

  @override
  Future<List<Annuncio>> cerca(FumettoCercato cercato) =>
      throw UnimplementedError();

  @override
  Future<Map<String, AnnuncioRiletto>> rileggi(List<String> ids) {
    chiesti.add(ids);
    return rispondi(ids);
  }
}

Annuncio _annuncio(String id, {FonteOfferte fonte = FonteOfferte.shopify}) =>
    Annuncio(
      fonte: fonte,
      id: id,
      link: Uri.parse('https://negozio.example/$id'),
      titolo: 'Annuncio $id',
      prezzo: 5,
      valuta: 'EUR',
      spedizione: 2,
      venditore: 'Negozio',
    );

void main() {
  late AppDatabase db;
  late OffertePreferiteRepository preferite;
  late SettingsRepository impostazioni;
  late _Fonte fonte;
  late List<Uri> aperti;
  late DateTime adesso;
  late StreamController<bool> senzaRete;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    preferite = OffertePreferiteRepository(db);
    impostazioni = SettingsRepository.inMemoria();
    await impostazioni.impostaAccettazioneOfferte(
      AccettazioneCondizioni(
        versione: versioneCondizioniOfferte,
        data: DateTime(2026, 12, 28),
      ),
    );
    fonte = _Fonte();
    aperti = [];
    adesso = DateTime(2026, 12, 29, 10);
    senzaRete = StreamController<bool>.broadcast();
    addTearDown(senzaRete.close);
  });

  Future<void> salva(
    String id, {
    String titolo = 'Tex',
    String? numero = '1',
    FonteOfferte da = FonteOfferte.shopify,
    List<MotivoCorrispondenza> motivi = const [],
  }) => preferite.salva(
    FumettoCercato(titolo: titolo, numero: numero),
    AnnuncioValutato(
      _annuncio(id, fonte: da),
      Corrispondenza(
        esito: motivi.isEmpty
            ? EsitoCorrispondenza.corrispondente
            : EsitoCorrispondenza.daVerificare,
        motivi: motivi,
      ),
    ),
  );

  Future<OffertaPreferitaData> riga(String id) => (db.select(
    db.offertePreferiteTable,
  )..where((p) => p.annuncioId.equals(id))).getSingle();

  Future<void> aspetta(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(RicontrolloPreferiteNotifier.attesa);
    await tester.pumpAndSettle();
  }

  /// Dalla sezione "Offerte" di Cerca.
  Future<void> avvia(
    WidgetTester tester, {
    bool apri = true,
  }) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: CercaOfferteSezione()),
        ),
        GoRoute(
          path: '/offerte-preferite',
          builder: (_, _) => const OffertePreferitePage(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          settingsRepositoryProvider.overrideWithValue(impostazioni),
          fontiOfferteProvider.overrideWithValue([fonte]),
          orologioOfferteProvider.overrideWithValue(() => adesso),
          telefonoSenzaReteProvider.overrideWith((ref) => senzaRete.stream),
          apriSitoProvider.overrideWithValue((link) async {
            aperti.add(link);
            return true;
          }),
        ],
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    if (!apri) return;
    await tester.tap(find.text('Offerte preferite'));
    await tester.pump();
    await aspetta(tester);
  }

  testWidgets('la riga di accesso conta senza ricontrollare', (tester) async {
    await salva('1');
    await salva('2', numero: '2');
    await preferite.impostaScaduta((
      fonte: FonteOfferte.shopify,
      id: '2',
    ), adesso);
    await avvia(tester, apri: false);
    expect(find.text('2 salvate, 1 scaduta'), findsOneWidget);
    await aspetta(tester);
    expect(fonte.chiesti, isEmpty);
  });

  testWidgets('elenco vuoto: spiega e riporta alla ricerca', (tester) async {
    await avvia(tester);
    expect(find.text('Nessuna Offerta preferita'), findsOneWidget);
    expect(find.text('Aggiorna'), findsNothing);
    await tester.tap(find.text('Cerca Offerte'));
    await tester.pumpAndSettle();
    expect(find.text('Titolo o Serie'), findsOneWidget);
  });

  testWidgets('in corso si vede il numero; poi prezzo, venditore e '
      'annuncio', (tester) async {
    await salva('1', numero: '27', motivi: [MotivoCorrispondenza.ristampa]);
    final risposta = Completer<Map<String, AnnuncioRiletto>>();
    fonte.rispondi = (_) => risposta.future;
    await avvia(tester);
    expect(find.text('N. 27'), findsOneWidget);
    expect(find.text('Ricontrollo…'), findsOneWidget);

    risposta.complete({
      '1': AnnuncioTrovato(_annuncio('1'), disponibile: true),
    });
    await tester.pumpAndSettle();
    expect(find.text('7,00 €'), findsOneWidget);
    expect(find.text('Annuncio 1'), findsOneWidget);
    expect(find.text('Ristampa o facsimile'), findsOneWidget);

    await tester.tap(find.text('N. 27'));
    await tester.pumpAndSettle();
    expect(aperti, [Uri.parse('https://negozio.example/1')]);
  });

  testWidgets('un titolo per Serie e una sola richiesta per le visibili; le '
      'altre scorrendo', (tester) async {
    for (var i = 1; i <= 60; i++) {
      await salva('$i', numero: '$i');
    }
    await avvia(tester);
    expect(find.text('Tex'), findsOneWidget);
    expect(fonte.chiesti, hasLength(1));
    expect(fonte.chiesti.single.first, '1');
    expect(fonte.chiesti.single.length, lessThan(20));

    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await aspetta(tester);
    expect(fonte.chiesti, hasLength(2));
    // Nessuna si chiede due volte.
    final tutte = fonte.chiesti.expand((ids) => ids).toList();
    expect(tutte.toSet(), hasLength(tutte.length));
  });

  testWidgets('l’esito vale 10 minuti; "Aggiorna" lo rifà subito', (
    tester,
  ) async {
    await salva('1');
    await avvia(tester);
    Future<void> riapri() async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Offerte preferite'));
      await aspetta(tester);
    }

    await riapri();
    expect(fonte.chiesti, hasLength(1));
    adesso = adesso.add(const Duration(minutes: 10));
    await riapri();
    expect(fonte.chiesti, hasLength(2));
    await tester.tap(find.text('Aggiorna'));
    await aspetta(tester);
    expect(fonte.chiesti, hasLength(3));
    expect(find.text('7,00 €'), findsOneWidget);
  });

  testWidgets('esaurita: dati attuali ed etichetta', (tester) async {
    await salva('1');
    fonte.rispondi = (_) async => {
      '1': AnnuncioTrovato(_annuncio('1'), disponibile: false),
    };
    await avvia(tester);
    expect(find.text('Esaurita'), findsOneWidget);
    expect(find.text('7,00 €'), findsOneWidget);
    expect((await riga('1')).scadutaIl, isNull);
  });

  testWidgets('scaduta: si registra e non si apre; su Shopify può '
      'tornare', (tester) async {
    await salva('1');
    fonte.rispondi = (_) async => {'1': const AnnuncioFinito()};
    await avvia(tester);
    expect(find.textContaining('annuncio finito, visto il 29 dic'), findsOne);
    expect((await riga('1')).scadutaIl, adesso);
    await tester.tap(find.text('N. 1'));
    expect(aperti, isEmpty);

    fonte.rispondi = (_) async => {
      '1': AnnuncioTrovato(_annuncio('1'), disponibile: true),
    };
    await tester.tap(find.text('Aggiorna'));
    await aspetta(tester);
    expect(find.text('7,00 €'), findsOneWidget);
    expect((await riga('1')).scadutaIl, isNull);
  });

  testWidgets('una Scaduta di eBay non si ricontrolla più', (tester) async {
    await salva('1', da: FonteOfferte.ebay);
    const chiave = (fonte: FonteOfferte.ebay, id: '1');
    await preferite.impostaScaduta(chiave, adesso);
    await avvia(tester);
    expect(find.textContaining('Scaduta'), findsOneWidget);
    expect(fonte.chiesti, isEmpty);
  });

  testWidgets('la fonte non risponde: un avviso, "Riprova", e l’ultimo esito '
      'noto resta', (tester) async {
    await salva('1');
    await salva('2', numero: '2');
    await preferite.impostaScaduta((
      fonte: FonteOfferte.shopify,
      id: '2',
    ), adesso);
    fonte.rispondi = (_) async =>
        throw const FonteOfferteException(FonteOfferte.shopify, 'HTTP 503');
    await avvia(tester);
    expect(find.textContaining('Shopify non ha risposto'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect((await riga('1')).scadutaIl, isNull);
    expect((await riga('2')).scadutaIl, adesso);
    // Non insiste da solo.
    await aspetta(tester);
    expect(fonte.chiesti, hasLength(1));
    await tester.tap(find.text('N. 1'));
    await tester.pumpAndSettle();
    expect(aperti, hasLength(1));

    fonte.rispondi = _Fonte().rispondi;
    await tester.tap(find.text('Riprova'));
    await aspetta(tester);
    expect(find.textContaining('non ha risposto'), findsNothing);
    expect(find.text('7,00 €'), findsNWidgets(2));
  });

  testWidgets('quota esaurita: un avviso con l’ora, senza "Riprova"', (
    tester,
  ) async {
    await salva('1');
    await salva('2');
    final riprende = adesso.add(const Duration(hours: 1));
    fonte.rispondi = (_) async => throw FonteOfferteException(
      FonteOfferte.shopify,
      'HTTP 429',
      riprendeAlle: riprende,
    );
    await avvia(tester);
    expect(
      find.text(
        'Shopify torna disponibile ${quandoRiprende(riprende, adesso)}. '
        'Gli annunci si aprono lo stesso.',
      ),
      findsOneWidget,
    );
    expect(find.text('Riprova'), findsNothing);
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('senza rete: soli dati conservati; tornata la rete si '
      'ricontrolla', (tester) async {
    await salva('1', motivi: [MotivoCorrispondenza.ristampa]);
    await avvia(tester);
    senzaRete.add(true);
    await tester.pumpAndSettle();
    expect(find.text('Connessione assente'), findsOneWidget);
    expect(find.text('Aggiorna'), findsNothing);
    expect(find.text('7,00 €'), findsNothing);
    expect(find.text('Ristampa o facsimile'), findsOneWidget);
    senzaRete.add(false);
    await aspetta(tester);
    expect(find.text('7,00 €'), findsOneWidget);
  });

  testWidgets('senza condizioni: dati conservati e invito; accettate, si '
      'ricontrolla', (tester) async {
    await impostazioni.impostaAccettazioneOfferte(null);
    await salva('1');
    await avvia(tester);
    expect(fonte.chiesti, isEmpty);
    expect(find.text('N. 1'), findsOneWidget);
    await tester.tap(find.text('Rivedi le condizioni'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accetta e cerca'));
    await aspetta(tester);
    expect(find.text('7,00 €'), findsOneWidget);
  });

  testWidgets('elimina dal menu, con "Annulla"', (tester) async {
    await salva('1');
    await avvia(tester);
    Future<void> elimina() async {
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elimina dalle preferite'));
      await tester.pumpAndSettle();
    }

    await elimina();
    expect(find.text('Nessuna Offerta preferita'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await aspetta(tester);
    expect(find.text('N. 1'), findsOneWidget);
    await elimina();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Annulla'), findsNothing);
    expect(await db.select(db.offertePreferiteTable).get(), isEmpty);
  });

  testWidgets('fonte chiusa: le sue preferite spariscono, con un avviso', (
    tester,
  ) async {
    await salva('1');
    await salva('2', numero: '2');
    await salva('3', da: FonteOfferte.ebay);
    fonte.rispondi = (_) async =>
        throw const FonteChiusaException(FonteOfferte.shopify);
    await avvia(tester);
    expect(
      find.textContaining('le 2 Offerte preferite di Shopify sono state'),
      findsOneWidget,
    );
    await tester.tap(find.text('Ho capito'));
    await aspetta(tester);
    expect(
      (await db.select(db.offertePreferiteTable).get()).single.annuncioId,
      '3',
    );
    expect(find.textContaining('Shopify non ha risposto'), findsNothing);
  });

  group('"Ora in collezione"', () {
    late DriftComicsRepository catalogo;
    late String copia;

    /// Il Tex 1 entra in collezione dopo il salvataggio.
    Future<void> compra() async {
      catalogo = DriftComicsRepository(db);
      copia = await catalogo.aggiungiCopia(
        edizioneId: await catalogo.aggiungiEdizione(
          operaId: await catalogo.aggiungiOpera(title: 'La mano rossa'),
          serieId: await catalogo.aggiungiSerie(name: 'Tex'),
          issueNumber: 1,
        ),
        status: StatoCopia.posseduta,
        createdAt: DateTime.now().add(const Duration(minutes: 1)),
      );
    }

    testWidgets('compare a elenco aperto, solo sul suo fumetto; venduta la '
        'Copia sparisce', (tester) async {
      await salva('1');
      await salva('2', numero: '2');
      await avvia(tester);
      expect(find.text('Ora in collezione'), findsNothing);

      await compra();
      await tester.pumpAndSettle();
      expect(find.text('Ora in collezione'), findsOneWidget);
      // Non elimina e non propone nulla.
      expect(await db.select(db.offertePreferiteTable).get(), hasLength(2));
      expect(find.byType(SnackBar), findsNothing);

      await catalogo.cambiaStatoCopia(id: copia, status: StatoCopia.venduta);
      await tester.pumpAndSettle();
      expect(find.text('Ora in collezione'), findsNothing);
    });

    testWidgets('senza rete, e accanto a "Esaurita" o "Scaduta"', (
      tester,
    ) async {
      await salva('1');
      await compra();
      fonte.rispondi = (_) async => {
        '1': AnnuncioTrovato(_annuncio('1'), disponibile: false),
      };
      await avvia(tester);
      expect(find.text('Esaurita'), findsOneWidget);
      expect(find.text('Ora in collezione'), findsOneWidget);

      fonte.rispondi = (_) async => {'1': const AnnuncioFinito()};
      await tester.tap(find.text('Aggiorna'));
      await aspetta(tester);
      expect(find.textContaining('Scaduta'), findsOneWidget);
      expect(find.text('Ora in collezione'), findsOneWidget);

      senzaRete.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Connessione assente'), findsOneWidget);
      expect(find.text('Ora in collezione'), findsOneWidget);
    });
  });
}
