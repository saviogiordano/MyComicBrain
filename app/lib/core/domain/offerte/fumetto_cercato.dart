import 'package:flutter/foundation.dart';
import 'package:mycomicbrain/core/data/numero_pulito.dart';
import 'package:mycomicbrain/core/domain/edizione_dettaglio.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

/// Le lingue che le regole di corrispondenza sanno riconoscere nel titolo
/// di un annuncio (§37.4).
enum LinguaFumetto {
  italiano(['italiano', 'italiana', 'italian', 'ita', 'it']),
  inglese(['inglese', 'english', 'eng', 'en', 'americano', 'americana', 'usa']),
  // "Tome 20" si scrive solo sulle edizioni francesi: in italiano è "tomo".
  francese([
    'francese',
    'french',
    'francais',
    'francaise',
    'tome',
    'fra',
    'fr',
  ]),
  tedesco(['tedesco', 'tedesca', 'german', 'deutsch', 'deutsche', 'de']),
  spagnolo(['spagnolo', 'spagnola', 'spanish', 'espanol', 'castellano', 'es']),
  portoghese(['portoghese', 'portuguese', 'portugues', 'pt']),
  giapponese(['giapponese', 'japanese', 'jap', 'jpn', 'ja', 'jp']),
  turco(['turco', 'turca', 'turkish', 'turkce', 'tr']);

  const LinguaFumetto(this.nomi);

  final List<String> nomi;

  String get etichetta => '${name[0].toUpperCase()}${name.substring(1)}';

  /// `Edizioni.language` è testo libero ("italiano", "Italian", "it"):
  /// `null` se manca o non si riconosce, e allora non si filtra per lingua.
  static LinguaFumetto? daTesto(String? testo) {
    if (testo == null) return null;
    final parole = paroleDi(normalizzaTesto(testo));
    for (final lingua in values) {
      if (parole.any(lingua.nomi.contains)) return lingua;
    }
    return null;
  }

  /// La lingua più frequente fra le Edizioni di una Serie, usata per un
  /// Numero mancante (§37.3). A parità vince la prima incontrata.
  static LinguaFumetto? piuFrequente(Iterable<String?> lingueEdizioni) {
    final conteggi = <LinguaFumetto, int>{};
    for (final testo in lingueEdizioni) {
      final lingua = daTesto(testo);
      if (lingua != null) conteggi[lingua] = (conteggi[lingua] ?? 0) + 1;
    }
    LinguaFumetto? migliore;
    for (final MapEntry(:key, :value) in conteggi.entries) {
      if (migliore == null || value > conteggi[migliore]!) migliore = key;
    }
    return migliore;
  }
}

/// Il tipo di stampa, ridotto a ciò che conta per la corrispondenza (§37.4).
enum TipoStampa {
  originale,
  variant,
  ristampa;

  /// Vale sia per il testo libero di `Edizioni.printingType` ("prima
  /// ristampa italiana", "Direct Edition") sia per il titolo di un annuncio.
  static TipoStampa daTesto(String? testo) {
    if (testo == null) return originale;
    final t = normalizzaTesto(
      testo,
    ).replaceAll(RegExp(r'\b(?:no|non|not a)\s+(?:ristampa|reprint)\b'), ' ');
    if (_ristampa.hasMatch(t)) return ristampa;
    if (_variant.hasMatch(t)) return variant;
    return originale;
  }

  static final _ristampa = RegExp(
    r'\b(?:ristamp[ae]|reprint|fac[\s-]?simile|replica|anastatic[ao]|'
    r'(?:2nd|3rd|second|third) print(?:ing)?|(?:seconda|terza) stampa)\b',
  );
  static final _variant = RegExp(r'\b(?:variant[ei]?|virgin|1:\d+)\b');
}

/// Il fumetto di cui si cercano Offerte, da qualunque ingresso (§37.2).
@immutable
class FumettoCercato {
  const FumettoCercato({
    required this.titolo,
    this.numero,
    this.lingua,
    this.tipoStampa = TipoStampa.originale,
    this.isbn,
    this.edizioneId,
    this.serieId,
  });

  /// Dalla Scheda: Serie + numero, oppure il titolo se l'Edizione non è in
  /// una Serie.
  factory FumettoCercato.daEdizione(EdizioneDettaglio edizione) {
    final etichetta = EtichettaNumero.leggi(edizione.issueNumberLabel);
    final base = edizione.serieName ?? edizione.titolo;
    final numero = etichetta.numero ?? edizione.issueNumber?.toString();
    final dichiarato = TipoStampa.daTesto(edizione.printingType);
    return FumettoCercato(
      titolo: [base, ...etichetta.parole].join(' '),
      numero: numero,
      lingua: LinguaFumetto.daTesto(edizione.language),
      tipoStampa: dichiarato == TipoStampa.originale
          ? etichetta.tipoStampa
          : dichiarato,
      isbn: numero == null ? _isbn(edizione.ean) : null,
      edizioneId: edizione.edizioneId,
      serieId: edizione.serieId,
    );
  }

  /// Da un Numero mancante di una Serie.
  factory FumettoCercato.daNumeroMancante({
    required String serieId,
    required String nomeSerie,
    required int numero,
    required Iterable<String?> lingueEdizioni,
  }) => FumettoCercato(
    titolo: nomeSerie,
    numero: '$numero',
    lingua: LinguaFumetto.piuFrequente(lingueEdizioni),
    serieId: serieId,
  );

  /// Dalla ricerca a mano. [lingua] `null` è "Qualsiasi".
  factory FumettoCercato.aMano({
    required String titolo,
    String? numero,
    LinguaFumetto? lingua,
  }) => FumettoCercato(
    titolo: titolo.trim(),
    numero: numeroPulito(numero),
    lingua: lingua,
  );

  final String titolo;

  /// Come etichetta, non come intero: "699.1" non è "699".
  final String? numero;
  final LinguaFumetto? lingua;
  final TipoStampa tipoStampa;

  /// Valorizzato solo per un'Edizione senza numero con un codice 978/979:
  /// su eBay si cerca anche così. I codici degli albi da edicola indicano
  /// la testata, non il singolo albo.
  final String? isbn;
  final String? edizioneId;
  final String? serieId;

  String get testoEbay => [titolo, ?numero].join(' ');

  /// Il catalogo Shopify non ha una categoria fumetti: senza una parola in
  /// più "Tex 700" restituisce scarpe in Gore-Tex.
  String get testoShopify => [
    testoEbay,
    switch (lingua) {
      LinguaFumetto.italiano => 'fumetto italiano',
      LinguaFumetto.inglese => 'comic',
      _ => 'fumetto',
    },
  ].join(' ');

  /// "Modifica ricerca": vale solo per quella ricerca. Se cambia il fumetto
  /// si perde ciò che si sapeva dell'Edizione di partenza.
  FumettoCercato modificato({
    required String titolo,
    String? numero,
    LinguaFumetto? lingua,
  }) {
    final nuovo = FumettoCercato.aMano(
      titolo: titolo,
      numero: numero,
      lingua: lingua,
    );
    if (nuovo.testoEbay != testoEbay) return nuovo;
    return FumettoCercato(
      titolo: this.titolo,
      numero: this.numero,
      lingua: lingua,
      tipoStampa: tipoStampa,
      isbn: isbn,
      edizioneId: edizioneId,
      serieId: serieId,
    );
  }

  Object get _chiave =>
      (titolo, numero, lingua, tipoStampa, isbn, edizioneId, serieId);

  @override
  bool operator ==(Object other) =>
      other is FumettoCercato && other._chiave == _chiave;

  @override
  int get hashCode => _chiave.hashCode;

  static String? _isbn(String? ean) {
    final cifre = ean?.replaceAll(RegExp(r'[\s-]'), '');
    return cifre != null && RegExp(r'^97[89]\d{10}$').hasMatch(cifre)
        ? cifre
        : null;
  }
}

/// `Edizioni.issueNumberLabel` scomposta: "42 Variant" è il 42 in versione
/// variant, "Annual 1" è il numero 1 di un'altra testata.
class EtichettaNumero {
  const EtichettaNumero(this.numero, this.parole, this.tipoStampa);

  factory EtichettaNumero.leggi(String? etichetta) {
    final pulita = numeroPulito(etichetta);
    if (pulita == null) {
      return const EtichettaNumero(null, [], TipoStampa.originale);
    }
    final numero = RegExp(r'\d+(?:\.\d+)?').firstMatch(pulita)?[0];
    final tipo = TipoStampa.daTesto(pulita);
    return EtichettaNumero(numero, [
      if (tipo == TipoStampa.originale)
        for (final m in RegExp(r'\p{L}{2,}', unicode: true).allMatches(pulita))
          m[0]!,
    ], tipo);
  }

  final String? numero;
  final List<String> parole;
  final TipoStampa tipoStampa;
}
