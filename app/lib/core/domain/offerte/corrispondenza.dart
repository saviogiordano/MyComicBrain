import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

/// Quanto un annuncio corrisponde al fumetto cercato (§37.4, `CONTEXT.md`).
enum EsitoCorrispondenza { corrispondente, daVerificare, scartato }

/// Il perché di un esito diverso da "corrispondente", da mostrare all'utente.
enum MotivoCorrispondenza {
  titoloDiverso(EsitoCorrispondenza.scartato, 'Titolo diverso'),
  numeroAssente(EsitoCorrispondenza.scartato, 'Numero non indicato'),
  numeroDiverso(EsitoCorrispondenza.scartato, 'Numero diverso'),
  altraLingua(EsitoCorrispondenza.scartato, 'Altra lingua'),
  altroArticolo(EsitoCorrispondenza.scartato, 'Non è un fumetto'),
  serieAffine(
    EsitoCorrispondenza.daVerificare,
    'Potrebbe essere una serie affine',
  ),
  piuNumeri(EsitoCorrispondenza.daVerificare, 'Il titolo cita più numeri'),
  forseAnno(
    EsitoCorrispondenza.daVerificare,
    'Il numero potrebbe essere un anno',
  ),
  numeroInatteso(
    EsitoCorrispondenza.daVerificare,
    "L'annuncio indica un numero di volume",
  ),
  lotto(
    EsitoCorrispondenza.daVerificare,
    "Lotto o numero a scelta: prezzo dell'annuncio, non del singolo albo",
  ),
  ristampa(EsitoCorrispondenza.daVerificare, 'Ristampa o facsimile'),
  stampaDiversa(EsitoCorrispondenza.daVerificare, 'Tipo di stampa diverso'),
  cofanetto(EsitoCorrispondenza.daVerificare, 'Cofanetto'),
  incompleto(EsitoCorrispondenza.daVerificare, 'Incompleto o senza copertina');

  const MotivoCorrispondenza(this.esito, this.testo);

  final EsitoCorrispondenza esito;
  final String testo;
}

class Corrispondenza {
  const Corrispondenza({
    required this.esito,
    this.motivi = const [],
    this.variant = false,
    this.linguaNonDichiarata = false,
  });

  final EsitoCorrispondenza esito;

  /// I soli motivi dell'[esito]: vuota se corrispondente.
  final List<MotivoCorrispondenza> motivi;

  /// L'annuncio dichiara una variant: etichetta, non un dubbio.
  final bool variant;

  /// Si cercava una lingua e l'annuncio non ne dichiara nessuna.
  final bool linguaNonDichiarata;
}

/// Applica le regole di §37.4 al titolo di un annuncio. Il titolo è quasi
/// l'unico indizio disponibile, quindi a volte sbaglia: nel dubbio l'esito è
/// "da verificare", che non può mai essere indicato come il migliore.
Corrispondenza valutaCorrispondenza(
  FumettoCercato cercato,
  String titoloAnnuncio,
) {
  final paroleTitolo = paroleDi(normalizzaTesto(cercato.titolo));
  final testo = normalizzaTesto(titoloAnnuncio);
  final trovato = _trovaTitolo(paroleTitolo, testo);
  if (trovato == null) {
    return const Corrispondenza(
      esito: EsitoCorrispondenza.scartato,
      motivi: [MotivoCorrispondenza.titoloDiverso],
    );
  }

  // Tutto ciò che segue guarda l'annuncio senza il titolo cercato, così una
  // parola o un numero del titolo ("100 Bullets") non pesa come indizio.
  final resto = trovato.resto;
  final motivi = <MotivoCorrispondenza>{};
  bool contiene(RegExp termini) => termini
      .allMatches(resto)
      .any((m) => !paroleDi(m[0]!).every(paroleTitolo.contains));

  final senzaAllegati = resto.replaceAll(_allegati, ' ');
  if (_altriArticoli
      .allMatches(senzaAllegati)
      .any((m) => !paroleDi(m[0]!).every(paroleTitolo.contains))) {
    motivi.add(MotivoCorrispondenza.altroArticolo);
  }
  if (contiene(_cofanetto)) motivi.add(MotivoCorrispondenza.cofanetto);
  if (contiene(_incompleto)) motivi.add(MotivoCorrispondenza.incompleto);

  final lingue = _lingueDichiarate(resto);
  final lingua = cercato.lingua;
  if (lingua != null && lingue.isNotEmpty && !lingue.contains(lingua)) {
    motivi.add(MotivoCorrispondenza.altraLingua);
  }

  final stampa = TipoStampa.daTesto(resto);
  switch ((cercato.tipoStampa, stampa)) {
    case (TipoStampa.originale || TipoStampa.variant, TipoStampa.ristampa):
      motivi.add(MotivoCorrispondenza.ristampa);
    case (TipoStampa.variant, TipoStampa.originale) ||
        (TipoStampa.ristampa, TipoStampa.originale || TipoStampa.variant):
      motivi.add(MotivoCorrispondenza.stampaDiversa);
    case _:
      break;
  }

  final numeri = _Numeri.leggi(resto);
  final motivoNumero = _confrontaNumero(
    cercato.numero,
    numeri,
    lotto: contiene(_lotto),
  );
  if (motivoNumero != null) motivi.add(motivoNumero);

  if (_forseSerieAffine(resto, trovato, paroleTitolo)) {
    motivi.add(MotivoCorrispondenza.serieAffine);
  }

  final esito = motivi.fold(
    EsitoCorrispondenza.corrispondente,
    (peggiore, m) => m.esito.index > peggiore.index ? m.esito : peggiore,
  );
  return Corrispondenza(
    esito: esito,
    motivi: [
      for (final m in motivi)
        if (m.esito == esito) m,
    ],
    variant: stampa == TipoStampa.variant,
    linguaNonDichiarata: lingua != null && lingue.isEmpty,
  );
}

// --- Parole -----------------------------------------------------------

/// Articoli in vendita che non sono un albo. Elenco volutamente breve: è
/// l'unico punto da ritoccare quando passa qualcosa che non è un fumetto.
final _altriArticoli = RegExp(
  r'\b(?:carte|cards?|tcg|puzzle|poster|buste|bustine|figurine|stickers?|'
  'funko|action figure|statua|statuetta|portachiavi|tazza|maglietta|t-shirt|'
  'dvd|blu-ray|solo (?:la )?copertina|cover only)'
  r'\b|^\W*busta\b',
);

/// "Con poster", "+ carte": l'albo ha un allegato, resta un albo.
final _allegati = RegExp(
  r'(?:\b(?:con|in|with|completo di)\s+|\+\s*)(?:\w+\s+)?'
  r'(?:poster|carte|cards?|buste|busta|bustine|figurine|stickers?|puzzle)\b',
);

final _cofanetto = RegExp(r'\b(?:cofanett[oi]|box ?set|slipcase)\b');

final _incompleto = RegExp(
  r'\b(?:incomplet[oaie]|mancan(?:o|te|ti) pagin[ae]|coverless|'
  r'(?:senza|priv[oa] di|manca(?:nte)?(?: la)?) copertina)\b',
);

final _lotto = RegExp(
  r'\b(?:lott[oi]|lot|scegli(?:ere)?|a scelta|choose|pick|sequenza|blocco|'
  r'stock|raccolta|collezione|serie completa|bundle|full run|disponibili)\b',
);

/// Parole che da sole indicano un'altra testata, ovunque si trovino.
const _paroleSerieAffine = {
  'super', 'gt', 'kai', 'gaiden', 'annual', 'speciale', 'special', //
  'almanacco', 'maxi', 'gigante', 'giant', 'ultimate', 'spinoff', //
};

/// Parole che fra titolo e numero non fanno pensare a un'altra testata.
const Set<String> _paroleNeutre = {
  // articoli e preposizioni
  ..._nonSignificative, 'in', 'da', 'con', 'per', 'del', 'della', 'su',
  // l'oggetto
  'fumetto', 'fumetti', 'manga', 'comic', 'comics', 'comicbook', 'book', //
  'albo', 'albi', 'albetto', 'giornalino', 'libretto', 'rivista', 'mensile', //
  'numero', 'numeri', 'num', 'n', 'nr', 'no', 'nro', 'issue', //
  'vol', 'volume', 'volumi', 'v', 'tomo', 'serie', 'series', 'collana', //
  'edizione', 'edizioni', 'edition', 'prima', 'first', 'stampa', //
  'print', 'printing', 'originale', 'original', 'copertina', 'cover', //
  'anno', 'inedito', 'edicola', 'spillato', 'brossurato', 'bonellide',
  // condizione
  'nuovo', 'usato', 'ottimo', 'buono', 'perfetto', 'raro', //
  'nm', 'mint', 'near', 'vf', 'fn', 'cgc', 'cbcs',
  // editori
  'bonelli', 'sergio', 'editore', 'editoriale', 'cepim', 'araldo', //
  'daim', 'press', 'panini', 'planet', 'marvel', 'italia', 'corno', 'dc', //
  'star', 'play', 'magazine', 'rw', 'lion', 'jpop', 'j', 'pop', 'disney', //
  'mondadori', 'image', 'dark', 'horse', 'astorina', 'cosmo', 'saldapress', //
  'bao', 'publishing', 'dynit', 'goen', 'kappa', 'granata',
  // offerta, lotto e tipo di stampa, già giudicati altrove
  'lotto', 'lotti', 'lot', 'scegli', 'scelta', 'choose', 'pick', //
  'sequenza', 'blocco', 'stock', 'raccolta', 'collezione', 'completa', //
  'bundle', 'disponibili', 'offerta', 'ristampa', 'ristampe', 'reprint', //
  'facsimile', 'replica', 'anastatica', 'variant', 'variante', 'virgin', //
  'cofanetto', 'box', 'set',
};

const _nonSignificative = {
  'il', 'lo', 'la', 'i', 'gli', 'le', 'l', 'un', 'uno', 'una', 'di', 'd', //
  'e', 'ed', 'a', 'the', 'an', 'of', 'and',
};

// --- Titolo -----------------------------------------------------------

typedef _TitoloTrovato = ({String resto, int inizio, int fine});

/// Cerca nell'annuncio tutte le parole significative del titolo, in
/// qualunque ordine. "Spider-Man" e "Spiderman" sono la stessa parola.
/// Restituisce l'annuncio con quelle parole cancellate, a pari lunghezza, o
/// `null` se ne manca una.
_TitoloTrovato? _trovaTitolo(List<String> titolo, String testo) {
  final significative = titolo.where((p) => !_nonSignificative.contains(p));
  final richieste = significative.isEmpty ? titolo : significative.toList();
  if (richieste.isEmpty) return null;

  final parole = RegExp('[a-z0-9]+').allMatches(testo).toList();
  final usate = <int>{};

  int? cerca(String parola, int da) {
    for (var k = 0; k < parole.length; k++) {
      final i = (da + k) % parole.length;
      if (!usate.contains(i) && parole[i][0] == parola) return i;
    }
    return null;
  }

  var prossima = 0;
  for (var i = 0; i < richieste.length; i++) {
    final parola = richieste[i];
    final intera = cerca(parola, prossima);
    if (intera != null) {
      usate.add(intera);
      prossima = intera + 1;
      continue;
    }
    // Il titolo ha "spider man", l'annuncio "spiderman".
    if (i + 1 < richieste.length) {
      final unita = cerca(parola + richieste[i + 1], prossima);
      if (unita != null) {
        usate.add(unita);
        prossima = unita + 1;
        i++;
        continue;
      }
    }
    // Il titolo ha "spiderman", l'annuncio "spider man".
    var divisa = false;
    for (var j = 0; j + 1 < parole.length; j++) {
      if (!usate.contains(j) &&
          !usate.contains(j + 1) &&
          '${parole[j][0]}${parole[j + 1][0]}' == parola) {
        usate.addAll([j, j + 1]);
        prossima = j + 2;
        divisa = true;
        break;
      }
    }
    if (!divisa) return null;
  }

  var resto = testo;
  var inizio = testo.length;
  var fine = 0;
  for (final i in usate) {
    final m = parole[i];
    resto = resto.replaceRange(m.start, m.end, ' ' * (m.end - m.start));
    if (m.start < inizio) inizio = m.start;
    if (m.end > fine) fine = m.end;
  }
  return (resto: resto, inizio: inizio, fine: fine);
}

/// Vero se intorno al titolo ci sono parole che indicano un'altra testata:
/// prima del titolo ("Ultimate Spider-Man") o fra titolo e numero ("Tex
/// Willer 10"). Dopo il numero c'è di solito il titolo della storia.
bool _forseSerieAffine(
  String resto,
  _TitoloTrovato trovato,
  List<String> paroleTitolo,
) {
  bool estranea(String p) =>
      !_paroleNeutre.contains(p) &&
      !paroleTitolo.contains(p) &&
      !_nomiLingue.contains(p) &&
      !RegExp(r'^\d').hasMatch(p) &&
      !_numeroRomano.hasMatch(p);

  if (paroleDi(
    resto,
  ).any((p) => _paroleSerieAffine.contains(p) && !paroleTitolo.contains(p))) {
    return true;
  }
  if (paroleDi(resto.substring(0, trovato.fine)).any(estranea)) return true;

  final dopo = resto.substring(trovato.fine);
  final numero = RegExp(r'\d').firstMatch(dopo);
  // Senza un numero dopo il titolo non si sa dove finisca la testata.
  if (numero == null) return RegExp(r'^\s*z\b').hasMatch(dopo);
  return paroleDi(dopo.substring(0, numero.start)).any(estranea);
}

final _numeroRomano = RegExp(r'^[ivxlc]+$');

// --- Lingua -----------------------------------------------------------

/// Le sigle di due lettere valgono nel catalogo ma non in un titolo, dove
/// "it", "de" o "es" sono quasi sempre altro.
final Set<String> _nomiLingue = {
  for (final l in LinguaFumetto.values)
    for (final nome in l.nomi)
      if (nome.length > 2) nome,
};

Set<LinguaFumetto> _lingueDichiarate(String resto) {
  // Descrive il genere, non la lingua dell'albo.
  final parole = paroleDi(
    resto.replaceAll(RegExp(r'\b(?:manga|fumetto) giapponese\b'), ' '),
  ).where(_nomiLingue.contains).toSet();
  return {
    for (final l in LinguaFumetto.values)
      if (l.nomi.any(parole.contains)) l,
  };
}

// --- Numero -----------------------------------------------------------

MotivoCorrispondenza? _confrontaNumero(
  String? cercato,
  _Numeri numeri, {
  required bool lotto,
}) {
  if (cercato == null) {
    if (lotto || numeri.intervalli.isNotEmpty) {
      return MotivoCorrispondenza.lotto;
    }
    return numeri.citati.isEmpty ? null : MotivoCorrispondenza.numeroInatteso;
  }

  final numero = _canonico(cercato);
  final intero = int.tryParse(numero);
  final inIntervallo =
      intero != null &&
      numeri.intervalli.any((i) => i.$1 <= intero && intero <= i.$2);
  if (inIntervallo) return MotivoCorrispondenza.lotto;

  if (numeri.citati.contains(numero)) {
    if (lotto) return MotivoCorrispondenza.lotto;
    return numeri.citati.length > 1 || numeri.intervalli.isNotEmpty
        ? MotivoCorrispondenza.piuNumeri
        : null;
  }
  if (numeri.anni.contains(numero)) return MotivoCorrispondenza.forseAnno;
  return numeri.citati.isEmpty && numeri.intervalli.isEmpty
      ? MotivoCorrispondenza.numeroAssente
      : MotivoCorrispondenza.numeroDiverso;
}

String _canonico(String numero) =>
    numero.trim().toLowerCase().replaceFirst(RegExp(r'^0+(?=\d)'), '');

/// I numeri di un titolo che possono essere il numero dell'albo.
class _Numeri {
  const _Numeri(this.citati, this.intervalli, this.anni);

  factory _Numeri.leggi(String testo) {
    // "3.000" è tremila, "699.1" un numero decimale.
    var t = testo.replaceAllMapped(
      RegExp(r'\b(\d{1,2})\.(\d{3})\b'),
      (m) => '${m[1]}${m[2]}',
    );
    for (final rumore in _rumore) {
      t = t.replaceAll(rumore, ' | ');
    }

    final intervalli = <(int, int)>[];
    t = t.replaceAllMapped(_intervallo, (m) {
      final da = int.parse(m[1]!);
      final a = int.parse(m[2]!);
      if (da >= a) return m[0]!;
      if (!(_annoNudo(m[1]!) && _annoNudo(m[2]!))) intervalli.add((da, a));
      return ' | ';
    });

    final espliciti = <String>{};
    t = t.replaceAllMapped(_esplicito, (m) {
      espliciti.add(_canonico(m[1]!));
      return ' | ';
    });

    final volumi = <String>{};
    t = t.replaceAllMapped(_volume, (m) {
      volumi.add(_canonico(m[1]!));
      return ' | ';
    });

    final nudi = <String>{};
    final anni = <String>{};
    for (final m in _nudo.allMatches(t)) {
      (_annoNudo(m[1]!) ? anni : nudi).add(_canonico(m[1]!));
    }

    // "Vol. 20" è il numero di un manga, ma in "Vol. 1 #300" è la serie.
    final citati = {...espliciti, ...nudi};
    return _Numeri(
      citati.isEmpty && intervalli.isEmpty ? volumi : citati,
      intervalli,
      anni,
    );
  }

  final Set<String> citati;
  final List<(int, int)> intervalli;

  /// Numeri che sembrano un anno e non sono introdotti da "n." o "#".
  final Set<String> anni;

  static bool _annoNudo(String n) => RegExp(r'^(?:19|20)\d\d$').hasMatch(n);

  static final _intervallo = RegExp(
    r'(?<![\d.])(\d{1,4})\s*(?:[-/]|\b(?:a|al|to)\b)\s*'
    r'(?:n[.°r]*\s*|#\s*)?(\d{1,4})(?![\d.])',
  );
  static final _esplicito = RegExp(
    r'(?:\bn(?:um(?:ero)?|r|ro|o)?\s*[.°]*\s*|#\s*)(\d+(?:\.\d+)?)(?=[a-d]?\b)',
  );
  static final _volume = RegExp(
    r'\b(?:vol(?:ume)?|v|tom[oe])\s*\.?\s*(\d+)(?=\b)',
  );
  static final _nudo = RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)(?=[a-d]?\b)');

  static const _mesi =
      'gen(?:naio)?|feb(?:braio)?|mar(?:zo)?|apr(?:ile)?|mag(?:gio)?|'
      'giu(?:gno)?|lug(?:lio)?|ago(?:sto)?|set(?:tembre)?|ott(?:obre)?|'
      'nov(?:embre)?|dic(?:embre)?';

  /// Numeri che non sono mai quello dell'albo.
  static final _rumore = [
    // prezzi: "L.700", "lire 200", "350 lire", "€ 5", "4,90", "5 euro"
    RegExp(r'(?:\bl(?:it)?\s*\.\s*|\blire\s*|[£€$]\s*)\d+(?:[.,]\d+)?'),
    RegExp(r'\b\d+(?:[.,]\d+)?\s*(?:lire\b|euro\b|eur\b|[£€$])'),
    RegExp(r'\b\d+,\d{2}\b'),
    RegExp(r'\b\d+\s*%'),
    // annate e date
    RegExp(r'\banno\s+(?:[ivxlc]+|\d+)\b'),
    RegExp(r'\b\d{1,2}[/.-](?:\d{1,2}[/.-])?(?:19|20)\d\d\b'),
    RegExp('\\b\\d{1,2}\\s+(?:$_mesi)\\b'),
    // edizioni, voti, tirature, pagine, misure
    RegExp(
      r'\b\d+\s*(?:°|\^|a|o|st|nd|rd|th)\s*'
      r'(?:ed(?:izione|ition)?|print(?:ing)?|stampa|ristampa|serie|series)\b',
    ),
    RegExp(r'\b(?:cgc|cbcs|pgx|nm|vf|fn|vg|gd|mt)[\s/+-]*\d+(?:\.\d+)?\b'),
    RegExp(r'\b1:\d+\b'),
    RegExp(r'\b(?:pagg?|pp)\s*\.?\s*\d+\b|\b\d+\s*(?:pagine|pagg?|pages)\b'),
    RegExp(r'\b\d+(?:[.,]\d+)?\s*x\s*\d+(?:[.,]\d+)?\b(?:\s*cm)?'),
  ];
}
