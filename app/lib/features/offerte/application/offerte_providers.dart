import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/exchange_rate_client.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/offerte/shopify_catalog_client.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/tassi_cambio.dart';
import 'package:url_launcher/url_launcher.dart';

/// Le fonti interrogate, nell'ordine in cui si mostrano.
final fontiOfferteProvider = Provider<List<FonteOfferteClient>>(
  (ref) => [ShopifyCatalogClient()],
);

final tassiCambioClientProvider = Provider<TassiCambioClient>(
  (ref) => FrankfurterExchangeRateClient(),
);

/// Apre un annuncio nell'app del sito, se installata, altrimenti nel
/// browser. `false` se non ci riesce.
final apriSitoProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (link) async {
    try {
      return await launchUrl(link, mode: LaunchMode.externalApplication);
    } on Object {
      return false;
    }
  },
);

/// Ciò che una fonte ha risposto, prima di ordine e filtri. I tassi servono
/// solo se c'è una valuta diversa dall'euro.
typedef RispostaFonte = ({List<AnnuncioValutato> annunci, TassiCambio? tassi});

typedef RichiestaFonte = ({FumettoCercato cercato, FonteOfferte fonte});

/// Una richiesta per fonte, così ciascuna compare appena risponde (§37.6).
/// Vive finché la schermata è aperta: gli annunci restano solo in memoria.
final AutoDisposeFutureProviderFamily<RispostaFonte, RichiestaFonte>
rispostaFonteProvider = FutureProvider.autoDispose
    .family<RispostaFonte, RichiestaFonte>((ref, richiesta) async {
      final client = ref
          .watch(fontiOfferteProvider)
          .firstWhere((c) => c.fonte == richiesta.fonte);
      final cambio = ref.watch(tassiCambioClientProvider);

      final annunci = await client.cerca(richiesta.cercato);
      final servonoTassi = annunci.any(
        (a) => a.valuta != 'EUR' || (a.valutaSpedizione ?? 'EUR') != 'EUR',
      );
      return (
        annunci: [
          for (final a in annunci)
            AnnuncioValutato(
              a,
              valutaCorrispondenza(richiesta.cercato, a.titolo),
            ),
        ],
        tassi: servonoTassi ? await cambio.tassiVersoEur() : null,
      );
    });
