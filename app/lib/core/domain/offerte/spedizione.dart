import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

/// Un modo di consegna proposto da un negozio.
typedef OpzioneConsegna = ({String nome, double costo});

/// Il costo di consegna più basso, `null` se ignoto. Shopify elenca fra le
/// spedizioni anche il ritiro in negozio, di solito a 0 €: preso alla
/// lettera farebbe sembrare quell'Offerta la più economica (§37.5).
double? spedizioneMinima(Iterable<OpzioneConsegna> opzioni) {
  double? minima;
  for (final (:nome, :costo) in opzioni) {
    if (_ritiro.hasMatch(normalizzaTesto(nome))) continue;
    if (minima == null || costo < minima) minima = costo;
  }
  return minima;
}

final _ritiro = RegExp(
  r'\b(?:ritir[oai]|pick[\s-]?up|in negozio|in[\s-]store|click (?:&|and|e) collect)\b',
);
