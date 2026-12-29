import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/data/assistente_client.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/drift_comics_repository.dart';
import 'package:mycomicbrain/core/data/offerte/ricerche_pronte.dart';
import 'package:mycomicbrain/core/domain/copia.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/pulsanti_offerte.dart';

void main() {
  late AppDatabase db;
  late DriftComicsRepository repo;
  late RicerchePronte ricerche;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftComicsRepository(db);
    ricerche = RicerchePronte(repo);
  });
  tearDown(() => db.close());

  Future<String> albo(
    String titolo, {
    String? serieId,
    String? numero,
    String? lingua = 'italiano',
  }) async {
    final id = await repo.aggiungiEdizione(
      operaId: await repo.aggiungiOpera(title: titolo),
      serieId: serieId,
      issueNumber: int.tryParse(numero ?? ''),
      issueNumberLabel: numero,
      language: lingua,
    );
    await repo.aggiungiCopia(edizioneId: id, status: StatoCopia.posseduta);
    return id;
  }

  List<String> etichette() => [
    for (final r in ricerche.pulsanti?.ricerche ?? const <RicercaPronta>[])
      r.etichetta,
  ];

  test('lo schema del tool elenca tutte le lingue riconosciute', () {
    final tool = assistenteTools.singleWhere(
      (t) => t.nome == 'preparaRicercaOfferte',
    );
    final proprieta = tool.parametri['properties']! as Map;
    expect(
      (proprieta['lingua'] as Map)['enum'],
      LinguaFumetto.values.map((l) => l.name),
    );
  });

  test('una sola Serie: si usano il suo nome, la lingua e l’Edizione '
      'posseduta', () async {
    final serie = await repo.aggiungiSerie(name: 'Dylan Dog');
    final uno = await albo('L’alba', serieId: serie, numero: '1');

    final esito = await ricerche.prepara({
      'titolo': 'dylan',
      'numeri': ['2', 1],
    });

    expect(esito, {
      'pulsanti': ['Dylan Dog 1 · Italiano', 'Dylan Dog 2 · Italiano'],
      'restanti': 0,
      'apriLaSerie': false,
    });
    final pronte = ricerche.pulsanti!.ricerche;
    expect((pronte[0].edizioneId, pronte[0].serieId), (uno, serie));
    expect((pronte[1].edizioneId, pronte[1].serieId), (null, serie));
  });

  test('la lingua chiesta dall’utente prevale', () async {
    final serie = await repo.aggiungiSerie(name: 'Dylan Dog');
    await albo('L’alba', serieId: serie, numero: '1');
    await ricerche.prepara({
      'titolo': 'Dylan Dog',
      'numeri': ['1'],
      'lingua': 'inglese',
    });
    expect(etichette(), ['Dylan Dog 1 · Inglese']);
  });

  test('variant e regolare con lo stesso numero: si cerca il numero', () async {
    final serie = await repo.aggiungiSerie(name: 'Tex');
    await albo('A', serieId: serie, numero: '1');
    await albo('B', serieId: serie, numero: '1');
    await ricerche.prepara({
      'titolo': 'Tex',
      'numeri': ['1'],
    });
    expect(ricerche.pulsanti!.ricerche.single.edizioneId, isNull);
  });

  test('fuori dalla collezione: le parole dell’utente, lingua '
      'Qualsiasi', () async {
    await ricerche.prepara({
      'titolo': 'Corto Maltese',
      'numeri': ['#3'],
    });
    final r = ricerche.pulsanti!.ricerche.single;
    expect((r.titolo, r.numero, r.lingua), ('Corto Maltese', '3', null));
    expect((r.edizioneId, r.serieId), (null, null));
  });

  test('i campi vuoti o nulli contano come assenti', () async {
    await ricerche.prepara({
      'titolo': 'Corto Maltese',
      'numeri': [''],
      'lingua': '',
      'soloMancanti': null,
      'idCorrispondenza': '',
    });
    expect(etichette(), ['Corto Maltese']);
  });

  test('una sola Edizione senza Serie', () async {
    final id = await albo('Maus');
    await ricerche.prepara({'titolo': 'maus'});
    expect(ricerche.pulsanti!.ricerche.single.edizioneId, id);
    expect(etichette(), ['Maus · Italiano']);
  });

  test('più corrispondenze: nessun pulsante finché non si sceglie', () async {
    await repo.aggiungiSerie(name: 'Batman e Robin');
    final scelta = await repo.aggiungiSerie(name: 'Batman Inc.');
    final esito = await ricerche.prepara({'titolo': 'Batman'});
    expect(esito['ambiguo'], isTrue);
    expect(esito['totale'], 2);
    expect(ricerche.pulsanti, isNull);

    await ricerche.prepara({'titolo': 'Batman', 'idCorrispondenza': scelta});
    expect(etichette(), ['Batman Inc.']);
  });

  test('il nome identico vince su quelli che lo contengono', () async {
    await repo.aggiungiSerie(name: 'Batman e Robin');
    await repo.aggiungiSerie(name: 'Batman');
    await ricerche.prepara({'titolo': 'batman'});
    expect(etichette(), ['Batman']);
  });

  test('un id inventato e un titolo vuoto non preparano nulla', () async {
    await repo.aggiungiSerie(name: 'Tex');
    expect(
      await ricerche.prepara({'titolo': 'Tex', 'idCorrispondenza': 'boh'}),
      contains('errore'),
    );
    expect(await ricerche.prepara({'titolo': ' '}), contains('errore'));
    expect(ricerche.pulsanti, isNull);
  });

  test('oltre 5: i primi in ordine di numero, i restanti e la Serie', () async {
    final serie = await repo.aggiungiSerie(name: 'Tex', totalIssues: 12);
    await albo('A', serieId: serie, numero: '2');

    final esito = await ricerche.prepara({
      'titolo': 'Tex',
      'soloMancanti': true,
    });

    expect(esito['restanti'], 6);
    expect(esito['apriLaSerie'], isTrue);
    expect(ricerche.pulsanti!.ricerche.map((r) => r.numero), [
      '1',
      '3',
      '4',
      '5',
      '6',
    ]);
    expect(ricerche.pulsanti!.altriInSerieId, serie);
  });

  test('solo mancanti fra quelli chiesti; nessuno: niente pulsanti', () async {
    final serie = await repo.aggiungiSerie(name: 'Tex', totalIssues: 12);
    await albo('A', serieId: serie, numero: '2');
    final esito = await ricerche.prepara({
      'titolo': 'Tex',
      'numeri': ['2'],
      'soloMancanti': true,
    });
    expect(esito, contains('motivo'));
    expect(ricerche.pulsanti, isNull);

    await ricerche.prepara({
      'titolo': 'Tex',
      'numeri': ['1', '2', '3'],
      'soloMancanti': true,
    });
    expect(ricerche.pulsanti!.ricerche.map((r) => r.numero), ['1', '3']);
  });

  test('il limite vale per il turno, anche in più chiamate', () async {
    for (final n in ['10', '9', '8', '7', '6', '5', '5']) {
      await ricerche.prepara({
        'titolo': 'Zagor',
        'numeri': [n],
      });
    }
    expect(ricerche.pulsanti!.ricerche.map((r) => r.numero), [
      '5',
      '6',
      '7',
      '8',
      '9',
    ]);
    expect(ricerche.pulsanti!.altriInSerieId, isNull);
  });

  group('al tocco', () {
    test('Edizione e Serie esistono ancora', () async {
      final serie = await repo.aggiungiSerie(name: 'Tex');
      final id = await albo('A', serieId: serie, numero: '1');
      final r = RicercaPronta(
        titolo: 'Tex',
        numero: '1',
        lingua: LinguaFumetto.inglese,
        edizioneId: id,
        serieId: serie,
      );
      final cercato = await fumettoDaRicerca(repo, r);
      expect((cercato.edizioneId, cercato.serieId), (id, serie));
      expect(cercato.lingua, LinguaFumetto.inglese);
    });

    test('non esistono più: restano titolo, numero e lingua', () async {
      const r = RicercaPronta(
        titolo: 'Tex',
        numero: '1',
        lingua: LinguaFumetto.italiano,
        edizioneId: 'e',
        serieId: 's',
      );
      expect(
        await fumettoDaRicerca(repo, r),
        const FumettoCercato(
          titolo: 'Tex',
          numero: '1',
          lingua: LinguaFumetto.italiano,
        ),
      );
    });
  });
}
