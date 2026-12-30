import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/drift_comics_repository.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/domain/copia.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

void main() {
  late AppDatabase db;
  late OffertePreferiteRepository preferite;
  late DriftComicsRepository catalogo;

  setUp(() {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    preferite = OffertePreferiteRepository(db);
    catalogo = DriftComicsRepository(db);
  });
  tearDown(() => db.close());

  AnnuncioValutato annuncio(
    String id, {
    FonteOfferte fonte = FonteOfferte.shopify,
    Corrispondenza corrispondenza = const Corrispondenza(
      esito: EsitoCorrispondenza.corrispondente,
    ),
  }) => AnnuncioValutato(
    Annuncio(
      fonte: fonte,
      id: id,
      link: Uri.parse('https://negozio.example/$id?variant=1&_gsid=x'),
      titolo: 'Titolo del venditore',
      prezzo: 5,
      valuta: 'EUR',
      venditore: 'Negozio',
    ),
    corrispondenza,
  );
  const tex = FumettoCercato(
    titolo: 'Tex',
    numero: '700',
    lingua: LinguaFumetto.italiano,
  );
  Future<List<OffertaPreferitaData>> righe() =>
      db.select(db.offertePreferiteTable).get();

  test('conserva solo il riferimento, mai il contenuto (ADR-0010)', () async {
    // Una colonna nuova va confrontata con i termini delle fonti.
    expect(
      [for (final c in db.offertePreferiteTable.$columns) c.$name],
      [
        'id',
        'fonte',
        'annuncio_id',
        'link',
        'titolo_cercato',
        'numero_cercato',
        'lingua_cercata',
        'edizione_id',
        'serie_id',
        'motivi_da_verificare',
        'scaduta_il',
        'created_at',
      ],
    );

    await preferite.salva(tex, annuncio('1'));
    final p = (await righe()).single;
    expect(p.link, 'https://negozio.example/1?variant=1&_gsid=x');
    expect((p.titoloCercato, p.numeroCercato), ('Tex', '700'));
    expect(p.linguaCercata, LinguaFumetto.italiano);
    expect(p.motiviDaVerificare, isNull);
    expect('$p', isNot(contains('venditore')));
  });

  test('una sola per annuncio, legata al primo fumetto', () async {
    await preferite.salva(tex, annuncio('1'));
    await preferite.salva(
      const FumettoCercato(titolo: 'Zagor'),
      annuncio('1'),
    );
    await preferite.salva(tex, annuncio('1', fonte: FonteOfferte.ebay));
    expect(
      [for (final p in await righe()) (p.fonte, p.titoloCercato)],
      unorderedEquals([
        (FonteOfferte.shopify, 'Tex'),
        (FonteOfferte.ebay, 'Tex'),
      ]),
    );

    await preferite.elimina((fonte: FonteOfferte.shopify, id: '1'));
    expect(await preferite.watchAnnunciSalvati().first, {
      (fonte: FonteOfferte.ebay, id: '1'),
    });
  });

  test(
    '"Da verificare" conserva i motivi, uno scartato non si salva',
    () async {
      await preferite.salva(
        tex,
        annuncio(
          '1',
          corrispondenza: const Corrispondenza(
            esito: EsitoCorrispondenza.daVerificare,
            motivi: [MotivoCorrispondenza.lotto, MotivoCorrispondenza.ristampa],
          ),
        ),
      );
      expect((await righe()).single.motiviDaVerificare, ['lotto', 'ristampa']);

      expect(
        () => preferite.salva(
          tex,
          annuncio(
            '2',
            corrispondenza: const Corrispondenza(
              esito: EsitoCorrispondenza.scartato,
            ),
          ),
        ),
        throwsArgumentError,
      );
      expect(await righe(), hasLength(1));
    },
  );

  test('eliminando Edizione e Serie resta, senza collegamento', () async {
    final serieId = await catalogo.aggiungiSerie(name: 'Tex');
    final operaId = await catalogo.aggiungiOpera(title: 'Tex');
    Future<String> edizione(int n) => catalogo.aggiungiEdizione(
      operaId: operaId,
      serieId: serieId,
      issueNumber: n,
    );
    final e1 = await edizione(1);
    final e2 = await edizione(2);
    final cercato = FumettoCercato(
      titolo: 'Tex',
      numero: '1',
      edizioneId: e1,
      serieId: serieId,
    );
    await preferite.salva(cercato, annuncio('1'));

    await catalogo.eliminaEdizione(e1);
    var p = (await righe()).single;
    expect((p.edizioneId, p.serieId), (null, serieId));

    // L'ultima Edizione porta via anche la Serie.
    await catalogo.eliminaEdizione(e2);
    p = (await righe()).single;
    expect((p.edizioneId, p.serieId), (null, null));

    // Salvata da una ricerca rimasta aperta dopo l'eliminazione.
    await preferite.salva(cercato, annuncio('2'));
    p = (await righe()).last;
    expect((p.edizioneId, p.serieId), (null, null));
  });

  test('unendo Serie duplicate segue la Serie che resta', () async {
    for (final id in ['a', 'b']) {
      await db
          .into(db.serieTable)
          .insert(SerieTableCompanion.insert(id: Value(id), name: 'Tex'));
    }
    await preferite.salva(
      const FumettoCercato(titolo: 'Tex', serieId: 'b'),
      annuncio('1'),
    );
    await catalogo.unisciSerieDuplicate();
    expect((await righe()).single.serieId, 'a');
  });

  test('elenco per titolo attuale della Serie, fonte e numero; senza numero '
      'in testa', () async {
    final serie = await catalogo.aggiungiSerie(name: 'Zagor');
    FumettoCercato zagor(String? n) =>
        FumettoCercato(titolo: 'Vecchio nome', numero: n, serieId: serie);
    await preferite.salva(zagor('10'), annuncio('a'));
    await preferite.salva(zagor('9'), annuncio('b'));
    await preferite.salva(zagor(null), annuncio('c'));
    await preferite.salva(zagor('9'), annuncio('d', fonte: FonteOfferte.ebay));
    await preferite.salva(tex, annuncio('e'));

    final elenco = await preferite.watchElenco().first;
    expect(
      [for (final p in elenco) (p.titolo, p.dati.annuncioId)],
      [
        ('Tex', 'e'),
        ('Zagor', 'd'),
        ('Zagor', 'c'),
        ('Zagor', 'b'),
        ('Zagor', 'a'),
      ],
    );
  });

  test('conta le salvate e le scadute', () async {
    expect(await preferite.watchConteggio().first, (salvate: 0, scadute: 0));
    await preferite.salva(tex, annuncio('1'));
    await preferite.salva(tex, annuncio('2'));
    const chiave = (fonte: FonteOfferte.shopify, id: '1');
    await preferite.impostaScaduta(chiave, DateTime(2026, 12, 29));
    expect(await preferite.watchConteggio().first, (salvate: 2, scadute: 1));
    await preferite.impostaScaduta(chiave, null);
    expect(await preferite.watchConteggio().first, (salvate: 2, scadute: 0));
  });

  test('possedute: solo Copie possedute o prestate, con la data della più '
      'recente', () async {
    final opera = await catalogo.aggiungiOpera(title: 'Tex');
    final date = <String, DateTime>{};
    for (final (i, status) in StatoCopia.values.indexed) {
      final edizione = await catalogo.aggiungiEdizione(operaId: opera);
      for (final giorno in [20, 10 + i]) {
        await catalogo.aggiungiCopia(
          edizioneId: edizione,
          // La più recente è sempre venduta: non deve contare.
          status: giorno == 20 ? StatoCopia.venduta : status,
          createdAt: DateTime(2026, 12, giorno),
        );
      }
      if (status == StatoCopia.posseduta || status == StatoCopia.prestata) {
        await catalogo.aggiungiCopia(
          edizioneId: edizione,
          status: status,
          createdAt: DateTime(2026, 12, 5),
        );
        date[edizione] = DateTime(2026, 12, 10 + i);
      }
    }
    final possedute = await preferite.watchPossedute().first;
    expect({for (final e in possedute) e.id: e.ultimaCopia.toLocal()}, date);
  });

  test('ripristina rimette gli stessi dati con un id nuovo', () async {
    await preferite.salva(tex, annuncio('1'));
    final prima = (await righe()).single;
    await preferite.elimina((fonte: FonteOfferte.shopify, id: '1'));
    await preferite.ripristina(prima);
    final dopo = (await righe()).single;
    expect(dopo.id, isNot(prima.id));
    expect(dopo.copyWith(id: prima.id), prima);
  });
}
