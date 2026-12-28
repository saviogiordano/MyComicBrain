import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/domain/edizione_dettaglio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

EdizioneDettaglio _edizione({
  String? serie,
  int? numero,
  String? etichetta,
  String? lingua,
  String? stampa,
  String? ean,
}) => EdizioneDettaglio(
  edizioneId: 'e1',
  operaId: 'o1',
  titolo: 'Titolo Opera',
  serieId: serie == null ? null : 's1',
  serieName: serie,
  issueNumber: numero,
  issueNumberLabel: etichetta,
  language: lingua,
  printingType: stampa,
  ean: ean,
);

void main() {
  group('daEdizione', () {
    test('con Serie: Serie + numero, lingua dell’Edizione', () {
      final f = FumettoCercato.daEdizione(
        _edizione(serie: 'Tex', numero: 700, etichetta: '#700', lingua: 'ITA'),
      );
      expect(f.testoEbay, 'Tex 700');
      expect(f.testoShopify, 'Tex 700 fumetto italiano');
      expect(f.lingua, LinguaFumetto.italiano);
      expect((f.edizioneId, f.serieId), ('e1', 's1'));
    });

    test('senza Serie: titolo, con il numero se c’è', () {
      expect(FumettoCercato.daEdizione(_edizione()).testoEbay, 'Titolo Opera');
      expect(
        FumettoCercato.daEdizione(_edizione(numero: 3)).testoEbay,
        'Titolo Opera 3',
      );
    });

    test('l’etichetta del numero si scompone', () {
      final variant = FumettoCercato.daEdizione(
        _edizione(serie: 'Hulk', etichetta: '42 Variant'),
      );
      expect(variant.testoEbay, 'Hulk 42');
      expect(variant.tipoStampa, TipoStampa.variant);

      expect(
        FumettoCercato.daEdizione(
          _edizione(serie: 'Hulk', etichetta: 'Annual 1'),
        ).testoEbay,
        'Hulk Annual 1',
      );
      expect(
        FumettoCercato.daEdizione(
          _edizione(serie: 'Hulk', numero: 699, etichetta: '699.1'),
        ).numero,
        '699.1',
      );
    });

    test('tipo di stampa dal testo libero', () {
      TipoStampa tipo(String? s) =>
          FumettoCercato.daEdizione(_edizione(stampa: s)).tipoStampa;
      expect(tipo(null), TipoStampa.originale);
      expect(tipo('Direct Edition'), TipoStampa.originale);
      expect(tipo('prima ristampa italiana'), TipoStampa.ristampa);
      expect(tipo('variant cover'), TipoStampa.variant);
    });

    test('ISBN solo senza numero e solo 978/979', () {
      String? isbn(String ean, {int? numero}) =>
          FumettoCercato.daEdizione(_edizione(ean: ean, numero: numero)).isbn;
      expect(isbn('978-88-0000-000-2'), '9788800000002');
      expect(isbn('9788800000002', numero: 1), isNull);
      expect(isbn('9771122334455'), isNull);
    });
  });

  test('daNumeroMancante usa la lingua più frequente della Serie', () {
    final f = FumettoCercato.daNumeroMancante(
      serieId: 's1',
      nomeSerie: 'Hulk',
      numero: 4,
      lingueEdizioni: const ['italiano', 'English', null, 'inglese'],
    );
    expect(f.lingua, LinguaFumetto.inglese);
    expect(f.testoEbay, 'Hulk 4');
    expect(f.testoShopify, 'Hulk 4 comic');
  });

  test('aMano: numero e lingua facoltativi', () {
    final f = FumettoCercato.aMano(titolo: ' Watchmen ', numero: ' ');
    expect(f.testoEbay, 'Watchmen');
    expect(f.testoShopify, 'Watchmen fumetto');
    expect(f.lingua, isNull);
    expect(FumettoCercato.aMano(titolo: 'Tex', numero: '#7').numero, '7');
  });

  group('modificato', () {
    final partenza = FumettoCercato.daEdizione(
      _edizione(serie: 'Hulk', etichetta: '42 Variant', lingua: 'inglese'),
    );

    test('cambiare solo la lingua conserva l’Edizione di partenza', () {
      final f = partenza.modificato(titolo: 'Hulk', numero: '42');
      expect(f.lingua, isNull);
      expect(f.tipoStampa, TipoStampa.variant);
      expect(f.edizioneId, 'e1');
    });

    test('cambiare il fumetto la dimentica', () {
      final f = partenza.modificato(titolo: 'Hulk', numero: '43');
      expect(f.tipoStampa, TipoStampa.originale);
      expect((f.edizioneId, f.serieId), (null, null));
    });
  });
}
