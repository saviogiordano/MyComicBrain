import 'package:mycomicbrain/core/data/comics_repository.dart';
import 'package:mycomicbrain/core/data/numero_pulito.dart';
import 'package:mycomicbrain/core/domain/edizione_collezione.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/pulsanti_offerte.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

typedef _Serie = ({String id, String nome});

/// Il tool `preparaRicercaOfferte` dell'Assistente (§37.2) durante un turno:
/// traduce le richieste del modello in ricerche pronte. Non interroga
/// nessuna fonte: al modello tornano solo dati della collezione.
class RicerchePronte {
  RicerchePronte(this._repository);

  final ComicsRepository _repository;

  /// Tutte quelle chieste nel turno, anche in più chiamate.
  final _ricerche = <RicercaPronta>{};

  static const _massimoCorrispondenze = 10;

  /// `null` se il modello non ne ha preparata nessuna.
  PulsantiOfferte? get pulsanti {
    if (_ricerche.isEmpty) return null;
    final ordinate = _ordinate;
    return PulsantiOfferte(
      ordinate.take(PulsantiOfferte.massimo).toList(),
      altriInSerieId: ordinate
          .skip(PulsantiOfferte.massimo)
          .map((r) => r.serieId)
          .nonNulls
          .firstOrNull,
    );
  }

  Future<Map<String, Object?>> prepara(Map<String, Object?> argomenti) async {
    final titolo = (argomenti['titolo'] as String?)?.trim() ?? '';
    if (_chiave(titolo).isEmpty) {
      return {'errore': "Manca il titolo: chiedilo all'utente."};
    }
    final numeri = {
      for (final n in switch (argomenti['numeri']) {
        final List<Object?> lista => lista,
        final valore => [valore],
      })
        ?numeroPulito(n?.toString()),
    };
    final lingua = LinguaFumetto.daTesto(argomenti['lingua'] as String?);
    final soloMancanti = argomenti['soloMancanti'] == true;
    // Alcuni modelli riempiono i campi che non usano con una stringa vuota.
    final id = switch (argomenti['idCorrispondenza']) {
      final String s when s.trim().isNotEmpty => s.trim(),
      _ => null,
    };

    final indice = await _repository.watchIndiceCollezione().first;
    var (serie, edizioni) = await _corrispondenze(titolo, indice);
    if (id != null) {
      serie = [...serie.where((s) => s.id == id)];
      edizioni = [...edizioni.where((e) => e.edizioneId == id)];
      if (serie.isEmpty && edizioni.isEmpty) {
        return {'errore': 'Nessuna corrispondenza con questo id.'};
      }
    } else if (numeri.isNotEmpty) {
      edizioni = [...edizioni.where((e) => numeri.contains(_numero(e)))];
    }

    if (soloMancanti) {
      if (serie.isEmpty) return {'trovata': false};
      if (serie.length > 1) return _ambigua(serie, const []);
      final incomplete = await _repository.watchSerieIncomplete().first;
      final mancanti = {
        for (final s in incomplete)
          if (s.serieId == serie.single.id)
            for (final n in s.numeriMancanti) '$n',
      };
      final scelti = numeri.isEmpty ? mancanti : mancanti.intersection(numeri);
      if (scelti.isEmpty) {
        return {
          'pulsanti': <String>[],
          'motivo':
              'Nessun Numero mancante noto fra quelli chiesti: la Serie è '
              'completa oppure non ne è indicato il numero totale.',
        };
      }
      return _aggiungi(await _diSerie(serie.single, scelti, indice), lingua);
    }

    // Senza una Serie, a ogni numero corrisponde un'Edizione diversa.
    final perNumero = serie.isEmpty && id == null && numeri.isNotEmpty;
    final ambigua = perNumero
        ? numeri.any((n) => edizioni.where((e) => _numero(e) == n).length > 1)
        : serie.length + edizioni.length > 1;
    if (ambigua) return _ambigua(serie, edizioni);

    if (serie.isNotEmpty) {
      return _aggiungi(await _diSerie(serie.single, numeri, indice), lingua);
    }
    if (perNumero) {
      return _aggiungi([
        for (final n in numeri)
          await _diEdizione(
                edizioni.where((e) => _numero(e) == n).firstOrNull,
              ) ??
              FumettoCercato.aMano(titolo: titolo, numero: n),
      ], lingua);
    }
    return _aggiungi([
      await _diEdizione(edizioni.firstOrNull) ??
          FumettoCercato.aMano(titolo: titolo),
    ], lingua);
  }

  /// Le Serie, e le Edizioni fuori da quelle Serie, che contengono [titolo].
  /// Se qualcuna si chiama proprio così, conta solo quella: altrimenti
  /// "Batman" sarebbe ambiguo per sempre accanto a "Batman e Robin".
  Future<(List<_Serie>, List<EdizioneCollezioneIndice>)> _corrispondenze(
    String titolo,
    List<EdizioneCollezioneIndice> indice,
  ) async {
    final cercato = _chiave(titolo);
    bool contiene(String nome) => ' ${_chiave(nome)} '.contains(' $cercato ');
    final serie = [
      for (final s in await _repository.cercaSerie(''))
        if (contiene(s.name)) (id: s.id, nome: s.name),
    ];
    final idSerie = {for (final s in serie) s.id};
    final edizioni = [
      for (final e in indice)
        if (!idSerie.contains(e.serieId) && contiene(e.titolo)) e,
    ];
    final serieEsatte = [...serie.where((s) => _chiave(s.nome) == cercato)];
    final edizioniEsatte = [
      ...edizioni.where((e) => _chiave(e.titolo) == cercato),
    ];
    return serieEsatte.isEmpty && edizioniEsatte.isEmpty
        ? (serie, edizioni)
        : (serieEsatte, edizioniEsatte);
  }

  Future<List<FumettoCercato>> _diSerie(
    _Serie serie,
    Set<String> numeri,
    List<EdizioneCollezioneIndice> indice,
  ) async {
    final lingua = LinguaFumetto.piuFrequente(
      await _repository.lingueEdizioniDiSerie(serie.id),
    );
    FumettoCercato cercato(String? numero) => FumettoCercato(
      titolo: serie.nome,
      numero: numero,
      lingua: lingua,
      serieId: serie.id,
    );
    if (numeri.isEmpty) return [cercato(null)];
    return [
      for (final n in numeri)
        // Più Edizioni con lo stesso numero sono variant o ristampe: si
        // cerca il numero, non una di loro.
        switch ([
          ...indice.where((e) => e.serieId == serie.id && _numero(e) == n),
        ]) {
          [final unica] => await _diEdizione(unica) ?? cercato(n),
          _ => cercato(n),
        },
    ];
  }

  Future<FumettoCercato?> _diEdizione(EdizioneCollezioneIndice? e) async {
    if (e == null) return null;
    final dettaglio = await _repository.watchEdizione(e.edizioneId).first;
    return dettaglio == null ? null : FumettoCercato.daEdizione(dettaglio);
  }

  Map<String, Object?> _aggiungi(
    List<FumettoCercato> cercati,
    LinguaFumetto? lingua,
  ) {
    for (final c in cercati) {
      // La lingua chiesta dall'utente prevale su quella della collezione.
      _ricerche.add(
        RicercaPronta.da(
          lingua == null
              ? c
              : c.modificato(
                  titolo: c.titolo,
                  numero: c.numero,
                  lingua: lingua,
                ),
        ),
      );
    }
    final pronti = pulsanti!;
    return {
      'pulsanti': [for (final r in pronti.ricerche) r.etichetta],
      'restanti': _ricerche.length - pronti.ricerche.length,
      'apriLaSerie': pronti.altriInSerieId != null,
    };
  }

  static Map<String, Object?> _ambigua(
    List<_Serie> serie,
    List<EdizioneCollezioneIndice> edizioni,
  ) {
    final corrispondenze = <Map<String, Object?>>[
      for (final s in serie) {'id': s.id, 'serie': s.nome},
      for (final e in edizioni)
        {
          'id': e.edizioneId,
          'titolo': e.titolo,
          'serie': e.serieName,
          'numero': _numero(e),
          'editore': e.publisher,
          'lingua': e.language,
        },
    ];
    return {
      'ambiguo': true,
      'totale': corrispondenze.length,
      'corrispondenze': corrispondenze.take(_massimoCorrispondenze).toList(),
    };
  }

  /// In ordine di numero dentro ogni titolo, i titoli come sono stati chiesti.
  List<RicercaPronta> get _ordinate {
    final titoli = {for (final r in _ricerche) r.titolo}.toList();
    double valore(RicercaPronta r) =>
        r.numero == null ? -1 : double.tryParse(r.numero!) ?? double.infinity;
    return _ricerche.toList()..sort((a, b) {
      final perTitolo = titoli.indexOf(a.titolo) - titoli.indexOf(b.titolo);
      if (perTitolo != 0) return perTitolo;
      final perNumero = valore(a).compareTo(valore(b));
      return perNumero != 0
          ? perNumero
          : (a.numero ?? '').compareTo(b.numero ?? '');
    });
  }

  static String _chiave(String testo) =>
      paroleDi(normalizzaTesto(testo)).join(' ');

  static String? _numero(EdizioneCollezioneIndice e) =>
      numeroPulito(e.issueNumberLabel) ?? e.issueNumber?.toString();
}

/// Il fumetto da cercare al tocco di un pulsante, anche molto dopo: resta
/// quello scritto sul pulsante, legato all'Edizione o alla Serie solo se
/// esistono ancora.
Future<FumettoCercato> fumettoDaRicerca(
  ComicsRepository repository,
  RicercaPronta ricerca,
) async {
  if (ricerca.edizioneId case final id?) {
    final edizione = await repository.watchEdizione(id).first;
    if (edizione != null) {
      return FumettoCercato.daEdizione(edizione).modificato(
        titolo: ricerca.titolo,
        numero: ricerca.numero,
        lingua: ricerca.lingua,
      );
    }
  }
  final serieId = ricerca.serieId;
  final esiste =
      serieId != null &&
      await repository.watchSerieDettaglio(serieId).first != null;
  return FumettoCercato(
    titolo: ricerca.titolo,
    numero: ricerca.numero,
    lingua: ricerca.lingua,
    serieId: esiste ? serieId : null,
  );
}
