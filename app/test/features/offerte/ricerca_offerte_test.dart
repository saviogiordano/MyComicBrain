import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/exchange_rate_client.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/data/settings_repository.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/condizioni_offerte.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/tassi_cambio.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/application/preferite_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/cerca_offerte_sezione.dart';
import 'package:mycomicbrain/features/offerte/presentation/risultati_offerte_page.dart';
import 'package:mycomicbrain/features/offerte/presentation/stato_fonti.dart';

class _FonteFinta implements FonteOfferteClient {
  _FonteFinta(this.onCerca, {this.fonte = FonteOfferte.shopify});

  Future<List<Annuncio>> Function(FumettoCercato) onCerca;
  final cercati = <FumettoCercato>[];

  @override
  final FonteOfferte fonte;

  @override
  Future<List<Annuncio>> cerca(FumettoCercato cercato) {
    cercati.add(cercato);
    return onCerca(cercato);
  }

  @override
  Future<Map<String, AnnuncioRiletto>> rileggi(List<String> ids) =>
      throw UnimplementedError();
}

class _Tassi implements TassiCambioClient {
  int chiamate = 0;

  @override
  Future<TassiCambio?> tassiVersoEur() async {
    chiamate++;
    return const TassiCambio({'USD': 2});
  }
}

Annuncio _a(
  String titolo,
  double prezzo, {
  double? sped = 0,
  String valuta = 'EUR',
  StatoArticolo? stato,
  FonteOfferte fonte = FonteOfferte.shopify,
  String? paese,
}) => Annuncio(
  fonte: fonte,
  id: titolo,
  link: Uri.parse('https://negozio.example/${Uri.encodeComponent(titolo)}'),
  titolo: titolo,
  prezzo: prezzo,
  valuta: valuta,
  spedizione: sped,
  venditore: 'Negozio',
  statoArticolo: stato,
  paese: paese,
);

void main() {
  late _Tassi tassi;
  late List<Uri> aperti;
  late SettingsRepository impostazioni;
  late AppDatabase db;
  late DateTime adesso;
  late StreamController<bool> senzaRete;
  var apre = true;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    impostazioni = SettingsRepository.inMemoria();
    await impostazioni.impostaAccettazioneOfferte(
      AccettazioneCondizioni(
        versione: versioneCondizioniOfferte,
        data: DateTime(2026, 12, 28),
      ),
    );
    tassi = _Tassi();
    aperti = [];
    adesso = DateTime(2026, 12, 30, 7);
    senzaRete = StreamController.broadcast();
    addTearDown(senzaRete.close);
    apre = true;
  });

  Future<void> avvia(
    WidgetTester tester,
    _FonteFinta fonte, [
    _FonteFinta? altra,
  ]) async {
    tester.view
      ..physicalSize = const Size(1200, 3000)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: CercaOfferteSezione()),
        ),
        GoRoute(
          path: '/offerte',
          builder: (_, s) =>
              RisultatiOffertePage(iniziale: s.extra! as FumettoCercato),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          settingsRepositoryProvider.overrideWithValue(impostazioni),
          fontiOfferteProvider.overrideWithValue([fonte, ?altra]),
          tassiCambioClientProvider.overrideWithValue(tassi),
          orologioOfferteProvider.overrideWithValue(() => adesso),
          telefonoSenzaReteProvider.overrideWith((ref) => senzaRete.stream),
          apriSitoProvider.overrideWithValue((link) async {
            aperti.add(link);
            return apre;
          }),
        ],
        child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> cercaTex(
    WidgetTester tester,
    _FonteFinta fonte, [
    _FonteFinta? altra,
  ]) async {
    await avvia(tester, fonte, altra);
    await tester.enterText(find.byType(TextField).at(0), 'Tex');
    await tester.enterText(find.byType(TextField).at(1), '700');
    await tester.tap(find.text('Cerca Offerte'));
    await tester.pumpAndSettle();
  }

  group('Condizioni', () {
    setUp(() => impostazioni.impostaAccettazioneOfferte(null));

    testWidgets('accettando si cerca subito, e poi non si chiede più', (
      tester,
    ) async {
      final fonte = _FonteFinta((_) async => [_a('Tex 700', 5)]);
      await cercaTex(tester, fonte);
      expect(find.text('Accetta e cerca'), findsOneWidget);
      expect(fonte.cercati, isEmpty);

      await tester.tap(find.text('Accetta e cerca'));
      await tester.pumpAndSettle();
      expect(find.text('La migliore'), findsOneWidget);
      expect(fonte.cercati, hasLength(1));
      expect(
        impostazioni.accettazioneOfferte?.versione,
        versioneCondizioniOfferte,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pumpAndSettle();
      expect(find.text('Accetta e cerca'), findsNothing);
      expect(find.text('La migliore'), findsOneWidget);
    });

    testWidgets('chi rifiuta non cerca, e il foglio torna a ogni tentativo', (
      tester,
    ) async {
      final fonte = _FonteFinta((_) async => [_a('Tex 700', 5)]);
      await cercaTex(tester, fonte);
      Future<void> rifiuta() async {
        expect(find.text('Accetta e cerca'), findsOneWidget);
        await tester.tap(find.text('Non ora'));
        await tester.pumpAndSettle();
        expect(find.text('Accetta e cerca'), findsNothing);
      }

      await rifiuta();
      await tester.tap(find.text('Aggiorna'));
      await tester.pumpAndSettle();
      await rifiuta();
      await tester.tap(find.text('Rivedi le condizioni'));
      await tester.pumpAndSettle();
      await rifiuta();
      await tester.tap(find.text('Modifica ricerca'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerca'));
      await tester.pumpAndSettle();
      await rifiuta();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pumpAndSettle();
      await rifiuta();
      expect(fonte.cercati, isEmpty);
    });

    testWidgets('una versione superata va riaccettata', (tester) async {
      await impostazioni.impostaAccettazioneOfferte(
        AccettazioneCondizioni(
          versione: versioneCondizioniOfferte - 1,
          data: DateTime(2026),
        ),
      );
      final fonte = _FonteFinta((_) async => []);
      await cercaTex(tester, fonte);
      expect(find.text('Accetta e cerca'), findsOneWidget);
      expect(fonte.cercati, isEmpty);
    });

    test('il provider non interroga le fonti, qualunque sia la UI', () async {
      final fonte = _FonteFinta((_) async => []);
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(impostazioni),
          fontiOfferteProvider.overrideWithValue([fonte]),
        ],
      );
      addTearDown(container.dispose);
      await expectLater(
        container.read(
          rispostaFonteProvider((
            cercato: const FumettoCercato(titolo: 'Tex'),
            fonte: FonteOfferte.shopify,
          )).future,
        ),
        throwsA(isA<CondizioniNonAccettateException>()),
      );
      expect(fonte.cercati, isEmpty);
    });
  });

  group('eBay e Shopify', () {
    final daEbay = _a(
      'Tex 700 ebay',
      8,
      fonte: FonteOfferte.ebay,
      paese: 'IT',
    );

    testWidgets('partono insieme e ciascuna compare appena risponde', (
      tester,
    ) async {
      final ebay = Completer<List<Annuncio>>();
      final shopify = Completer<List<Annuncio>>();
      final fonti = [
        _FonteFinta((_) => ebay.future, fonte: FonteOfferte.ebay),
        _FonteFinta((_) => shopify.future),
      ];
      await avvia(tester, fonti.first, fonti.last);
      await tester.enterText(find.byType(TextField).at(0), 'Tex');
      await tester.enterText(find.byType(TextField).at(1), '700');
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect([for (final f in fonti) f.cercati.length], [1, 1]);
      expect(find.text('Cerco su eBay…'), findsOneWidget);
      expect(find.text('Cerco su Shopify…'), findsOneWidget);

      shopify.complete([_a('Tex 700 negozio', 5)]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Apri su Shopify'), findsOneWidget);
      expect(find.text('Cerco su eBay…'), findsOneWidget);

      ebay.complete([daEbay]);
      await tester.pumpAndSettle();
      // Ognuna ha la sua migliore, anche se l'altra costa meno.
      expect(find.text('La migliore'), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('Apri su eBay')).dy,
        lessThan(tester.getTopLeft(find.text('Apri su Shopify')).dy),
      );
    });

    testWidgets('se eBay fallisce Shopify resta, e si riprova solo eBay', (
      tester,
    ) async {
      var guasta = true;
      final ebay = _FonteFinta(
        (_) async => guasta
            ? throw const FonteOfferteException(FonteOfferte.ebay, 'HTTP 502')
            : [daEbay],
        fonte: FonteOfferte.ebay,
      );
      final shopify = _FonteFinta((_) async => [_a('Tex 700 negozio', 5)]);
      await cercaTex(tester, ebay, shopify);
      expect(
        find.text('eBay non ha risposto: potrebbero esserci altre Offerte.'),
        findsOneWidget,
      );
      expect(find.text('Apri su Shopify'), findsOneWidget);

      guasta = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text('Apri su eBay'), findsOneWidget);
      expect((ebay.cercati.length, shopify.cercati.length), (2, 1));
    });

    testWidgets('da fuori UE avvisa, e la migliore è quella UE', (
      tester,
    ) async {
      await cercaTex(
        tester,
        _FonteFinta(
          (_) async => [
            _a('Tex 700 usa', 3, fonte: FonteOfferte.ebay, paese: 'US'),
            daEbay,
          ],
          fonte: FonteOfferte.ebay,
        ),
      );
      const avviso = 'Da fuori UE: possibili dazi e IVA';
      expect(find.text('Tex 700 ebay'), findsOneWidget);
      expect(find.text(avviso), findsNothing);

      await tester.tap(find.text('Vedi altre 1'));
      await tester.pumpAndSettle();
      expect(find.text('Tex 700 usa'), findsOneWidget);
      expect(find.text(avviso), findsOneWidget);
    });
  });

  group('Stati ed errori', () {
    const guasto = FonteOfferteException(FonteOfferte.shopify, 'HTTP 503');
    const nonRiesco = 'Non riesco a cercare Offerte in questo momento.';
    FonteOfferteException quota() => FonteOfferteException(
      FonteOfferte.ebay,
      'HTTP 429',
      riprendeAlle: DateTime(2026, 12, 30, 9),
    );
    _FonteFinta ebay(Future<List<Annuncio>> Function() rispondi) =>
        _FonteFinta((_) => rispondi(), fonte: FonteOfferte.ebay);

    testWidgets('quota esaurita: dice quando torna, senza "Riprova"', (
      tester,
    ) async {
      await cercaTex(
        tester,
        ebay(() async => throw quota()),
        _FonteFinta((_) async => [_a('Tex 700', 5)]),
      );
      expect(
        find.text(
          'Limite giornaliero raggiunto: eBay torna disponibile alle 9:00.',
        ),
        findsOneWidget,
      );
      expect(find.text('Riprova'), findsNothing);
      expect(find.text('Apri su Shopify'), findsOneWidget);
      expect(find.text('Modifica ricerca'), findsOneWidget);
    });

    testWidgets('falliscono tutte: un messaggio, e si riprova solo chi può', (
      tester,
    ) async {
      final prima = ebay(() async => throw quota());
      final seconda = _FonteFinta((_) async => throw guasto);
      await cercaTex(tester, prima, seconda);
      expect(find.text(nonRiesco), findsOneWidget);
      expect(find.text('eBay torna disponibile alle 9:00.'), findsOneWidget);
      expect(find.textContaining('non ha risposto'), findsNothing);
      expect(find.text('Modifica ricerca'), findsNothing);

      seconda.onCerca = (_) async => [_a('Tex 700', 5)];
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect((prima.cercati.length, seconda.cercati.length), (1, 2));
      expect(find.text(nonRiesco), findsNothing);
      expect(find.text('Apri su Shopify'), findsOneWidget);
    });

    Future<void> salvaPreferita(FonteOfferte fonte) => db
        .into(db.offertePreferiteTable)
        .insert(
          OffertePreferiteTableCompanion.insert(
            fonte: fonte,
            annuncioId: '1',
            link: 'https://x.example',
            titoloCercato: 'Zagor',
            createdAt: adesso,
          ),
        );

    testWidgets('fonte chiusa: elimina le sue preferite e avvisa una volta '
        'sola', (tester) async {
      await salvaPreferita(FonteOfferte.ebay);
      await salvaPreferita(FonteOfferte.shopify);
      final chiusa = ebay(
        () async => throw const FonteChiusaException(FonteOfferte.ebay),
      );
      await cercaTex(
        tester,
        chiusa,
        _FonteFinta((_) async => [_a('Tex 700', 5)]),
      );
      expect(find.text('eBay non è più disponibile'), findsOneWidget);
      expect(
        find.textContaining("l'Offerta preferita di eBay è stata eliminata"),
        findsOneWidget,
      );
      final rimaste = await db.select(db.offertePreferiteTable).get();
      expect(rimaste.single.fonte, FonteOfferte.shopify);

      await tester.tap(find.text('Ho capito'));
      await tester.pumpAndSettle();
      expect(
        find.text('eBay non è più disponibile in MyComicBrain.'),
        findsOneWidget,
      );
      expect(find.text('Riprova'), findsNothing);
      expect(find.text('Apri su Shopify'), findsOneWidget);

      await tester.tap(find.text('Aggiorna'));
      await tester.pumpAndSettle();
      expect(chiusa.cercati, hasLength(2));
      expect(find.text('Ho capito'), findsNothing);
    });

    testWidgets('fonte chiusa e l’altra guasta: si riprova solo l’altra', (
      tester,
    ) async {
      final chiusa = ebay(
        () async => throw const FonteChiusaException(FonteOfferte.ebay),
      );
      final altra = _FonteFinta((_) async => throw guasto);
      await cercaTex(tester, chiusa, altra);
      expect(
        find.text('eBay non è più disponibile in MyComicBrain.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect((chiusa.cercati.length, altra.cercati.length), (1, 2));
    });

    testWidgets('eBay spento o guasto non elimina nulla', (tester) async {
      await salvaPreferita(FonteOfferte.ebay);
      await cercaTex(
        tester,
        ebay(
          () async => throw const FonteOfferteException(
            FonteOfferte.ebay,
            'HTTP 503, ebay_spento',
          ),
        ),
      );
      expect(await db.select(db.offertePreferiteTable).get(), hasLength(1));
      expect(find.text('Ho capito'), findsNothing);
    });

    testWidgets('senza rete: lo dice, e al ritorno non riparte da sola', (
      tester,
    ) async {
      final fonte = _FonteFinta((_) async => throw guasto);
      await cercaTex(tester, fonte);
      senzaRete.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Connessione assente'), findsOneWidget);
      expect(find.text('Riprova'), findsNothing);
      expect(find.text('Aggiorna'), findsNothing);
      expect(find.text('Cerca anche su'), findsNothing);

      senzaRete.add(false);
      await tester.pumpAndSettle();
      expect(fonte.cercati, hasLength(1));
      expect(find.text('Riprova'), findsOneWidget);
    });

    testWidgets('"Nessuna Offerta trovata" solo se hanno risposto tutte', (
      tester,
    ) async {
      var guasta = true;
      await cercaTex(
        tester,
        ebay(() async => guasta ? throw guasto : []),
        _FonteFinta((_) async => []),
      );
      expect(find.text('Nessuna Offerta trovata.'), findsNothing);
      expect(find.text('Nessuna Offerta su Shopify.'), findsOneWidget);
      expect(find.textContaining('eBay non ha risposto'), findsOneWidget);

      guasta = false;
      await tester.tap(find.text('Riprova'));
      await tester.pumpAndSettle();
      expect(find.text('Nessuna Offerta trovata.'), findsOneWidget);
      expect(find.text('Nessuna Offerta su Shopify.'), findsNothing);
    });

    testWidgets('se la fonte chiede pochi secondi ritenta una volta sola', (
      tester,
    ) async {
      final fonte = _FonteFinta(
        (_) async => throw const FonteOfferteException(
          FonteOfferte.shopify,
          'HTTP 429',
          attesa: Duration(seconds: 2),
        ),
      );
      await cercaTex(tester, fonte);
      expect(find.text(nonRiesco), findsOneWidget);
      expect(fonte.cercati, hasLength(2));
    });

    testWidgets('se chiede di più non aspetta', (tester) async {
      final fonte = _FonteFinta(
        (_) async => throw const FonteOfferteException(
          FonteOfferte.shopify,
          'HTTP 429',
          attesa: Duration(minutes: 3),
        ),
      );
      await cercaTex(tester, fonte);
      expect(fonte.cercati, hasLength(1));
    });

    testWidgets('dopo 15 secondi smette di aspettare', (tester) async {
      await avvia(tester, _FonteFinta((_) => Completer<Never>().future));
      await tester.enterText(find.byType(TextField).at(0), 'Tex');
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 14));
      expect(find.text('Cerco su Shopify…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(nonRiesco), findsOneWidget);
    });

    Future<void> riapri(WidgetTester tester) async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pumpAndSettle();
    }

    testWidgets('la stessa ricerca riusa i risultati per 10 minuti', (
      tester,
    ) async {
      final fonte = _FonteFinta((_) async => [_a('Tex 700', 5)]);
      await cercaTex(tester, fonte);
      adesso = adesso.add(const Duration(minutes: 9));
      senzaRete.add(true);
      await riapri(tester);
      expect(find.text('La migliore'), findsOneWidget);
      expect(fonte.cercati, hasLength(1));

      // Vale l'orologio, anche se il timer è rimasto indietro.
      adesso = adesso.add(const Duration(minutes: 1));
      await riapri(tester);
      expect(fonte.cercati, hasLength(2));
    });

    testWidgets('passati 10 minuti la memoria si libera', (tester) async {
      final fonte = _FonteFinta((_) async => [_a('Tex 700', 5)]);
      await cercaTex(tester, fonte);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(validitaRisposta);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerca Offerte'));
      await tester.pumpAndSettle();
      expect(fonte.cercati, hasLength(2));
    });

    testWidgets('un errore non si conserva', (tester) async {
      final fonte = _FonteFinta((_) async => throw guasto);
      await cercaTex(tester, fonte);
      await riapri(tester);
      expect(fonte.cercati, hasLength(2));
    });
  });

  group('"Cerca anche su"', () {
    testWidgets('apre il sito con la ricerca; in primo piano senza Offerte', (
      tester,
    ) async {
      final fonte = _FonteFinta((_) async => [_a('Tex 700', 5)]);
      await cercaTex(tester, fonte);
      expect(find.widgetWithText(OutlinedButton, 'Vinted'), findsOneWidget);
      await tester.tap(find.text('Vinted'));
      await tester.tap(find.text('Subito'));
      await tester.pumpAndSettle();
      expect(
        [for (final l in aperti) '$l'],
        [
          'https://www.vinted.it/catalog?search_text=Tex+700',
          'https://www.subito.it/annunci-italia/vendita/usato/?q=Tex+700',
        ],
      );

      // I filtri nascondono l'unica Offerta.
      await tester.tap(find.widgetWithText(AppChip, 'Usato'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Vinted'), findsOneWidget);
    });

    testWidgets('funziona anche senza condizioni accettate', (tester) async {
      await impostazioni.impostaAccettazioneOfferte(null);
      final fonte = _FonteFinta((_) async => []);
      await cercaTex(tester, fonte);
      await tester.tap(find.text('Non ora'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Subito'));
      await tester.pumpAndSettle();
      expect(aperti, hasLength(1));
      expect(fonte.cercati, isEmpty);
    });
  });

  test('l’ora di ripristino è nel fuso dell’utente', () {
    final adesso = DateTime(2026, 12, 30, 10);
    expect(quandoRiprende(DateTime(2026, 12, 30, 18, 5), adesso), 'alle 18:05');
    expect(
      quandoRiprende(DateTime(2026, 12, 31, 9).toUtc(), adesso),
      'domani alle 9:00',
    );
    expect(quandoRiprende(DateTime(2027, 1, 2, 9), adesso), 'il 2/1 alle 9:00');
  });

  testWidgets('senza titolo non cerca', (tester) async {
    final fonte = _FonteFinta((_) async => []);
    await avvia(tester, fonte);
    await tester.tap(find.text('Cerca Offerte'));
    await tester.pumpAndSettle();
    expect(find.text('Scrivi almeno il titolo'), findsOneWidget);
    expect(fonte.cercati, isEmpty);
  });

  testWidgets('chiuso mostra la sola migliore; il resto a richiesta', (
    tester,
  ) async {
    await cercaTex(
      tester,
      _FonteFinta(
        (_) async => [
          _a('Tex 700 cara', 20),
          _a('Tex 700 buona', 5, sped: 4.5),
          _a('Tex 700 ristampa', 1),
          _a('Tex 701', 1),
        ],
      ),
    );

    expect(find.text('Tex 700'), findsOneWidget);
    expect(find.text('Qualsiasi lingua'), findsOneWidget);
    expect(find.text('La migliore'), findsOneWidget);
    expect(find.text('9,50 €'), findsOneWidget);
    expect(find.text('5,00 € + 4,50 € di spedizione'), findsOneWidget);
    expect(find.text('Tex 700 cara'), findsNothing);
    expect(
      find.text('Paese del venditore non indicato: possibili dazi e IVA'),
      findsOneWidget,
    );
    expect(find.textContaining('scartato'), findsNothing);

    await tester.tap(find.text('Vedi altre 1, 1 da verificare'));
    await tester.pumpAndSettle();
    expect(find.text('Tex 700 cara'), findsOneWidget);
    expect(find.text('Da verificare'), findsOneWidget);
    expect(find.text('Ristampa o facsimile'), findsOneWidget);
    expect(find.text('Tex 701'), findsNothing);

    await tester.tap(find.text('Mostra 1 annuncio scartato'));
    await tester.pumpAndSettle();
    expect(find.text('Tex 701'), findsOneWidget);
    expect(find.text('Numero diverso'), findsOneWidget);
    expect(tassi.chiamate, 0);
  });

  testWidgets('"Salva" e cuore: restano pieni in un’altra ricerca', (
    tester,
  ) async {
    await cercaTex(
      tester,
      _FonteFinta(
        (_) async => [
          _a('Tex 700', 5),
          _a('Tex 700 ristampa', 1),
          _a('Tex 701', 1),
        ],
      ),
    );
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.text('Salvata'), findsOneWidget);

    await tester.tap(find.text('Vedi 1 da verificare'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Salva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostra 1 annuncio scartato'));
    await tester.pumpAndSettle();
    // L'annuncio scartato non ha un cuore.
    expect(find.byIcon(Icons.favorite), findsNWidgets(2));
    expect(find.byIcon(Icons.favorite_border), findsNothing);
    expect(aperti, isEmpty);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '');
    await tester.tap(find.text('Cerca Offerte'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('da verificare'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.favorite).first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(await db.select(db.offertePreferiteTable).get(), hasLength(1));
  });

  testWidgets('apre il sito, e lo dice se non ci riesce', (tester) async {
    await cercaTex(tester, _FonteFinta((_) async => [_a('Tex 700', 5)]));
    await tester.tap(find.text('Apri su Shopify'));
    await tester.pumpAndSettle();
    expect(aperti.single.toString(), 'https://negozio.example/Tex%20700');
    expect(find.byType(SnackBar), findsNothing);

    apre = false;
    await tester.tap(find.text('Apri su Shopify'));
    await tester.pumpAndSettle();
    expect(find.text('Non riesco ad aprire Shopify.'), findsOneWidget);
  });

  testWidgets('valuta estera: convertito e originale', (tester) async {
    await cercaTex(
      tester,
      _FonteFinta((_) async => [_a('Tex 700 usa', 13, valuta: 'USD')]),
    );
    expect(find.text('circa 6,50 €'), findsOneWidget);
    expect(find.textContaining('Prezzo originale 13,00 USD'), findsOneWidget);
    expect(tassi.chiamate, 1);
  });

  testWidgets('spedizione ignota: nessuna migliore', (tester) async {
    await cercaTex(
      tester,
      _FonteFinta((_) async => [_a('Tex 700 x', 3, sped: null)]),
    );
    expect(find.text('La migliore'), findsNothing);
    await tester.tap(find.text('Vedi 1 Offerta'));
    await tester.pumpAndSettle();
    expect(find.text('+ spedizione da verificare'), findsOneWidget);
  });

  testWidgets('i filtri ricalcolano senza rifare la ricerca', (tester) async {
    final fonte = _FonteFinta(
      (_) async => [
        _a('Tex 700 nuovo', 5, stato: StatoArticolo.nuovo),
        _a('Tex 700 usato', 9, stato: StatoArticolo.usato),
      ],
    );
    await cercaTex(tester, fonte);
    expect(find.text('Tex 700 nuovo'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppChip, 'Usato'));
    await tester.pumpAndSettle();
    expect(find.text('Tex 700 usato'), findsOneWidget);
    expect(find.text('Tex 700 nuovo'), findsNothing);

    await tester.tap(find.widgetWithText(AppChip, 'Venditori UE'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'I filtri nascondono 2 Offerte: '
        'Shopify non indica il paese del venditore.',
      ),
      findsOneWidget,
    );
    expect(fonte.cercati, hasLength(1));
  });

  testWidgets('"Modifica ricerca" parte dai dati attuali e cerca di nuovo', (
    tester,
  ) async {
    final fonte = _FonteFinta((_) async => []);
    await cercaTex(tester, fonte);
    expect(find.text('Nessuna Offerta trovata.'), findsOneWidget);

    await tester.tap(find.text('Modifica ricerca'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Tex'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '701');
    await tester.tap(find.widgetWithText(FilledButton, 'Cerca'));
    await tester.pumpAndSettle();
    expect(fonte.cercati.last.testoEbay, 'Tex 701');
    expect(find.text('Tex 701'), findsOneWidget);
  });

  testWidgets('solo scartati: si vedono senza aprire altro', (tester) async {
    await cercaTex(tester, _FonteFinta((_) async => [_a('Tex 1', 5)]));
    expect(find.text('Nessuna Offerta corrisponde a Tex 700.'), findsOneWidget);
    expect(find.text('Mostra 1 annuncio scartato'), findsOneWidget);
  });

  testWidgets('caricamento, guasto, "Riprova" e "Aggiorna"', (tester) async {
    var risposta = Completer<List<Annuncio>>();
    final fonte = _FonteFinta((_) => risposta.future);
    await avvia(tester, fonte);
    await tester.enterText(find.byType(TextField).at(0), 'Tex');
    await tester.tap(find.text('Cerca Offerte'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Cerco su Shopify…'), findsOneWidget);

    risposta.completeError(
      const FonteOfferteException(FonteOfferte.shopify, 'prova'),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Non riesco a cercare Offerte in questo momento.'),
      findsOneWidget,
    );

    risposta = Completer()..complete([_a('Tex', 5)]);
    await tester.tap(find.text('Riprova'));
    await tester.pumpAndSettle();
    expect(find.text('La migliore'), findsOneWidget);

    risposta = Completer();
    await tester.tap(find.text('Aggiorna'));
    await tester.pump();
    expect(find.text('Cerco su Shopify…'), findsOneWidget);
    expect(find.text('La migliore'), findsNothing);
    risposta.complete([]);
    await tester.pumpAndSettle();
    expect(fonte.cercati, hasLength(3));
  });
}
