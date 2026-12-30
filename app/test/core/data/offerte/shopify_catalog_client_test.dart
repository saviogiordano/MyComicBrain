import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/offerte/shopify_catalog_client.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

const _cercato = FumettoCercato(
  titolo: 'Tex',
  numero: '700',
  lingua: LinguaFumetto.italiano,
);

/// Un prodotto nella forma osservata sul servizio, con dati inventati.
Map<String, Object?> _prodotto({
  Object? prezzo = const {'amount': 520, 'currency': 'EUR'},
  String url = 'https://negozio.example/p/1?variant=2&_gsid=abc&utm_source=s',
  List<Object?> opzioni = const [],
  List<String>? condizione = const ['new'],
}) => {
  'id': 'gid://shopify/p/1',
  'title': 'Tex 700',
  'media': [
    {'type': 'image', 'url': 'https://cdn.example/1.jpg'},
  ],
  'variants': [
    {
      'url': url,
      'price': prezzo,
      'seller': {'name': 'Negozio'},
      'condition': ?condizione,
      'fulfillment': {
        'methods': [
          {'type': 'shipping', 'options': opzioni},
        ],
      },
    },
  ],
};

Map<String, Object?> _consegna(String nome, int costo, [String v = 'EUR']) => {
  'title': nome,
  'total': {'amount': costo, 'currency': v},
};

String _risposta(List<Object?> prodotti) => jsonEncode({
  'jsonrpc': '2.0',
  'id': 1,
  'result': {
    'structuredContent': {'products': prodotti},
  },
});

ShopifyCatalogClient _client(String corpo, {int stato = 200}) =>
    ShopifyCatalogClient(
      httpClient: MockClient(
        (_) async => http.Response.bytes(utf8.encode(corpo), stato),
      ),
    );

Future<Annuncio> _uno(Map<String, Object?> prodotto) async =>
    (await _client(_risposta([prodotto])).cerca(_cercato)).single;

void main() {
  test('429: riporta i secondi chiesti, nel corpo o nell’intestazione', () {
    Matcher attesa(Duration? d) => throwsA(
      isA<FonteOfferteException>().having((e) => e.attesa, 'attesa', d),
    );
    const corpo = '{"error":{"data":{"retry_after": 1}}}';
    expect(
      _client(corpo, stato: 429).cerca(_cercato),
      attesa(const Duration(seconds: 1)),
    );
    expect(
      ShopifyCatalogClient(
        httpClient: MockClient(
          (_) async => http.Response('', 429, headers: {'retry-after': '2'}),
        ),
      ).cerca(_cercato),
      attesa(const Duration(seconds: 2)),
    );
    expect(_client(corpo, stato: 503).cerca(_cercato), attesa(null));
  });

  test('chiede consegna in Italia, euro e il testo per Shopify', () async {
    late http.Request richiesta;
    await ShopifyCatalogClient(
      httpClient: MockClient((r) async {
        richiesta = r;
        return http.Response(_risposta([]), 200);
      }),
    ).cerca(_cercato);
    // Il testo cercato viaggia nel corpo, mai nell'indirizzo (§37.8).
    expect(richiesta.url.query, isEmpty);
    final corpo = jsonDecode(richiesta.body) as Map<String, dynamic>;
    final parametri = corpo['params'] as Map<String, dynamic>;
    expect(parametri['name'], 'search_catalog');
    final catalogo =
        (parametri['arguments'] as Map<String, dynamic>)['catalog']
            as Map<String, dynamic>;
    expect(catalogo['query'], 'Tex 700 fumetto italiano');
    expect(catalogo['filters'], {
      'ships_to': {'country': 'IT'},
    });
  });

  test('legge i campi e lascia intatto il link', () async {
    final a = await _uno(
      _prodotto(opzioni: [_consegna('Corriere', 700), _consegna('Posta', 450)]),
    );
    expect(a.id, 'gid://shopify/p/1');
    expect(
      a.link.toString(),
      'https://negozio.example/p/1?variant=2&_gsid=abc&utm_source=s',
    );
    expect((a.prezzo, a.valuta), (5.2, 'EUR'));
    expect((a.spedizione, a.valutaSpedizione), (4.5, 'EUR'));
    expect((a.venditore, a.paese), ('Negozio', null));
    expect((a.condizione, a.statoArticolo), ('Nuovo', StatoArticolo.nuovo));
    expect(a.immagine.toString(), 'https://cdn.example/1.jpg');
  });

  test('ritiro in negozio gratuito: spedizione ignota', () async {
    final a = await _uno(
      _prodotto(opzioni: [_consegna('Ritiro in negozio', 0)]),
    );
    expect(a.spedizione, isNull);
  });

  test('senza opzioni o senza condizione restano ignoti', () async {
    final a = await _uno(_prodotto(condizione: null));
    expect((a.spedizione, a.condizione, a.statoArticolo), (null, null, null));
  });

  test('le valute senza centesimi non si dividono', () async {
    final a = await _uno(
      _prodotto(prezzo: {'amount': 1500, 'currency': 'JPY'}),
    );
    expect(a.prezzo, 1500);
  });

  test('un prodotto malformato non fa perdere gli altri', () async {
    final annunci = await _client(
      _risposta([
        {'id': 'x'},
        _prodotto(prezzo: null),
        _prodotto(url: 'javascript:alert(1)'),
        _prodotto(),
      ]),
    ).cerca(_cercato);
    expect(annunci, hasLength(1));
  });

  test('accetta anche la risposta come testo', () async {
    final corpo = jsonEncode({
      'result': {
        'content': [
          {
            'type': 'text',
            'text': jsonEncode({
              'products': [_prodotto()],
            }),
          },
        ],
      },
    });
    expect(await _client(corpo).cerca(_cercato), hasLength(1));
  });

  group('errori', () {
    void fallisce(String nome, ShopifyCatalogClient client) => test(nome, () {
      expect(
        client.cerca(_cercato),
        throwsA(
          isA<FonteOfferteException>().having(
            (e) => '$e',
            'senza testo cercato',
            isNot(contains('Tex')),
          ),
        ),
      );
    });
    fallisce('HTTP 429', _client('{}', stato: 429));
    fallisce('non è JSON', _client('<html>'));
    fallisce('errore dello strumento', _client('{"result":{"isError":true}}'));
    fallisce('errore JSON-RPC', _client('{"error":{"code":-1}}'));
    fallisce(
      'rete assente',
      ShopifyCatalogClient(
        httpClient: MockClient((_) async => throw http.ClientException('Tex')),
      ),
    );
  });

  group('rileggi', () {
    String risposta({
      List<Object?> prodotti = const [],
      List<Object?> messaggi = const [],
    }) => jsonEncode({
      'result': {
        'structuredContent': {'products': prodotti, 'messages': messaggi},
      },
    });
    Map<String, Object?> conDisponibilita(bool disponibile) {
      final p = _prodotto();
      final variante = (p['variants']! as List).first as Map<String, Object?>;
      return {
        ...p,
        'variants': [
          {
            ...variante,
            'availability': {'available': disponibile},
            'inputs': [
              {'id': 'chiesto', 'match': 'featured'},
            ],
          },
        ],
      };
    }

    test('chiede anche gli esauriti, a gruppi di 10', () async {
      final chieste = <Map<String, dynamic>>[];
      await ShopifyCatalogClient(
        httpClient: MockClient((r) async {
          final corpo = jsonDecode(r.body) as Map<String, dynamic>;
          final parametri = corpo['params'] as Map<String, dynamic>;
          expect(parametri['name'], 'lookup_catalog');
          chieste.add(
            (parametri['arguments'] as Map)['catalog'] as Map<String, dynamic>,
          );
          return http.Response(risposta(), 200);
        }),
      ).rileggi([for (var i = 0; i < 23; i++) '$i']);
      expect(chieste.map((c) => (c['ids'] as List).length), [10, 10, 3]);
      expect(chieste.first['filters'], {'available': false});
    });

    test('disponibile, esaurito, finito e senza risposta', () async {
      Future<Map<String, AnnuncioRiletto>> leggi(bool disponibile) => _client(
        risposta(
          prodotti: [conDisponibilita(disponibile)],
          messaggi: [
            {'type': 'info', 'code': 'not_found', 'content': 'sparito'},
          ],
        ),
      ).rileggi(['chiesto', 'sparito', 'taciuto']);

      final riletti = await leggi(true);
      expect((riletti['chiesto']! as AnnuncioTrovato).disponibile, isTrue);
      expect(riletti['sparito'], isA<AnnuncioFinito>());
      expect(riletti, isNot(contains('taciuto')));
      expect(
        ((await leggi(false))['chiesto']! as AnnuncioTrovato).disponibile,
        isFalse,
      );
    });

    test('un guasto non è un annuncio finito', () {
      expect(
        _client('', stato: 503).rileggi(['1']),
        throwsA(isA<FonteOfferteException>()),
      );
    });
  });
}
