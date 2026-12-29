import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/data/comics_repository.dart';
import 'package:mycomicbrain/core/domain/conversazione.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/pulsanti_offerte.dart';
import 'package:mycomicbrain/core/domain/copia.dart';

import 'contratto/adapter_sotto_contratto.dart';

void main() => contrattoConversazione(creaAdapterDriftInMemoria);

/// Area Conversazione della suite di contratto di `ComicsRepository` (ADR-0007).
void contrattoConversazione(CreaAdapter crea) {
  late AdapterSottoContratto adapter;
  late ComicsRepository repo;

  setUp(() async {
    adapter = await crea();
    repo = adapter.repo;
  });

  tearDown(() => adapter.chiudi());

  Future<String> edizione() async {
    final operaId = await repo.aggiungiOpera(title: 'The Amazing Spider-Man');
    return repo.aggiungiEdizione(operaId: operaId, issueNumberLabel: '1');
  }

  test(
    'getOrCreaConversazione crea una sola riga anche se chiamata più volte',
    () async {
      final id1 = await repo.getOrCreaConversazione();
      final id2 = await repo.getOrCreaConversazione();

      expect(id1, id2);
    },
  );

  test(
    'aggiungiMessaggio + watchMessaggi restituiscono i Messaggi in ordine cronologico',
    () async {
      final conversazioneId = await repo.getOrCreaConversazione();

      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.utente,
        testo: 'Quanti Batman ho?',
        createdAt: DateTime(2026),
      );
      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.assistente,
        testo: 'Ne hai 3.',
        createdAt: DateTime(2026, 1, 2),
      );

      final messaggi = await repo.watchMessaggi(conversazioneId).first;

      expect(messaggi, hasLength(2));
      expect(messaggi[0].createdAt, DateTime(2026));
      expect(messaggi[1].createdAt, DateTime(2026, 1, 2));
      expect(messaggi[0].ruolo, RuoloMessaggio.utente);
      expect(messaggi[0].testo, 'Quanti Batman ho?');
      expect(messaggi[1].ruolo, RuoloMessaggio.assistente);
      expect(messaggi[1].testo, 'Ne hai 3.');
    },
  );

  test(
    'aggiungiMessaggio persiste sottotipoSistema solo per ruolo sistema',
    () async {
      final conversazioneId = await repo.getOrCreaConversazione();

      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.sistema,
        sottotipoSistema: SottotipoSistema.erroreProvider,
        testo: 'Provider AI Testuale non raggiungibile.',
      );

      final messaggi = await repo.watchMessaggi(conversazioneId).first;

      expect(messaggi.single.sottotipoSistema, SottotipoSistema.erroreProvider);
    },
  );

  test(
    'watchMessaggi risolve edizioneIds a runtime su un Messaggio assistente',
    () async {
      final conversazioneId = await repo.getOrCreaConversazione();
      final edizioneId = await edizione();
      await repo.aggiungiCopia(
        edizioneId: edizioneId,
        status: StatoCopia.posseduta,
      );

      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.assistente,
        testo: 'Ho trovato questo:',
        edizioneIds: [edizioneId],
      );

      final messaggi = await repo.watchMessaggi(conversazioneId).first;

      expect(messaggi.single.edizioni, hasLength(1));
      expect(messaggi.single.edizioni.single.edizioneId, edizioneId);
    },
  );

  test(
    "watchMessaggi omette in silenzio un edizioneId di un'Edizione cancellata",
    () async {
      final conversazioneId = await repo.getOrCreaConversazione();
      final edizioneId = await edizione();
      await repo.aggiungiCopia(
        edizioneId: edizioneId,
        status: StatoCopia.posseduta,
      );

      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.assistente,
        testo: 'Ho trovato questo:',
        edizioneIds: [edizioneId],
      );
      await repo.eliminaEdizione(edizioneId);

      final messaggi = await repo.watchMessaggi(conversazioneId).first;

      expect(messaggi.single.edizioni, isEmpty);
    },
  );

  test(
    'eliminaConversazione cancella tutti i Messaggi e la Conversazione stessa',
    () async {
      final conversazioneId = await repo.getOrCreaConversazione();
      await repo.aggiungiMessaggio(
        conversazioneId: conversazioneId,
        ruolo: RuoloMessaggio.utente,
        testo: 'Ciao',
      );

      await repo.eliminaConversazione(conversazioneId);

      expect(await repo.watchMessaggi(conversazioneId).first, isEmpty);
      final nuova = await repo.getOrCreaConversazione();
      expect(nuova, isNot(conversazioneId));
      expect(await repo.watchMessaggi(nuova).first, isEmpty);
    },
  );

  test('i pulsanti "Cerca Offerte" si conservano con il Messaggio', () async {
    final conversazioneId = await repo.getOrCreaConversazione();
    const ricerca = RicercaPronta(
      titolo: 'Tex',
      numero: '1',
      lingua: LinguaFumetto.italiano,
      serieId: 's1',
    );
    await repo.aggiungiMessaggio(
      conversazioneId: conversazioneId,
      ruolo: RuoloMessaggio.assistente,
      testo: 'Ecco.',
      offerte: const PulsantiOfferte([ricerca], altriInSerieId: 's1'),
    );

    final messaggio =
        (await repo.watchMessaggi(conversazioneId).first).single;
    expect(messaggio.offerte!.ricerche, [ricerca]);
    expect(messaggio.offerte!.altriInSerieId, 's1');
  });

  test('watchMessaggi riemette dopo un nuovo Messaggio', () async {
    final conversazioneId = await repo.getOrCreaConversazione();
    final emissioni = repo.watchMessaggi(conversazioneId);

    final attese = expectLater(
      emissioni.map((messaggi) => [for (final m in messaggi) m.testo]),
      emitsThrough(['Ciao']),
    );
    await repo.aggiungiMessaggio(
      conversazioneId: conversazioneId,
      ruolo: RuoloMessaggio.utente,
      testo: 'Ciao',
    );

    await attese;
  });
}
