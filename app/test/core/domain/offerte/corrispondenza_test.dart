import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

// Titoli inventati: gli annunci reali non si conservano nel repository.

const EsitoCorrispondenza _ok = EsitoCorrispondenza.corrispondente;
const EsitoCorrispondenza _dubbio = EsitoCorrispondenza.daVerificare;
const EsitoCorrispondenza _no = EsitoCorrispondenza.scartato;

FumettoCercato _f(
  String titolo, [
  String? numero,
  LinguaFumetto? lingua,
  TipoStampa tipo = TipoStampa.originale,
]) => FumettoCercato(
  titolo: titolo,
  numero: numero,
  lingua: lingua,
  tipoStampa: tipo,
);

void _verifica(
  FumettoCercato cercato,
  Map<String, (EsitoCorrispondenza, MotivoCorrispondenza?)> casi,
) {
  casi.forEach((titolo, atteso) {
    test('${cercato.testoEbay} ← "$titolo"', () {
      final c = valutaCorrispondenza(cercato, titolo);
      expect(c.esito, atteso.$1, reason: '${c.motivi}');
      if (atteso.$2 == null) {
        expect(c.motivi, isEmpty);
      } else {
        expect(c.motivi, contains(atteso.$2));
      }
    });
  });
}

void main() {
  group('Titolo', () {
    _verifica(_f('Dragon Ball', '5'), {
      'Dragon Ball 5 Star Comics': (_ok, null),
      'Dragon Ball Super 5': (_dubbio, MotivoCorrispondenza.serieAffine),
      'Dragon Ball Z 5': (_dubbio, MotivoCorrispondenza.serieAffine),
      'Dragon Quest 5': (_no, MotivoCorrispondenza.titoloDiverso),
    });
    _verifica(_f('Tex', '10'), {
      'Tex Willer 10': (_dubbio, MotivoCorrispondenza.serieAffine),
      'TEX n. 10 - Il tranello, Bonelli': (_ok, null),
      'Tex10': (_ok, null),
      'Scarpe Gore-Tex 10': (_dubbio, MotivoCorrispondenza.serieAffine),
    });
    _verifica(_f('The Amazing Spider-Man', '300'), {
      'Amazing Spiderman #300 Marvel Comics': (_ok, null),
      'Spider-Man #300': (_no, MotivoCorrispondenza.titoloDiverso),
    });
    _verifica(_f('Spider-Man', '1'), {
      'Ultimate Spider-Man 1': (_dubbio, MotivoCorrispondenza.serieAffine),
    });
    _verifica(_f("L'Uomo Ragno", '12'), {
      'Uomo Ragno n.12 Corno': (_ok, null),
      'L’UOMO RAGNO N° 12': (_ok, null),
    });
    _verifica(_f('100 Bullets', '7'), {
      '100 Bullets 7': (_ok, null),
      '100 Bullets 8': (_no, MotivoCorrispondenza.numeroDiverso),
    });
  });

  group('Numero', () {
    _verifica(_f('Tex', '700'), {
      for (final forma in [
        '700', 'n.700', 'n. 700', 'N°700', 'N° 700', '#700', 'nr 700', //
        'nr. 700', 'numero 700', 'n 700',
      ])
        'Tex $forma Bonelli': (_ok, null),
      'Tex 701': (_no, MotivoCorrispondenza.numeroDiverso),
      'Tex originale Bonelli': (_no, MotivoCorrispondenza.numeroAssente),
      'Tex L.700': (_no, MotivoCorrispondenza.numeroAssente),
      'Tex n. 12 L. 700': (_no, MotivoCorrispondenza.numeroDiverso),
      'Tex n. 700 € 4,90': (_ok, null),
      'Tex 700 marzo 2019': (_ok, null),
      'Tex 700 96 pagine 16x21 cm': (_ok, null),
      'Tex 700 1a edizione': (_ok, null),
      'Tex 700 1^ edizione': (_ok, null),
      'Tex libretto n. 700': (_ok, null),
      'Tex n. 700 + n. 701': (_dubbio, MotivoCorrispondenza.piuNumeri),
    });
    _verifica(_f('Dragon Ball', '50'), {
      'Dragon Ball 3 SCONTO 50%': (_no, MotivoCorrispondenza.numeroDiverso),
    });
    _verifica(_f('Diabolik', '9'), {
      'Diabolik Anno IX n. 10': (_no, MotivoCorrispondenza.numeroDiverso),
      'Diabolik Anno 9 n. 10': (_no, MotivoCorrispondenza.numeroDiverso),
    });
    _verifica(_f('Diabolik', '10'), {'Diabolik Anno IX n. 10': (_ok, null)});
    _verifica(_f('The Amazing Spider-Man', '1'), {
      'Amazing Spider-Man Vol. 1 #300': (
        _no,
        MotivoCorrispondenza.numeroDiverso,
      ),
    });
    _verifica(_f('Naruto', '20'), {
      'Naruto vol. 20': (_ok, null),
      'Naruto n. 020': (_ok, null),
    });
    _verifica(_f('The Amazing Spider-Man', '699'), {
      'Amazing Spider-Man 699.1': (_no, MotivoCorrispondenza.numeroDiverso),
    });
    _verifica(_f('The Amazing Spider-Man', '699.1'), {
      'Amazing Spider-Man #699.1': (_ok, null),
      'Amazing Spider-Man #699': (_no, MotivoCorrispondenza.numeroDiverso),
    });
    _verifica(_f('Zagor', '400'), {
      'Zenith 451 (Zagor 400)': (_dubbio, MotivoCorrispondenza.piuNumeri),
    });
    _verifica(_f('Topolino', '3000'), {
      'Topolino N°3000': (_ok, null),
      'Topolino n. 3.000': (_ok, null),
    });
    _verifica(_f('Topolino', '2000'), {
      'Topolino n. 2000': (_ok, null),
      'Topolino 2000': (_dubbio, MotivoCorrispondenza.forseAnno),
    });
    _verifica(_f('The Amazing Spider-Man', '9'), {
      'Amazing Spider-Man #300 CGC 9.8': (
        _no,
        MotivoCorrispondenza.numeroDiverso,
      ),
    });
  });

  group('Fumetto senza numero', () {
    _verifica(_f('Watchmen'), {
      'Watchmen edizione 2012': (_ok, null),
      'Watchmen vol. 2': (_dubbio, MotivoCorrispondenza.numeroInatteso),
      'V per Vendetta': (_no, MotivoCorrispondenza.titoloDiverso),
    });
  });

  group('Lingua', () {
    _verifica(_f('Naruto', '20', LinguaFumetto.italiano), {
      'Naruto 20 edizione italiana': (_ok, null),
      'Naruto 20 English': (_no, MotivoCorrispondenza.altraLingua),
      'Naruto 20 Türkçe': (_no, MotivoCorrispondenza.altraLingua),
      'Naruto - Tome 20': (_no, MotivoCorrispondenza.altraLingua),
      'Naruto 20 manga giapponese': (_ok, null),
    });
    _verifica(_f('Naruto', '20'), {'Naruto 20 English': (_ok, null)});

    test('lingua non dichiarata: corrispondente con nota', () {
      final it = _f('Naruto', '20', LinguaFumetto.italiano);
      expect(valutaCorrispondenza(it, 'Naruto 20').linguaNonDichiarata, isTrue);
      expect(
        valutaCorrispondenza(it, 'Naruto 20 ita').linguaNonDichiarata,
        isFalse,
      );
      expect(
        valutaCorrispondenza(
          _f('Naruto', '20'),
          'Naruto 20',
        ).linguaNonDichiarata,
        isFalse,
      );
    });
  });

  group('Tipo di stampa', () {
    _verifica(_f('Hulk', '181'), {
      'Hulk 181 facsimile': (_dubbio, MotivoCorrispondenza.ristampa),
      'Hulk 181 ristampa': (_dubbio, MotivoCorrispondenza.ristampa),
      'Hulk 181 replica': (_dubbio, MotivoCorrispondenza.ristampa),
      'Hulk 181 no ristampa': (_ok, null),
      'Hulk 181 variant cover': (_ok, null),
    });
    _verifica(_f('Hulk', '181', null, TipoStampa.ristampa), {
      'Hulk 181 ristampa': (_ok, null),
      'Hulk 181': (_dubbio, MotivoCorrispondenza.stampaDiversa),
      'Hulk 181 variant': (_dubbio, MotivoCorrispondenza.stampaDiversa),
    });
    _verifica(_f('Hulk', '181', null, TipoStampa.variant), {
      'Hulk 181 variant 1:25': (_ok, null),
      'Hulk 181': (_dubbio, MotivoCorrispondenza.stampaDiversa),
      'Hulk 181 facsimile': (_dubbio, MotivoCorrispondenza.ristampa),
    });

    test('una variant è etichettata', () {
      final f = _f('Hulk', '181');
      expect(valutaCorrispondenza(f, 'Hulk 181 variant').variant, isTrue);
      expect(valutaCorrispondenza(f, 'Hulk 181').variant, isFalse);
    });
  });

  group('Lotti e "scegli il numero"', () {
    _verifica(_f('Tex', '710'), {
      'Tex 700/749 scegli il numero': (_dubbio, MotivoCorrispondenza.lotto),
      'Tex da 700 a 749': (_dubbio, MotivoCorrispondenza.lotto),
      'Lotto Tex 709 710 711': (_dubbio, MotivoCorrispondenza.lotto),
      'Tex 709, 710, 711': (_dubbio, MotivoCorrispondenza.piuNumeri),
      'Tex 1-100 lotto': (_no, MotivoCorrispondenza.numeroDiverso),
      'Tex scegli il numero': (_no, MotivoCorrispondenza.numeroAssente),
    });
    _verifica(_f('Watchmen'), {
      'Watchmen 1-12 serie completa': (_dubbio, MotivoCorrispondenza.lotto),
    });
  });

  group('Articolo', () {
    _verifica(_f('One Piece', '1'), {
      'One Piece 1 carte da gioco': (_no, MotivoCorrispondenza.altroArticolo),
      'One Piece puzzle 1': (_no, MotivoCorrispondenza.altroArticolo),
      'Poster One Piece 1': (_no, MotivoCorrispondenza.altroArticolo),
      'One Piece 1 buste protettive': (_no, MotivoCorrispondenza.altroArticolo),
      'One Piece 1 solo copertina': (_no, MotivoCorrispondenza.altroArticolo),
      'One Piece 1 con poster': (_ok, null),
      'One Piece 1 in busta': (_ok, null),
      'One Piece 1 cofanetto': (_dubbio, MotivoCorrispondenza.cofanetto),
      'One Piece 1 incompleto': (_dubbio, MotivoCorrispondenza.incompleto),
      'One Piece 1 senza copertina': (_dubbio, MotivoCorrispondenza.incompleto),
    });
    _verifica(_f('Le Carte di Clow', '1'), {
      'Le Carte di Clow 1, carte': (_ok, null),
    });
  });

  test('uno scarto prevale sui dubbi e ne riporta solo i motivi', () {
    final c = valutaCorrispondenza(_f('Hulk', '181'), 'Hulk 180 ristampa');
    expect(c.esito, _no);
    expect(c.motivi, [MotivoCorrispondenza.numeroDiverso]);
  });
}
