import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

/// Quanto si aspetta una fonte prima di considerarla guasta (§37.6).
const timeoutFonteOfferte = Duration(seconds: 15);

/// Una Fonte di Offerte (§37.1). Ogni fonte si interroga da sola: il guasto
/// di una non deve toccare le altre.
abstract interface class FonteOfferteClient {
  FonteOfferte get fonte;

  /// Gli annunci trovati, nell'ordine della fonte e non ancora valutati.
  /// Solleva [FonteOfferteException] se la fonte non risponde come atteso.
  Future<List<Annuncio>> cerca(FumettoCercato cercato);
}

class FonteOfferteException implements Exception {
  const FonteOfferteException(this.fonte, this.messaggio);

  final FonteOfferte fonte;

  /// Causa tecnica, per i log: non contiene mai il testo cercato (§37.8).
  final String messaggio;

  @override
  String toString() => 'FonteOfferteException(${fonte.name}): $messaggio';
}
