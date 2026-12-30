import 'package:drift/drift.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/domain/copia.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/in_collezione.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';

/// Che cosa identifica un annuncio, in qualunque ricerca ricompaia.
typedef ChiaveAnnuncio = ({FonteOfferte fonte, String id});

/// Un'Offerta preferita con il nome attuale della sua Serie, finché il
/// collegamento esiste.
typedef PreferitaInElenco = ({OffertaPreferitaData dati, String titolo});

typedef ConteggioPreferite = ({int salvate, int scadute});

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

  Stream<ConteggioPreferite> watchConteggio() {
    final t = _db.offertePreferiteTable;
    final salvate = t.id.count();
    final scadute = t.scadutaIl.count();
    return (_db.selectOnly(t)..addColumns([salvate, scadute]))
        .map((r) => (salvate: r.read(salvate)!, scadute: r.read(scadute)!))
        .watchSingle();
  }

  /// Le Edizioni in collezione, per sapere quali preferite ci sono entrate.
  Stream<List<EdizionePosseduta>> watchPossedute() {
    final (copie, edizioni, opere, serie) = (
      _db.copie,
      _db.edizioni,
      _db.opere,
      _db.serieTable,
    );
    final ultimaCopia = copie.createdAt.max();
    final query =
        _db.select(edizioni).join([
            innerJoin(
              copie,
              copie.edizioneId.equalsExp(edizioni.id),
              useColumns: false,
            ),
            innerJoin(opere, opere.id.equalsExp(edizioni.operaId)),
            leftOuterJoin(serie, serie.id.equalsExp(edizioni.serieId)),
          ])
          ..addColumns([ultimaCopia])
          ..where(
            copie.status.isInValues([
              StatoCopia.posseduta,
              StatoCopia.prestata,
            ]),
          )
          ..groupBy([edizioni.id]);
    return query.map((r) {
      final edizione = r.readTable(edizioni);
      return EdizionePosseduta(
        id: edizione.id,
        titolo: r.readTable(opere).title,
        ultimaCopia: r.read(ultimaCopia)!,
        serieId: edizione.serieId,
        serie: r.readTableOrNull(serie)?.name,
        numero: edizione.issueNumber,
        etichettaNumero: edizione.issueNumberLabel,
        volume: edizione.volume,
        lingua: edizione.language,
      );
    }).watch();
  }

  /// Per titolo, poi per fonte e per numero, senza numero in testa.
  Stream<List<PreferitaInElenco>> watchElenco() {
    final t = _db.offertePreferiteTable;
    final query = _db.select(t).join([
      leftOuterJoin(_db.serieTable, _db.serieTable.id.equalsExp(t.serieId)),
    ]);
    return query
        .map((r) {
          final dati = r.readTable(t);
          return (
            dati: dati,
            titolo:
                r.readTableOrNull(_db.serieTable)?.name ?? dati.titoloCercato,
          );
        })
        .watch()
        .map((righe) => righe..sort(_confronta));
  }

  static int _confronta(PreferitaInElenco a, PreferitaInElenco b) {
    double numero(PreferitaInElenco p) => switch (p.dati.numeroCercato) {
      null => -1,
      final n => double.tryParse(n) ?? double.infinity,
    };
    final passi = [
      normalizzaTesto(a.titolo).compareTo(normalizzaTesto(b.titolo)),
      a.dati.fonte.index - b.dati.fonte.index,
      numero(a).compareTo(numero(b)),
      (a.dati.numeroCercato ?? '').compareTo(b.dati.numeroCercato ?? ''),
      a.dati.createdAt.compareTo(b.dati.createdAt),
    ];
    return passi.firstWhere((p) => p != 0, orElse: () => 0);
  }

  /// Registra quando l'annuncio è stato visto finito; `null` se è ricomparso.
  Future<void> impostaScaduta(ChiaveAnnuncio annuncio, DateTime? quando) =>
      (_db.update(_db.offertePreferiteTable)..where((p) => _e(p, annuncio)))
          .write(OffertePreferiteTableCompanion(scadutaIl: Value(quando)));

  /// Annulla un'eliminazione. L'id è nuovo: il vecchio, per la
  /// Sincronizzazione, è eliminato per sempre.
  Future<void> ripristina(OffertaPreferitaData preferita) {
    final t = _db.offertePreferiteTable;
    return _db
        .into(t)
        .insert(
          preferita.toCompanion(true).copyWith(id: const Value.absent()),
          onConflict: DoNothing(target: [t.fonte, t.annuncioId]),
        );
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

  Future<void> elimina(ChiaveAnnuncio annuncio) => (_db.delete(
    _db.offertePreferiteTable,
  )..where((p) => _e(p, annuncio))).go();

  /// Quando una fonte si chiude (§37.8). Restituisce quante ne ha eliminate.
  Future<int> eliminaFonte(FonteOfferte fonte) => (_db.delete(
    _db.offertePreferiteTable,
  )..where((p) => p.fonte.equalsValue(fonte))).go();

  static Expression<bool> _e(
    $OffertePreferiteTableTable p,
    ChiaveAnnuncio annuncio,
  ) => p.fonte.equalsValue(annuncio.fonte) & p.annuncioId.equals(annuncio.id);
}
