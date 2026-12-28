import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';

/// Le Fonti di Offerte (§37.1), nell'ordine in cui si mostrano.
enum FonteOfferte {
  ebay('eBay'),
  shopify('Shopify');

  const FonteOfferte(this.nome);

  final String nome;
}

/// Nuovo o usato, per il filtro di §37.5.
enum StatoArticolo { nuovo, usato }

/// Un annuncio come lo restituisce una fonte. Vive solo in memoria: i
/// termini delle fonti vietano di conservarne il contenuto (ADR-0010).
class Annuncio {
  const Annuncio({
    required this.fonte,
    required this.id,
    required this.link,
    required this.titolo,
    required this.prezzo,
    required this.valuta,
    this.spedizione,
    this.valutaSpedizione,
    this.immagine,
    this.venditore,
    this.paese,
    this.condizione,
    this.statoArticolo,
  });

  final FonteOfferte fonte;
  final String id;
  final Uri link;
  final String titolo;
  final double prezzo;

  /// Codice ISO 4217, come [valutaSpedizione].
  final String valuta;

  /// `null` se ignota: è diverso da zero, che è una spedizione gratuita.
  final double? spedizione;
  final String? valutaSpedizione;
  final Uri? immagine;
  final String? venditore;

  /// Codice ISO 3166-1 alpha-2, `null` se la fonte non lo indica.
  final String? paese;

  /// La condizione com'è scritta nell'annuncio, solo da mostrare.
  final String? condizione;

  /// `null` se la fonte non lo indica.
  final StatoArticolo? statoArticolo;

  /// Lo identifica in qualunque ricerca ricompaia.
  ({FonteOfferte fonte, String id}) get chiave => (fonte: fonte, id: id);
}

/// Un [Annuncio] con il suo esito. È un'Offerta (`CONTEXT.md`) solo se non è
/// scartato.
class AnnuncioValutato {
  const AnnuncioValutato(this.annuncio, this.corrispondenza);

  final Annuncio annuncio;
  final Corrispondenza corrispondenza;

  bool get eOfferta => corrispondenza.esito != EsitoCorrispondenza.scartato;
}
