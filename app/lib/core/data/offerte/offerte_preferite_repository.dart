import 'package:drift/drift.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

/// Che cosa identifica un annuncio, in qualunque ricerca ricompaia.
typedef ChiaveAnnuncio = ({FonteOfferte fonte, String id});

/// Le Offerte preferite della Collezione (§37.7). Dell'annuncio conserva
/// solo fonte, id e link (ADR-0010).
class OffertePreferiteRepository {
  OffertePreferiteRepository(this._db);

  final AppDatabase _db;

  /// Gli annunci salvati, per riempire il cuore in ogni ricerca.
  Stream<Set<ChiaveAnnuncio>> watchAnnunciSalvati() {
    final t = _db.offertePreferiteTable;
    final query = _db.selectOnly(t)..addColumns([t.fonte, t.annuncioId]);
    return query
        .map(
          (r) => (
            fonte: r.readWithConverter<FonteOfferte, String>(t.fonte)!,
            id: r.read(t.annuncioId)!,
          ),
        )
        .watch()
        .map((chiavi) => chiavi.toSet());
  }

  /// Salva [valutato], trovato cercando [cercato]. Un annuncio già salvato
  /// resta legato al primo fumetto; uno scartato non si salva.
  Future<void> salva(FumettoCercato cercato, AnnuncioValutato valutato) {
    if (!valutato.eOfferta) {
      throw ArgumentError('Un annuncio scartato non si salva');
    }
    final AnnuncioValutato(:annuncio, :corrispondenza) = valutato;
    final dubbia = corrispondenza.esito == EsitoCorrispondenza.daVerificare;
    return _db.transaction(() async {
      // Edizione e Serie possono essere sparite a ricerca aperta.
      final edizione =
          await (_db.select(
                _db.edizioni,
              )..where((e) => e.id.equalsNullable(cercato.edizioneId)))
              .getSingleOrNull();
      final serie = await (_db.select(
        _db.serieTable,
      )..where((s) => s.id.equalsNullable(cercato.serieId))).getSingleOrNull();
      final t = _db.offertePreferiteTable;
      await _db
          .into(t)
          .insert(
            OffertePreferiteTableCompanion.insert(
              fonte: annuncio.fonte,
              annuncioId: annuncio.id,
              link: '${annuncio.link}',
              titoloCercato: cercato.titolo,
              numeroCercato: Value(cercato.numero),
              linguaCercata: Value(cercato.lingua),
              edizioneId: Value(edizione?.id),
              serieId: Value(serie?.id),
              motiviDaVerificare: Value(
                dubbia ? [for (final m in corrispondenza.motivi) m.name] : null,
              ),
              createdAt: DateTime.now(),
            ),
            onConflict: DoNothing(target: [t.fonte, t.annuncioId]),
          );
    });
  }

  Future<void> elimina(ChiaveAnnuncio annuncio) =>
      (_db.delete(_db.offertePreferiteTable)..where(
            (p) =>
                p.fonte.equalsValue(annuncio.fonte) &
                p.annuncioId.equals(annuncio.id),
          ))
          .go();
}
