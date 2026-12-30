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

  /// Rilegge gli annunci con questi id, quanti che siano (§37.7). Chi manca
  /// dal risultato non si è potuto verificare: non vuol dire che sia finito.
  /// Solleva [FonteOfferteException] come [cerca].
  Future<Map<String, AnnuncioRiletto>> rileggi(List<String> ids);
}

/// Ciò che una fonte dice oggi di un annuncio già noto.
sealed class AnnuncioRiletto {
  const AnnuncioRiletto();
}

class AnnuncioTrovato extends AnnuncioRiletto {
  const AnnuncioTrovato(this.annuncio, {required this.disponibile});

  final Annuncio annuncio;

  /// `false`: esaurito, ma può tornare.
  final bool disponibile;
}

class AnnuncioFinito extends AnnuncioRiletto {
  const AnnuncioFinito();
}

/// La fonte non si può più usare: le sue Offerte preferite vanno eliminate
/// (§37.8). Una fonte spenta per un po' è un guasto come gli altri.
class FonteChiusaException extends FonteOfferteException {
  const FonteChiusaException(FonteOfferte fonte) : super(fonte, 'chiusa');
}

class FonteOfferteException implements Exception {
  const FonteOfferteException(
    this.fonte,
    this.messaggio, {
    this.riprendeAlle,
    this.attesa,
  });

  final FonteOfferte fonte;

  /// Causa tecnica, per i log: non contiene mai il testo cercato (§37.8).
  final String messaggio;

  /// Valorizzata solo se la quota giornaliera è esaurita: quando torna.
  final DateTime? riprendeAlle;

  /// Quanto la fonte chiede di aspettare prima di riprovare, se lo dice.
  final Duration? attesa;

  @override
  String toString() => 'FonteOfferteException(${fonte.name}): $messaggio';
}
