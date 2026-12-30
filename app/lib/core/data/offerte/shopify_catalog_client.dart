import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/spedizione.dart';

final Uri _endpoint = Uri.parse('https://catalog.shopify.com/api/ucp/mcp');

/// Il profilo con cui l'app si presenta. È quello di esempio della
/// documentazione: prima del rilascio va sostituito con il nostro (§37.10).
const _profilo =
    'https://shopify.dev/ucp/agent-profiles/examples/2026-08-25/'
    'valid-with-capabilities.json';

/// Il massimo che Shopify concede a chi non è registrato: un valore più alto
/// viene ridotto a questo.
const _massimoRisultati = 10;

/// Quanti id accetta `lookup_catalog` in una chiamata da chi non è
/// registrato: con uno in più risponde un errore. Registrati sono 50.
const _massimoRiletti = 10;

const _contesto = {
  'address_country': 'IT',
  'language': 'it',
  'currency': 'EUR',
};

/// Shopify Global Catalog (§37.1), chiamato direttamente dall'app perché non
/// richiede chiavi (ADR-0009).
class ShopifyCatalogClient implements FonteOfferteClient {
  ShopifyCatalogClient({http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  @override
  FonteOfferte get fonte => FonteOfferte.shopify;

  @override
  Future<List<Annuncio>> cerca(FumettoCercato cercato) async {
    final risultato = await _chiama('search_catalog', {
      'query': cercato.testoShopify,
      'context': _contesto,
      'filters': {
        'ships_to': {'country': 'IT'},
      },
      'pagination': {'limit': _massimoRisultati},
    });
    final prodotti = risultato['products'];
    if (prodotti is! List) throw _errore('risposta senza prodotti');
    return [for (final prodotto in prodotti) ?_annuncio(prodotto)];
  }

  @override
  Future<Map<String, AnnuncioRiletto>> rileggi(List<String> ids) async {
    final gruppi = await Future.wait([
      for (var i = 0; i < ids.length; i += _massimoRiletti)
        _rileggi(ids.skip(i).take(_massimoRiletti).toList()),
    ]);
    return {for (final gruppo in gruppi) ...gruppo};
  }

  Future<Map<String, AnnuncioRiletto>> _rileggi(List<String> ids) async {
    final risultato = await _chiama('lookup_catalog', {
      'ids': ids,
      'context': _contesto,
      // Senza, un annuncio esaurito risulterebbe finito.
      'filters': {'available': false},
    });
    final prodotti = risultato['products'];
    if (prodotti is! List) throw _errore('risposta senza prodotti');
    final riletti = <String, AnnuncioRiletto>{};
    for (final prodotto in prodotti) {
      final annuncio = _annuncio(prodotto);
      if (annuncio == null) continue;
      final variante =
          ((prodotto as Map)['variants'] as List).first as Map<String, dynamic>;
      final trovato = AnnuncioTrovato(
        annuncio,
        disponibile: switch (variante['availability']) {
          {'available': false} => false,
          _ => true,
        },
      );
      riletti[annuncio.id] = trovato;
      // Shopify può rispondere con un altro id: qui dice quale era chiesto.
      for (final chiesto in (variante['inputs'] as List<dynamic>?) ?? []) {
        if (chiesto case {'id': final String id}) riletti[id] = trovato;
      }
    }
    for (final messaggio in (risultato['messages'] as List<dynamic>?) ?? []) {
      if (messaggio case {'code': 'not_found', 'content': final String id}) {
        riletti[id] ??= const AnnuncioFinito();
      }
    }
    return riletti;
  }

  Future<Map<String, dynamic>> _chiama(
    String strumento,
    Map<String, Object?> catalogo,
  ) async {
    final http.Response risposta;
    try {
      risposta = await _httpClient
          .post(
            _endpoint,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json, text/event-stream',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': 'tools/call',
              'params': {
                'name': strumento,
                'arguments': {
                  'meta': {
                    'ucp-agent': {'profile': _profilo},
                  },
                  'catalog': catalogo,
                },
              },
            }),
          )
          .timeout(timeoutFonteOfferte);
    } on Object catch (e) {
      throw _errore('chiamata non riuscita (${e.runtimeType})');
    }
    if (risposta.statusCode != 200) {
      throw FonteOfferteException(
        fonte,
        'HTTP ${risposta.statusCode}',
        attesa: _attesa(risposta),
      );
    }
    try {
      final corpo =
          jsonDecode(utf8.decode(risposta.bodyBytes)) as Map<String, dynamic>;
      final risultato = corpo['result'] as Map<String, dynamic>;
      if (risultato['isError'] == true) throw _errore('errore dello strumento');
      final strutturato = risultato['structuredContent'];
      if (strutturato is Map<String, dynamic>) return strutturato;
      final contenuto = risultato['content'] as List<dynamic>;
      final primo = contenuto.first as Map<String, dynamic>;
      return jsonDecode(primo['text'] as String) as Map<String, dynamic>;
    } on FonteOfferteException {
      rethrow;
    } on Object {
      throw _errore('risposta in un formato inatteso');
    }
  }

  /// Oltre circa una richiesta al secondo Shopify risponde 429 e dice quanti
  /// secondi aspettare.
  Duration? _attesa(http.Response risposta) {
    if (risposta.statusCode != 429) return null;
    final secondi = int.tryParse(
      risposta.headers['retry-after'] ??
          RegExp(r'"retry_after"\s*:\s*(\d+)').firstMatch(risposta.body)?[1] ??
          '',
    );
    return secondi == null ? null : Duration(seconds: secondi);
  }

  /// `null` se mancano i dati per mostrarlo: un prodotto malformato non deve
  /// far perdere gli altri.
  Annuncio? _annuncio(Object? json) {
    try {
      final prodotto = json! as Map<String, dynamic>;
      final variante =
          (prodotto['variants'] as List<dynamic>).first as Map<String, dynamic>;
      final prezzo = variante['price'] as Map<String, dynamic>;
      final link = Uri.parse(variante['url'] as String);
      if (link.scheme != 'https') return null;

      final valuta = prezzo['currency'] as String;
      final consegne = _consegne(variante);
      // Valute miste fra le opzioni: si confrontano solo quelle uguali.
      final valutaSpedizione = consegne.firstOrNull?.valuta;
      final stato = (variante['condition'] as List<dynamic>?)?.firstOrNull;

      return Annuncio(
        fonte: fonte,
        id: prodotto['id'] as String,
        link: link,
        titolo: prodotto['title'] as String,
        prezzo: _importo(prezzo),
        valuta: valuta,
        spedizione: spedizioneMinima([
          for (final c in consegne)
            if (c.valuta == valutaSpedizione) (nome: c.nome, costo: c.costo),
        ]),
        valutaSpedizione: valutaSpedizione,
        immagine: _immagine(prodotto),
        venditore:
            (variante['seller'] as Map<String, dynamic>?)?['name'] as String?,
        condizione: switch (stato) {
          null => null,
          'new' => 'Nuovo',
          _ => 'Usato',
        },
        statoArticolo: switch (stato) {
          null => null,
          'new' => StatoArticolo.nuovo,
          _ => StatoArticolo.usato,
        },
      );
    } on Object {
      return null;
    }
  }

  List<({String nome, double costo, String valuta})> _consegne(
    Map<String, dynamic> variante,
  ) {
    final evasione = variante['fulfillment'] as Map<String, dynamic>?;
    return [
      for (final metodo in (evasione?['methods'] as List<dynamic>?) ?? [])
        if (metodo case {'type': 'shipping', 'options': final List<dynamic> o})
          for (final opzione in o)
            if (opzione case {
              'total': final Map<String, dynamic> totale,
            } when totale['amount'] is num && totale['currency'] is String)
              (
                nome: opzione['title'] as String? ?? '',
                costo: _importo(totale),
                valuta: totale['currency'] as String,
              ),
    ];
  }

  Uri? _immagine(Map<String, dynamic> prodotto) {
    for (final media in (prodotto['media'] as List<dynamic>?) ?? []) {
      if (media case {'type': 'image', 'url': final String url}) {
        final uri = Uri.tryParse(url);
        if (uri != null && uri.scheme == 'https') return uri;
      }
    }
    return null;
  }

  /// Gli importi sono nell'unità minima della valuta: centesimi, tranne per
  /// le valute che non ne hanno.
  double _importo(Map<String, dynamic> denaro) {
    final importo = (denaro['amount'] as num).toDouble();
    return _senzaCentesimi.contains(denaro['currency'])
        ? importo
        : importo / 100;
  }

  FonteOfferteException _errore(String messaggio) =>
      FonteOfferteException(fonte, messaggio);
}

const _senzaCentesimi = {'JPY', 'KRW', 'ISK', 'CLP', 'VND', 'XAF', 'XOF'};
