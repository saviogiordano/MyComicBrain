import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mycomicbrain/core/data/offerte/ebay_client.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

const _cercato = FumettoCercato(titolo: 'Tex', numero: '700');

/// Un annuncio inventato, come lo restituisce la Edge Function.
Map<String, Object?> _json(
  String id, [
  Map<String, Object?> altro = const {},
]) => {
  'id': id,
  'link': 'https://www.ebay.it/itm/$id?hash=abc',
  'titolo': 'Tex 700',
  'prezzo': 6.5,
  'valuta': 'EUR',
  'spedizione': 2,
  'valuta_spedizione': 'EUR',
  'immagine': 'https://i.ebayimg.com/$id.jpg',
  'venditore': 'venditore',
  'paese': 'IT',
  'condizione': 'Usato',
  'nuovo': false,
  ...altro,
};

/// La Edge Function finta: riceve il corpo, dà stato e risposta.
class _Funzione {
  _Funzione(this.rispondi);

  final (int, Object?) Function(Map<String, dynamic>) rispondi;
  final richieste = <http.Request>[];

  late final client = EbayClient(
    httpClient: MockClient((r) async {
      richieste.add(r);
      final (stato, corpo) = rispondi(
        jsonDecode(r.body) as Map<String, dynamic>,
      );
      return http.Response.bytes(utf8.encode(jsonEncode(corpo)), stato);
    }),
  );
}

Matcher _guasto(String messaggio) => throwsA(
  isA<FonteOfferteException>()
      .having((e) => e.fonte, 'fonte', FonteOfferte.ebay)
      .having((e) => e.messaggio, 'messaggio', messaggio),
);

void main() {
  group('cerca', () {
    test('testo nel corpo, senza sessione', () async {
      final f = _Funzione((_) => (200, {'annunci': <Object>[]}));
      expect(await f.client.cerca(_cercato), isEmpty);
      final r = f.richieste.single;
      expect(r.url.path, '/functions/v1/offerte-ebay');
      expect(r.url.hasQuery, isFalse);
      expect(r.headers.keys, isNot(contains('authorization')));
      expect(jsonDecode(r.body), {'operazione': 'cerca', 'testo': 'Tex 700'});
    });

    test('legge i campi e salta gli annunci malformati', () async {
      final f = _Funzione(
        (_) => (
          200,
          {
            'annunci': [
              _json('1'),
              _json('2', {'link': 'http://insicuro.example'}),
              _json('3', {'prezzo': null}),
              _json('4', {'spedizione': null, 'nuovo': null}),
            ],
          },
        ),
      );
      final annunci = await f.client.cerca(_cercato);
      expect([for (final a in annunci) a.id], ['1', '4']);
      final a = annunci.first;
      expect(a.fonte, FonteOfferte.ebay);
      expect('${a.link}', 'https://www.ebay.it/itm/1?hash=abc');
      expect((a.prezzo, a.spedizione, a.valuta), (6.5, 2.0, 'EUR'));
      expect(
        (a.venditore, a.paese, a.condizione),
        ('venditore', 'IT', 'Usato'),
      );
      expect(a.statoArticolo, StatoArticolo.usato);
      expect(annunci.last.spedizione, isNull);
      expect(annunci.last.statoArticolo, isNull);
    });

    const conIsbn = FumettoCercato(titolo: 'Maus', isbn: '9788800000000');

    test('con ISBN cerca anche per codice, senza doppi', () async {
      final f = _Funzione(
        (c) => (
          200,
          {
            'annunci': c.containsKey('isbn')
                ? [_json('2'), _json('3')]
                : [_json('1'), _json('2')],
          },
        ),
      );
      final annunci = await f.client.cerca(conIsbn);
      expect([for (final a in annunci) a.id], ['1', '2', '3']);
      expect(
        [for (final r in f.richieste) jsonDecode(r.body)],
        unorderedEquals([
          {'operazione': 'cerca', 'testo': 'Maus'},
          {'operazione': 'cerca', 'isbn': '9788800000000'},
        ]),
      );
    });

    test('se fallisce solo il codice restano quelli per testo', () async {
      final f = _Funzione(
        (c) => c.containsKey('isbn')
            ? (502, {'errore': 'errore_ebay'})
            : (
                200,
                {
                  'annunci': [_json('1')],
                },
              ),
      );
      expect(await f.client.cerca(conIsbn), hasLength(1));
    });

    test('un guasto dice il codice, mai il testo cercato', () async {
      final casi = <(int, Object?), String>{
        (429, {'errore': 'quota_esaurita'}): 'HTTP 429, quota_esaurita',
        (404, 'x'): 'HTTP 404',
        (200, <String, Object>{}): 'risposta in un formato inatteso',
      };
      for (final MapEntry(:key, :value) in casi.entries) {
        await expectLater(
          _Funzione((_) => key).client.cerca(_cercato),
          _guasto(value),
        );
      }
      await expectLater(
        EbayClient(
          httpClient: MockClient((_) => throw http.ClientException('Tex 700')),
        ).cerca(_cercato),
        _guasto('chiamata non riuscita (ClientException)'),
      );
    });
  });

  test('quota esaurita e limite per IP dicono quando riprovare', () async {
    Future<FonteOfferteException> errore(Map<String, Object> corpo) async {
      try {
        await _Funzione((_) => (429, corpo)).client.cerca(_cercato);
      } on FonteOfferteException catch (e) {
        return e;
      }
      fail('doveva fallire');
    }

    final quota = await errore({
      'errore': 'quota_esaurita',
      'riprende_alle': '2026-12-31T08:00:00+00:00',
    });
    expect(quota.riprendeAlle, DateTime.utc(2026, 12, 31, 8));
    expect(quota.attesa, isNull);
    final limite = await errore({'errore': 'limite_ip', 'riprova_tra': 3});
    expect(limite.riprendeAlle, isNull);
    expect(limite.attesa, const Duration(seconds: 3));
  });

  test('solo "fonte chiusa" fa eliminare le preferite', () async {
    final chiusa = _Funzione((_) => (410, {'errore': 'fonte_chiusa'})).client;
    await expectLater(
      chiusa.cerca(_cercato),
      throwsA(isA<FonteChiusaException>()),
    );
    for (final (stato, corpo) in [
      (503, {'errore': 'ebay_spento'}),
      (410, null),
      (404, {'message': 'Function not found'}),
    ]) {
      final altro = _Funzione((_) => (stato, corpo)).client;
      for (final chiama in [
        () => altro.cerca(_cercato),
        () => altro.rileggi(['a']),
      ]) {
        await expectLater(
          chiama(),
          throwsA(
            allOf(
              isA<FonteOfferteException>(),
              isNot(isA<FonteChiusaException>()),
            ),
          ),
        );
      }
    }
  });

  group('rileggi', () {
    test('chiusa a metà: vale anche se qualcuno è già riletto', () async {
      final f = _Funzione(
        (c) => c['id'] == 'a'
            ? (200, {'stato': 'finito'})
            : (410, {'errore': 'fonte_chiusa'}),
      );
      await expectLater(
        f.client.rileggi(['a', 'b']),
        throwsA(isA<FonteChiusaException>()),
      );
    });

    test('disponibile, esaurito, finito, non verificabile', () async {
      final f = _Funzione(
        (c) => switch (c['id']) {
          'a' => (200, {'stato': 'disponibile', 'annuncio': _json('a')}),
          'b' => (200, {'stato': 'esaurito', 'annuncio': _json('b')}),
          'c' => (200, {'stato': 'finito'}),
          'd' => (200, {'stato': 'esaurito', 'annuncio': null}),
          _ => (502, {'errore': 'errore_ebay'}),
        },
      );
      final riletti = await f.client.rileggi(['a', 'b', 'c', 'd', 'e', 'f']);
      expect(riletti.keys, unorderedEquals(['a', 'b', 'c']));
      expect((riletti['a']! as AnnuncioTrovato).disponibile, isTrue);
      expect((riletti['b']! as AnnuncioTrovato).disponibile, isFalse);
      expect(riletti['c'], isA<AnnuncioFinito>());
      // Un annuncio che dà errore non ferma gli altri.
      expect(f.richieste, hasLength(6));
    });

    test('a quota finita smette di chiedere', () async {
      final f = _Funzione((_) => (429, {'errore': 'quota_esaurita'}));
      await expectLater(
        f.client.rileggi([for (var i = 0; i < 40; i++) '$i']),
        _guasto('HTTP 429, quota_esaurita'),
      );
      expect(f.richieste, hasLength(4));
    });

    test('se tutti falliscono è un guasto della fonte', () async {
      final f = _Funzione((_) => (502, {'errore': 'errore_ebay'}));
      await expectLater(
        f.client.rileggi(['a', 'b']),
        _guasto('HTTP 502, errore_ebay'),
      );
    });

    test('senza id non chiama', () async {
      final f = _Funzione((_) => (500, null));
      expect(await f.client.rileggi([]), isEmpty);
      expect(f.richieste, isEmpty);
    });
  });
}
