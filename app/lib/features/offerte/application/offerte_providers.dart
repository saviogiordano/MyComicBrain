import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/exchange_rate_client.dart';
import 'package:mycomicbrain/core/data/offerte/ebay_client.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/data/offerte/shopify_catalog_client.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/condizioni_offerte.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/tassi_cambio.dart';
import 'package:url_launcher/url_launcher.dart';

/// Le fonti interrogate, nell'ordine in cui si mostrano.
final fontiOfferteProvider = Provider<List<FonteOfferteClient>>(
  (ref) => [EbayClient(), ShopifyCatalogClient()],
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

/// L'accettazione valida delle condizioni su questo dispositivo (§37.8),
/// `null` se manca, è stata revocata o riguarda una versione superata.
class CondizioniOfferteNotifier extends Notifier<AccettazioneCondizioni?> {
  @override
  AccettazioneCondizioni? build() {
    final salvata = ref.watch(settingsRepositoryProvider).accettazioneOfferte;
    return salvata?.versione == versioneCondizioniOfferte ? salvata : null;
  }

  Future<void> accetta() => _imposta(
    AccettazioneCondizioni(
      versione: versioneCondizioniOfferte,
      data: DateTime.now(),
    ),
  );

  Future<void> revoca() => _imposta(null);

  Future<void> _imposta(AccettazioneCondizioni? accettazione) async {
    await ref
        .read(settingsRepositoryProvider)
        .impostaAccettazioneOfferte(accettazione);
    state = accettazione;
  }
}

final condizioniOfferteProvider =
    NotifierProvider<CondizioniOfferteNotifier, AccettazioneCondizioni?>(
      CondizioniOfferteNotifier.new,
    );

/// Una fonte è stata interrogata senza condizioni accettate: la UI non
/// dovrebbe arrivarci.
class CondizioniNonAccettateException implements Exception {
  const CondizioniNonAccettateException();
}

/// Gli annunci già fra le Offerte preferite: il cuore è pieno in qualunque
/// ricerca ricompaiano (§37.7).
final AutoDisposeStreamProvider<Set<ChiaveAnnuncio>> annunciSalvatiProvider =
    StreamProvider.autoDispose<Set<ChiaveAnnuncio>>(
      (ref) =>
          ref.watch(offertePreferiteRepositoryProvider).watchAnnunciSalvati(),
    );

/// Le preferite eliminate perché la loro fonte si è chiusa.
typedef FonteChiusa = ({FonteOfferte fonte, int eliminate});

/// Alla risposta "fonte chiusa" elimina le preferite di quella fonte (§37.8).
/// Lo stato è l'avviso ancora da mostrare: `null` se non c'è.
class FonteChiusaNotifier extends Notifier<FonteChiusa?> {
  @override
  FonteChiusa? build() => null;

  Future<void> elimina(FonteOfferte fonte) async {
    final eliminate = await ref
        .read(offertePreferiteRepositoryProvider)
        .eliminaFonte(fonte);
    if (eliminate > 0) state = (fonte: fonte, eliminate: eliminate);
  }

  /// L'avviso si mostra una volta sola, dalla prima schermata che lo prende.
  FonteChiusa? prendi() {
    final avviso = state;
    if (avviso != null) state = null;
    return avviso;
  }
}

final fonteChiusaProvider = NotifierProvider<FonteChiusaNotifier, FonteChiusa?>(
  FonteChiusaNotifier.new,
);

/// Ciò che una fonte ha risposto, prima di ordine e filtri. I tassi servono
/// solo se c'è una valuta diversa dall'euro.
typedef RispostaFonte = ({
  List<AnnuncioValutato> annunci,
  TassiCambio? tassi,
  DateTime quando,
});

/// Per quanto la stessa ricerca riusa i risultati (§37.6).
const validitaRisposta = Duration(minutes: 10);

/// Oltre, chi aspetta fa prima a riprovare da sé.
const _attesaMassima = Duration(seconds: 5);

final orologioOfferteProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Una sola ripetizione, e solo se la fonte chiede pochi secondi. Tutto entro
/// il tempo concesso a una fonte.
Future<List<Annuncio>> _cerca(
  FonteOfferteClient client,
  FumettoCercato cercato,
) {
  Future<List<Annuncio>> tenta() async {
    try {
      return await client.cerca(cercato);
    } on FonteOfferteException catch (e) {
      final attesa = e.attesa;
      if (attesa == null || attesa > _attesaMassima) rethrow;
      await Future<void>.delayed(attesa);
      return client.cerca(cercato);
    }
  }

  return tenta().timeout(
    timeoutFonteOfferte,
    onTimeout: () => throw FonteOfferteException(client.fonte, 'tempo scaduto'),
  );
}

typedef RichiestaFonte = ({FumettoCercato cercato, FonteOfferte fonte});

/// Una richiesta per fonte, così ciascuna compare appena risponde (§37.6).
/// Una risposta resta in memoria [validitaRisposta], poi vive finché la
/// schermata è aperta. Un errore non si conserva.
///
/// È l'unico punto da cui parte una ricerca, quindi è anche quello che la
/// ferma senza condizioni accettate, da qualunque ingresso si arrivi.
final AutoDisposeFutureProviderFamily<RispostaFonte, RichiestaFonte>
rispostaFonteProvider = FutureProvider.autoDispose
    .family<RispostaFonte, RichiestaFonte>((ref, richiesta) async {
      if (ref.watch(condizioniOfferteProvider) == null) {
        throw const CondizioniNonAccettateException();
      }
      final client = ref
          .watch(fontiOfferteProvider)
          .firstWhere((c) => c.fonte == richiesta.fonte);
      final cambio = ref.watch(tassiCambioClientProvider);
      final chiusa = ref.read(fonteChiusaProvider.notifier);

      final List<Annuncio> annunci;
      try {
        annunci = await _cerca(client, richiesta.cercato);
      } on FonteOfferteException catch (e) {
        debugPrint('[Offerte] $e');
        if (e is FonteChiusaException) await chiusa.elimina(e.fonte);
        rethrow;
      }
      final servonoTassi = annunci.any(
        (a) => a.valuta != 'EUR' || (a.valutaSpedizione ?? 'EUR') != 'EUR',
      );
      final tassi = servonoTassi ? await cambio.tassiVersoEur() : null;

      final conserva = ref.keepAlive();
      final scadenza = Timer(validitaRisposta, conserva.close);
      ref.onDispose(scadenza.cancel);
      return (
        annunci: [
          for (final a in annunci)
            AnnuncioValutato(
              a,
              valutaCorrispondenza(richiesta.cercato, a.titolo),
            ),
        ],
        tassi: tassi,
        quando: ref.read(orologioOfferteProvider)(),
      );
    });
