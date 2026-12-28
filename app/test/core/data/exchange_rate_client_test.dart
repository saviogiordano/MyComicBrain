import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mycomicbrain/core/data/exchange_rate_client.dart';

FrankfurterExchangeRateClient _client(
  Future<http.Response> Function(http.Request) risposta,
) => FrankfurterExchangeRateClient(httpClient: MockClient(risposta));

void main() {
  group('tassiVersoEur', () {
    test('converte ogni valuta restituita dal servizio', () async {
      late Uri chiamata;
      final tassi = await _client((r) async {
        chiamata = r.url;
        return http.Response(
          '{"base":"EUR","rates":{"USD":1.25,"JPY":160}}',
          200,
        );
      }).tassiVersoEur();
      expect(chiamata.queryParameters, {'base': 'EUR'});
      expect(tassi!.inEuro(10, 'USD'), 8);
      expect(tassi.inEuro(320, 'jpy'), 2);
      expect(tassi.inEuro(5, 'EUR'), 5);
      expect(tassi.inEuro(5, 'XXX'), isNull);
    });

    test('se il servizio non risponde non usa il ripiego', () async {
      expect(
        await _client((_) async => http.Response('', 503)).tassiVersoEur(),
        isNull,
      );
      expect(
        await _client(
          (_) async => throw http.ClientException('rete'),
        ).tassiVersoEur(),
        isNull,
      );
      expect(
        await _client(
          (_) async => http.Response('non json', 200),
        ).tassiVersoEur(),
        isNull,
      );
    });
  });

  test('tassoUsdEur ("Speso finora") mantiene il ripiego', () async {
    expect(
      await _client((_) async => http.Response('', 503)).tassoUsdEur(),
      tassoUsdEurDiRipiego,
    );
    expect(
      await _client(
        (_) async => http.Response('{"rates":{"EUR":0.9}}', 200),
      ).tassoUsdEur(),
      0.9,
    );
  });
}
