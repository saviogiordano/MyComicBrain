import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

/// Un'Edizione con almeno una Copia posseduta o prestata, ridotta a ciò che
/// serve per riconoscere il fumetto di un'Offerta preferita.
class EdizionePosseduta {
  EdizionePosseduta({
    required this.id,
    required this.titolo,
    required this.ultimaCopia,
    this.serieId,
    this.serie,
    int? numero,
    String? etichettaNumero,
    String? volume,
    String? lingua,
  }) : lingua = LinguaFumetto.daTesto(lingua),
       _etichetta = EtichettaNumero.leggi(etichettaNumero),
       _numeroIntero = numero,
       _numeroIncerto =
           _numeri(etichettaNumero) > 1 ||
           (numero == null &&
               _numeri(etichettaNumero) == 0 &&
               _numeri(volume) > 0);

  final String id;

  /// Il titolo dell'Opera.
  final String titolo;

  /// Quando è stata aggiunta la più recente delle Copie possedute.
  final DateTime ultimaCopia;
  final String? serieId;
  final String? serie;
  final LinguaFumetto? lingua;
  final EtichettaNumero _etichetta;
  final int? _numeroIntero;

  /// "12/13", o un volume numerato senza numero dell'albo: non si sa quale
  /// numero confrontare.
  final bool _numeroIncerto;

  late final String? _numero = _canonico(
    _etichetta.numero ?? _numeroIntero?.toString(),
  );
  late final List<String> _paroleSerie = _parole(serie ?? titolo);
  late final List<String> _paroleEtichetta = _parole(
    _etichetta.parole.join(' '),
  );

  static int _numeri(String? testo) => RegExp(
    r'\d+(?:\.\d+)?',
  ).allMatches((testo ?? '').replaceAll(RegExp(r'\b1:\d+\b'), ' ')).length;
}

/// Se il fumetto di [preferita] è entrato in collezione dopo il salvataggio
/// (§37.7). Nei casi dubbi risponde di no.
bool oraInCollezione(
  OffertaPreferitaData preferita,
  Iterable<EdizionePosseduta> possedute,
) => possedute.any(
  (e) =>
      e.ultimaCopia.isAfter(preferita.createdAt) &&
      _stessoFumetto(preferita, e),
);

bool _stessoFumetto(OffertaPreferitaData p, EdizionePosseduta e) {
  if (p.edizioneId case final id?) return e.id == id;

  if (e._numeroIncerto) return false;
  if (p.linguaCercata != null && p.linguaCercata != e.lingua) return false;
  if (p.serieId != null && p.serieId != e.serieId) return false;

  final etichetta = EtichettaNumero.leggi(p.numeroCercato);
  if (_canonico(etichetta.numero) != e._numero) return false;

  final cercato = _parole([p.titoloCercato, ...etichetta.parole].join(' '));
  final completo = [...e._paroleSerie, ...e._paroleEtichetta];
  if (e._numero == null) {
    // Il solo nome della Serie non dice quale dei suoi volumi senza numero.
    return _uguali(cercato, _parole(e.titolo)) ||
        (e._paroleEtichetta.isNotEmpty && _uguali(cercato, completo));
  }
  if (_uguali(cercato, completo)) return true;

  // Stessa Serie ma titolo diverso: o la Serie ha cambiato nome dopo il
  // salvataggio, o uno dei due è uno speciale ("Tex Annual" 1, "Tex" 1).
  return p.serieId != null &&
      !_iniziaCon(cercato, e._paroleSerie) &&
      _iniziaCon(
        cercato.reversed.toList(),
        e._paroleEtichetta.reversed.toList(),
      );
}

/// Un titolo senza lettere latine resta intero: ridotto a parole sarebbe
/// vuoto, e uguale a ogni altro.
List<String> _parole(String testo) {
  final normalizzato = normalizzaTesto(testo).trim();
  final parole = paroleDi(normalizzato);
  return parole.isEmpty && normalizzato.isNotEmpty ? [normalizzato] : parole;
}

/// "Spider-Man" e "Spiderman" sono lo stesso titolo.
bool _uguali(List<String> a, List<String> b) => a.join() == b.join();

bool _iniziaCon(List<String> parole, List<String> inizio) =>
    parole.length >= inizio.length &&
    inizio.indexed.every((voce) => parole[voce.$1] == voce.$2);

/// "007" è "7".
String? _canonico(String? numero) =>
    numero?.replaceFirst(RegExp(r'^0+(?=\d)'), '');
