import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/tassi_cambio.dart';

/// Un'Offerta con i suoi prezzi in euro, dove il cambio è noto.
class Offerta {
  Offerta._(this.valutato, TassiCambio? tassi)
    : prezzoEur = _inEuro(
        valutato.annuncio.prezzo,
        valutato.annuncio.valuta,
        tassi,
      ),
      spedizioneEur = _inEuro(
        valutato.annuncio.spedizione,
        valutato.annuncio.valutaSpedizione ?? valutato.annuncio.valuta,
        tassi,
      );

  final AnnuncioValutato valutato;

  Annuncio get annuncio => valutato.annuncio;
  Corrispondenza get corrispondenza => valutato.corrispondenza;

  /// `null` se manca il cambio: si mostra solo il prezzo originale.
  final double? prezzoEur;

  /// `null` se la spedizione è ignota o ne manca il cambio.
  final double? spedizioneEur;

  /// Spedizione inclusa. `null` se una delle due parti non è nota.
  double? get totaleEur => switch ((prezzoEur, spedizioneEur)) {
    (final prezzo?, final spedizione?) => prezzo + spedizione,
    _ => null,
  };

  /// Il prezzo in euro è una conversione: va mostrato con l'originale.
  bool get convertita => annuncio.valuta.toUpperCase() != 'EUR';

  /// `null` se la fonte non indica il paese.
  bool? get inUe => switch (annuncio.paese) {
    null => null,
    final paese => _paesiUe.contains(paese.toUpperCase()),
  };

  static double? _inEuro(double? importo, String valuta, TassiCambio? tassi) =>
      importo == null
      ? null
      : (tassi ?? const TassiCambio({})).inEuro(importo, valuta);
}

/// I tre filtri di §37.5, spenti all'inizio.
class FiltriOfferte {
  const FiltriOfferte({
    this.soloUe = false,
    this.soloSpedizioneNota = false,
    this.stato,
  });

  final bool soloUe;
  final bool soloSpedizioneNota;

  /// `null`: nuovo e usato.
  final StatoArticolo? stato;

  /// Ciò che la fonte non dichiara non supera il filtro.
  bool ammette(Offerta offerta) =>
      (!soloUe || (offerta.inUe ?? false)) &&
      (!soloSpedizioneNota || offerta.annuncio.spedizione != null) &&
      (stato == null || offerta.annuncio.statoArticolo == stato);
}

/// Il riquadro di una fonte (§37.5). Le fonti non si mescolano mai: la
/// licenza eBay vieta di combinare i suoi annunci con altri, quindi non
/// esiste una migliore complessiva.
class RisultatiFonte {
  const RisultatiFonte._({
    required this.fonte,
    required this.migliore,
    required this.offerte,
    required this.daVerificare,
    required this.scartati,
    required this.nascoste,
  });

  factory RisultatiFonte.componi({
    required FonteOfferte fonte,
    required Iterable<AnnuncioValutato> annunci,
    TassiCambio? tassi,
    FiltriOfferte filtri = const FiltriOfferte(),
  }) {
    final corrispondenti = <Offerta>[];
    final daVerificare = <Offerta>[];
    final scartati = <AnnuncioValutato>[];
    var nascoste = 0;

    for (final valutato in annunci) {
      if (!valutato.eOfferta) {
        scartati.add(valutato);
        continue;
      }
      final offerta = Offerta._(valutato, tassi);
      if (!filtri.ammette(offerta)) {
        nascoste++;
      } else if (valutato.corrispondenza.esito ==
          EsitoCorrispondenza.corrispondente) {
        corrispondenti.add(offerta);
      } else {
        daVerificare.add(offerta);
      }
    }

    final ordinate = _ordina(corrispondenti);
    return RisultatiFonte._(
      fonte: fonte,
      migliore: _migliore(fonte, ordinate),
      offerte: ordinate,
      daVerificare: _ordina(daVerificare),
      scartati: scartati,
      nascoste: nascoste,
    );
  }

  final FonteOfferte fonte;

  /// La corrispondente con il totale più basso. `null` se nessuna ha un
  /// totale noto. Su eBay può non essere la prima di [offerte]: una più
  /// economica da fuori UE resta in classifica, ma con possibili dazi e IVA.
  final Offerta? migliore;

  /// Le corrispondenti in ordine, [migliore] compresa.
  final List<Offerta> offerte;
  final List<Offerta> daVerificare;
  final List<AnnuncioValutato> scartati;

  /// Quante Offerte sono escluse dai filtri.
  final int nascoste;

  /// Shopify non indica il paese e non può dare la precedenza alla UE.
  static Offerta? _migliore(FonteOfferte fonte, List<Offerta> ordinate) {
    final conTotale = ordinate.where((o) => o.totaleEur != null);
    final candidate = fonte == FonteOfferte.ebay
        ? conTotale.where((o) => o.inUe ?? false).followedBy(conTotale)
        : conTotale;
    return candidate.firstOrNull;
  }

  /// Prima i totali noti, poi le spedizioni ignote, infine le valute senza
  /// cambio. A parità resta l'ordine della fonte.
  static List<Offerta> _ordina(List<Offerta> offerte) {
    final conPosizione = offerte.indexed.toList()
      ..sort((a, b) {
        final (posizioneA, offertaA) = a;
        final (posizioneB, offertaB) = b;
        final (gruppoA, importoA) = _chiave(offertaA);
        final (gruppoB, importoB) = _chiave(offertaB);
        if (gruppoA != gruppoB) return gruppoA - gruppoB;
        final perImporto = importoA.compareTo(importoB);
        return perImporto != 0 ? perImporto : posizioneA - posizioneB;
      });
    return [for (final (_, offerta) in conPosizione) offerta];
  }

  static (int, double) _chiave(Offerta offerta) =>
      switch ((offerta.totaleEur, offerta.prezzoEur)) {
        (final totale?, _) => (0, totale),
        (null, final prezzo?) => (1, prezzo),
        // Importi in valute diverse non si confrontano.
        (null, null) => (2, 0),
      };
}

const _paesiUe = {
  'AT', 'BE', 'BG', 'CY', 'CZ', 'DE', 'DK', 'EE', 'ES', //
  'FI', 'FR', 'GR', 'HR', 'HU', 'IE', 'IT', 'LT', 'LU', //
  'LV', 'MT', 'NL', 'PL', 'PT', 'RO', 'SE', 'SI', 'SK', //
};
