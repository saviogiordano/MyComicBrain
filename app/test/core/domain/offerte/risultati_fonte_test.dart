import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/core/domain/offerte/spedizione.dart';
import 'package:mycomicbrain/core/domain/offerte/tassi_cambio.dart';

AnnuncioValutato _a(
  String id,
  double prezzo, {
  double? sped,
  String valuta = 'EUR',
  String? valutaSped,
  String? paese = 'IT',
  StatoArticolo? stato,
  EsitoCorrispondenza esito = EsitoCorrispondenza.corrispondente,
  FonteOfferte fonte = FonteOfferte.ebay,
}) => AnnuncioValutato(
  Annuncio(
    fonte: fonte,
    id: id,
    link: Uri.parse('https://example.com/$id'),
    titolo: id,
    prezzo: prezzo,
    valuta: valuta,
    spedizione: sped,
    valutaSpedizione: valutaSped,
    paese: paese,
    statoArticolo: stato,
  ),
  Corrispondenza(esito: esito),
);

RisultatiFonte _componi(
  List<AnnuncioValutato> annunci, {
  FonteOfferte fonte = FonteOfferte.ebay,
  TassiCambio? tassi,
  FiltriOfferte filtri = const FiltriOfferte(),
}) => RisultatiFonte.componi(
  fonte: fonte,
  annunci: annunci,
  tassi: tassi,
  filtri: filtri,
);

List<String> _id(List<Offerta> offerte) => [
  for (final o in offerte) o.annuncio.id,
];

void main() {
  group('Ordine', () {
    test('per totale con spedizione, non per prezzo', () {
      final r = _componi([_a('a', 4, sped: 40), _a('b', 10, sped: 5)]);
      expect(_id(r.offerte), ['b', 'a']);
      expect(r.migliore!.annuncio.id, 'b');
      expect(r.migliore!.totaleEur, 15);
    });

    test('spedizione ignota dopo i totali noti, poi per prezzo', () {
      final r = _componi([_a('x', 3), _a('y', 1), _a('z', 50, sped: 5)]);
      expect(_id(r.offerte), ['z', 'y', 'x']);
      expect(r.migliore!.annuncio.id, 'z');
    });

    test('spedizione gratuita è nota', () {
      final r = _componi([_a('a', 5, sped: 1), _a('b', 5.5, sped: 0)]);
      expect(_id(r.offerte), ['b', 'a']);
    });

    test('senza totali noti nessuna migliore', () {
      final r = _componi([_a('a', 3), _a('b', 2)]);
      expect(r.migliore, isNull);
      expect(_id(r.offerte), ['b', 'a']);
    });

    test('a parità resta l’ordine della fonte', () {
      final r = _componi([for (var i = 0; i < 40; i++) _a('$i', 5, sped: 0)]);
      expect(_id(r.offerte), [for (var i = 0; i < 40; i++) '$i']);
    });
  });

  group('Gruppi', () {
    test('da verificare e scartati non sono mai la migliore', () {
      final r = _componi([
        _a('dubbia', 1, sped: 0, esito: EsitoCorrispondenza.daVerificare),
        _a('scartata', 1, sped: 0, esito: EsitoCorrispondenza.scartato),
        _a('buona', 9, sped: 0),
      ]);
      expect(r.migliore!.annuncio.id, 'buona');
      expect(_id(r.offerte), ['buona']);
      expect(_id(r.daVerificare), ['dubbia']);
      expect(r.scartati.single.annuncio.id, 'scartata');
    });

    test('nessun annuncio', () {
      final r = _componi([]);
      expect(r.migliore, isNull);
      expect(r.offerte, isEmpty);
    });
  });

  group('La migliore su eBay', () {
    test('è la più economica fra quelle UE, ma l’ordine non cambia', () {
      final r = _componi([
        _a('usa', 5, sped: 0, paese: 'US'),
        _a('de', 12, sped: 0, paese: 'DE'),
        _a('it', 9, sped: 0),
      ]);
      expect(r.migliore!.annuncio.id, 'it');
      expect(_id(r.offerte), ['usa', 'it', 'de']);
    });

    test('senza Offerte UE è la più economica in assoluto', () {
      final r = _componi([
        _a('uk', 8, sped: 0, paese: 'GB'),
        _a('usa', 5, sped: 0, paese: 'US'),
      ]);
      expect(r.migliore!.annuncio.id, 'usa');
      expect(r.migliore!.inUe, isFalse);
    });

    test('un’Offerta UE senza totale noto non prende il posto', () {
      final r = _componi([_a('it', 2), _a('usa', 5, sped: 0, paese: 'US')]);
      expect(r.migliore!.annuncio.id, 'usa');
    });
  });

  test('su Shopify, senza paese, vale il totale più basso', () {
    final r = _componi([
      _a('a', 9, sped: 0, paese: null, fonte: FonteOfferte.shopify),
      _a('b', 5, sped: 0, paese: null, fonte: FonteOfferte.shopify),
    ], fonte: FonteOfferte.shopify);
    expect(r.migliore!.annuncio.id, 'b');
    expect(r.migliore!.inUe, isNull);
  });

  group('Valute', () {
    const tassi = TassiCambio({'USD': 2, 'GBP': 0.5});

    test('si ordina sul convertito e l’originale resta', () {
      final r = _componi([
        _a('eur', 8, sped: 0),
        _a('usd', 12, sped: 2, valuta: 'USD'),
      ], tassi: tassi);
      expect(_id(r.offerte), ['usd', 'eur']);
      final usd = r.offerte.first;
      expect((usd.prezzoEur, usd.totaleEur, usd.convertita), (6, 7, true));
      expect((usd.annuncio.prezzo, usd.annuncio.valuta), (12, 'USD'));
      expect(r.offerte.last.convertita, isFalse);
    });

    test('la spedizione può avere un’altra valuta', () {
      final r = _componi([
        _a('a', 10, sped: 1, valutaSped: 'GBP'),
      ], tassi: tassi);
      expect(r.offerte.single.totaleEur, 12);
    });

    test('senza cambio va in fondo e non è la migliore', () {
      final r = _componi([
        _a('inr', 1, sped: 0, valuta: 'INR'),
        _a('ignota', 90),
        _a('eur', 50, sped: 0),
      ], tassi: tassi);
      expect(_id(r.offerte), ['eur', 'ignota', 'inr']);
      expect(r.offerte.last.prezzoEur, isNull);
    });

    test('senza tassi l’euro funziona comunque', () {
      final r = _componi([
        _a('usd', 1, sped: 0, valuta: 'USD'),
        _a('eur', 50, sped: 0),
      ]);
      expect(_id(r.offerte), ['eur', 'usd']);
      expect(r.migliore!.annuncio.id, 'eur');
    });
  });

  group('Filtri', () {
    final annunci = [
      _a('usa', 5, sped: 0, paese: 'US', stato: StatoArticolo.nuovo),
      _a('ignoto', 6, sped: 0, paese: null),
      _a('it', 9, paese: 'it', stato: StatoArticolo.usato),
      _a(
        'dubbia',
        1,
        sped: 0,
        paese: 'US',
        esito: EsitoCorrispondenza.daVerificare,
      ),
      _a('no', 1, paese: 'US', esito: EsitoCorrispondenza.scartato),
    ];

    test('solo UE nasconde anche il paese ignoto e conta le nascoste', () {
      final r = _componi(annunci, filtri: const FiltriOfferte(soloUe: true));
      expect(_id(r.offerte), ['it']);
      expect(r.daVerificare, isEmpty);
      expect(r.nascoste, 3);
      expect(r.scartati, hasLength(1));
    });

    test('solo spedizione nota', () {
      final r = _componi(
        annunci,
        filtri: const FiltriOfferte(soloSpedizioneNota: true),
      );
      expect(_id(r.offerte), ['usa', 'ignoto']);
      expect(r.nascoste, 1);
    });

    test('nuovo/usato ricalcola la migliore', () {
      final tutte = [
        _a('nuovo', 5, sped: 0, stato: StatoArticolo.nuovo),
        _a('usato', 9, sped: 0, stato: StatoArticolo.usato),
        _a('ignoto', 1, sped: 0),
      ];
      expect(_componi(tutte).migliore!.annuncio.id, 'ignoto');
      final r = _componi(
        tutte,
        filtri: const FiltriOfferte(stato: StatoArticolo.usato),
      );
      expect(r.migliore!.annuncio.id, 'usato');
      expect(r.nascoste, 2);
    });
  });

  group('spedizioneMinima', () {
    test('ignora il ritiro in negozio', () {
      expect(
        spedizioneMinima([
          (nome: 'Ritiro in negozio', costo: 0),
          (nome: 'Corriere', costo: 7),
          (nome: 'Posta', costo: 4),
        ]),
        4,
      );
    });

    test('con il solo ritiro è ignota', () {
      for (final nome in ['Ritiro in negozio', 'Store Pickup', 'Pick-up']) {
        expect(spedizioneMinima([(nome: nome, costo: 0)]), isNull);
      }
      expect(spedizioneMinima([]), isNull);
    });

    test('un punto di ritiro a pagamento è una consegna', () {
      expect(
        spedizioneMinima([(nome: 'Locker e Punti di Ritiro', costo: 4.5)]),
        4.5,
      );
    });

    test('una consegna gratuita resta gratuita', () {
      expect(spedizioneMinima([(nome: 'Standard', costo: 0)]), 0);
    });
  });
}
