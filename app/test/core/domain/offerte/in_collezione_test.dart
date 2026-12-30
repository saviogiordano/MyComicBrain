import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/in_collezione.dart';

final _salvata = DateTime(2026, 12, 10);
final _dopo = DateTime(2026, 12, 20);

OffertaPreferitaData _preferita(
  String titolo, {
  String? numero,
  LinguaFumetto? lingua,
  String? edizioneId,
  String? serieId,
}) => OffertaPreferitaData(
  id: 'p',
  fonte: FonteOfferte.ebay,
  annuncioId: '1',
  link: 'https://ebay.example/1',
  titoloCercato: titolo,
  numeroCercato: numero,
  linguaCercata: lingua,
  edizioneId: edizioneId,
  serieId: serieId,
  createdAt: _salvata,
);

EdizionePosseduta _edizione({
  String id = 'e',
  String titolo = 'La mano rossa',
  String? serie = 'Tex',
  String? serieId = 's',
  int? numero,
  String? etichetta,
  String? volume,
  String? lingua,
  DateTime? copia,
}) => EdizionePosseduta(
  id: id,
  titolo: titolo,
  serie: serie,
  serieId: serie == null ? null : serieId,
  numero: numero,
  etichettaNumero: etichetta,
  volume: volume,
  lingua: lingua,
  ultimaCopia: copia ?? _dopo,
);

void main() {
  void atteso(
    bool esito,
    OffertaPreferitaData preferita,
    EdizionePosseduta edizione,
  ) => expect(oraInCollezione(preferita, [edizione]), esito);

  test('conta solo una Copia aggiunta dopo il salvataggio', () {
    final p = _preferita('Tex', numero: '1');
    atteso(true, p, _edizione(numero: 1));
    atteso(false, p, _edizione(numero: 1, copia: _salvata));
    atteso(false, p, _edizione(numero: 1, copia: DateTime(2026, 12)));
    expect(oraInCollezione(p, []), isFalse);
  });

  test('collegata a un’Edizione: solo quella', () {
    final p = _preferita('Tex', numero: '1', edizioneId: 'e', serieId: 's');
    atteso(true, p, _edizione(numero: 1));
    atteso(false, p, _edizione(id: 'variant', numero: 1));
    // Il collegamento basta, anche se i dati sono stati corretti.
    atteso(true, p, _edizione(numero: 2, serie: 'Zagor', serieId: 'z'));
  });

  group('con numero: stessa Serie o titolo, numero e lingua', () {
    test('variant e ristampe contano; altri numeri no', () {
      for (final p in [
        _preferita('Tex', numero: '42', serieId: 's'),
        _preferita('tex', numero: '042'),
      ]) {
        atteso(true, p, _edizione(numero: 42));
        atteso(true, p, _edizione(etichetta: '42 Variant', volume: 'Vol. 1'));
        atteso(true, p, _edizione(etichetta: '#42 1:25 variant'));
        atteso(false, p, _edizione(numero: 43));
        atteso(false, p, _edizione(numero: 42, etichetta: '42.1'));
        atteso(false, p, _edizione());
      }
    });

    test('la Serie collegata vale anche rinominata, un’altra omonima no', () {
      final p = _preferita('Tex Willer', numero: '1', serieId: 's');
      atteso(true, p, _edizione(serie: 'Il giovane Tex', numero: 1));
      atteso(false, p, _edizione(serie: 'Tex Willer', serieId: 'x', numero: 1));
    });

    test('a mano: il titolo intero, non una serie affine', () {
      final p = _preferita('Spiderman', numero: '1');
      atteso(true, p, _edizione(serie: 'Spider-Man', numero: 1));
      atteso(false, p, _edizione(serie: 'Ultimate Spider-Man', numero: 1));
      atteso(
        true,
        p,
        _edizione(titolo: 'Spider-Man', serie: null, numero: 1),
      );
    });

    test('uno speciale non è il numero normale', () {
      for (final serieId in ['s', null]) {
        final annual = _preferita('Tex Annual', numero: '1', serieId: serieId);
        atteso(true, annual, _edizione(etichetta: 'Annual 1'));
        atteso(false, annual, _edizione(numero: 1));
        final normale = _preferita('Tex', numero: '1', serieId: serieId);
        atteso(false, normale, _edizione(etichetta: 'Annual 1'));
      }
    });

    test('la lingua conta solo se era indicata', () {
      final p = _preferita(
        'Tex',
        numero: '1',
        lingua: LinguaFumetto.italiano,
      );
      atteso(true, p, _edizione(numero: 1, lingua: 'it'));
      atteso(false, p, _edizione(numero: 1, lingua: 'English'));
      atteso(false, p, _edizione(numero: 1));
      atteso(
        true,
        _preferita('Tex', numero: '1'),
        _edizione(numero: 1, lingua: 'English'),
      );
    });

    test('numero incerto: nessuna etichetta', () {
      final p = _preferita('Tex', numero: '12');
      atteso(false, p, _edizione(etichetta: '12/13'));
      atteso(false, p, _edizione(volume: 'Vol. 12'));
    });
  });

  group('senza numero: l’intero titolo e la lingua', () {
    test('il titolo, non una sua parte né il solo nome della Serie', () {
      final p = _preferita('Batman: Year One');
      atteso(true, p, _edizione(titolo: 'Batman - Year One', serie: 'Batman'));
      atteso(
        false,
        _preferita('Batman'),
        _edizione(
          titolo: 'Batman: Year One',
          serie: 'Batman',
        ),
      );
    });

    test('un albo o un volume numerato è un caso dubbio', () {
      final p = _preferita('Tex');
      atteso(false, p, _edizione(titolo: 'Tex', numero: 1));
      atteso(false, p, _edizione(titolo: 'Tex', volume: 'Vol. 3'));
      atteso(true, p, _edizione(titolo: 'Tex', serie: null));
    });

    test('la lingua, se era indicata', () {
      final p = _preferita('Maus', lingua: LinguaFumetto.italiano);
      atteso(true, p, _edizione(titolo: 'Maus', serie: null, lingua: 'ita'));
      atteso(false, p, _edizione(titolo: 'Maus', serie: null, lingua: 'en'));
    });

    test('titoli senza lettere latine non sono tutti uguali', () {
      final p = _preferita('寄生獣');
      atteso(true, p, _edizione(titolo: '寄生獣', serie: null));
      atteso(false, p, _edizione(titolo: '火の鳥', serie: null));
    });
  });
}
