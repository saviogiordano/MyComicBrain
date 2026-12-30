import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/motore_sincronizzazione.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/in_collezione.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';

final AutoDisposeStreamProvider<ConteggioPreferite> conteggioPreferiteProvider =
    StreamProvider.autoDispose<ConteggioPreferite>(
      (ref) => ref.watch(offertePreferiteRepositoryProvider).watchConteggio(),
    );

final AutoDisposeStreamProvider<List<PreferitaInElenco>>
elencoPreferiteProvider = StreamProvider.autoDispose<List<PreferitaInElenco>>(
  (ref) => ref.watch(offertePreferiteRepositoryProvider).watchElenco(),
);

final AutoDisposeStreamProvider<List<EdizionePosseduta>> _posseduteProvider =
    StreamProvider.autoDispose<List<EdizionePosseduta>>(
      (ref) => ref.watch(offertePreferiteRepositoryProvider).watchPossedute(),
    );

/// Gli id delle preferite il cui fumetto è entrato in collezione dopo il
/// salvataggio (§37.7). Solo dati nostri: vale anche senza rete.
final AutoDisposeProvider<Set<String>> preferiteInCollezioneProvider =
    Provider.autoDispose<Set<String>>((ref) {
      final preferite = ref.watch(elencoPreferiteProvider).valueOrNull;
      final possedute = ref.watch(_posseduteProvider).valueOrNull;
      if (preferite == null || possedute == null) return const {};
      return {
        for (final p in preferite)
          if (oraInCollezione(p.dati, possedute)) p.dati.id,
      };
    });

/// Se il telefono è senza rete. Diverso da `senzaReteProvider`, che riguarda
/// la Sincronizzazione ed è sempre falso in Modalità locale.
final AutoDisposeStreamProvider<bool> telefonoSenzaReteProvider =
    StreamProvider.autoDispose<bool>((ref) async* {
      final rete = ReteConnectivity();
      yield !await rete.disponibile();
      yield* rete.cambiamenti.map((online) => !online);
    });

/// Se l'utente può eliminare le preferite e registrarne una Scaduta (§17.2).
/// L'app non conosce ancora i ruoli: finché non ci sono Collezioni condivise
/// tutti sono Proprietari. Il server rifiuta comunque un Visualizzatore.
final puoModificarePreferiteProvider = Provider<bool>((ref) => true);

/// L'esito dell'ultimo ricontrollo di una preferita. Vive solo in memoria:
/// contiene i dati dell'annuncio (ADR-0010).
@immutable
sealed class EsitoRicontrollo {
  const EsitoRicontrollo(this.quando);

  /// Per quanto vale (§37.7).
  static const validita = Duration(minutes: 10);

  final DateTime quando;
}

class EsitoAttivo extends EsitoRicontrollo {
  const EsitoAttivo(super.quando, this.offerta, {required this.disponibile});

  final Offerta offerta;
  final bool disponibile;
}

class EsitoFinito extends EsitoRicontrollo {
  const EsitoFinito(super.quando);
}

/// Non dice nulla dell'annuncio. [guasto] se la fonte non ha risposto,
/// altrimenti è solo questo annuncio a non essere verificabile.
class EsitoIgnoto extends EsitoRicontrollo {
  const EsitoIgnoto(super.quando, {required this.guasto, this.errore});

  final bool guasto;
  final Object? errore;
}

/// Il ricontrollo delle preferite (§37.7). Le righe lo chiedono quando
/// compaiono; quelle comparse insieme partono in una sola richiesta.
class RicontrolloPreferiteNotifier
    extends Notifier<Map<ChiaveAnnuncio, EsitoRicontrollo>> {
  static const attesa = Duration(milliseconds: 150);

  final _inAttesa = <ChiaveAnnuncio, OffertaPreferitaData>{};
  final _inCorso = <ChiaveAnnuncio>{};
  Timer? _timer;

  /// Cambia quando gli esiti si buttano: una risposta partita prima non vale.
  int _giro = 0;

  @override
  Map<ChiaveAnnuncio, EsitoRicontrollo> build() {
    // Un altro Profilo ha altre preferite.
    ref.watch(offertePreferiteRepositoryProvider);
    // Revocate le condizioni, i dati riletti spariscono.
    ref.watch(condizioniOfferteProvider);
    _svuota();
    ref.onDispose(_svuota);
    return const {};
  }

  void _svuota() {
    _timer?.cancel();
    _timer = null;
    _inAttesa.clear();
    _inCorso.clear();
    _giro++;
  }

  bool valido(EsitoRicontrollo? esito) =>
      esito != null &&
      ref.read(orologioOfferteProvider)().difference(esito.quando) <
          EsitoRicontrollo.validita;

  void richiedi(OffertaPreferitaData preferita) {
    final chiave = (fonte: preferita.fonte, id: preferita.annuncioId);
    if (ref.read(condizioniOfferteProvider) == null ||
        definitiva(preferita) ||
        _inCorso.contains(chiave) ||
        valido(state[chiave])) {
      return;
    }
    _inAttesa[chiave] = preferita;
    _timer ??= Timer(attesa, _parti);
  }

  /// Su eBay un annuncio finito non torna più.
  static bool definitiva(OffertaPreferitaData preferita) =>
      preferita.fonte == FonteOfferte.ebay && preferita.scadutaIl != null;

  /// "Aggiorna": le righe visibili si ricontrollano da sole.
  void aggiorna() {
    _svuota();
    state = const {};
  }

  /// "Riprova", e ogni riapertura dell'elenco.
  void scordaIgnoti() {
    if (!state.values.any((e) => e is EsitoIgnoto)) return;
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (value is! EsitoIgnoto) key: value,
    };
  }

  void _parti() {
    _timer = null;
    final perFonte = <FonteOfferte, List<OffertaPreferitaData>>{};
    for (final p in _inAttesa.values) {
      (perFonte[p.fonte] ??= []).add(p);
    }
    _inCorso.addAll(_inAttesa.keys);
    _inAttesa.clear();
    for (final MapEntry(:key, :value) in perFonte.entries) {
      unawaited(_ricontrolla(key, value));
    }
  }

  Future<void> _ricontrolla(
    FonteOfferte fonte,
    List<OffertaPreferitaData> preferite,
  ) async {
    final giro = _giro;
    final client = ref
        .read(fontiOfferteProvider)
        .where((c) => c.fonte == fonte)
        .firstOrNull;
    final cambio = ref.read(tassiCambioClientProvider);
    final adesso = ref.read(orologioOfferteProvider);

    final esiti = <ChiaveAnnuncio, EsitoRicontrollo>{};
    try {
      final riletti =
          await client?.rileggi([for (final p in preferite) p.annuncioId]) ??
          const {};
      final servonoTassi = riletti.values.any(
        (r) =>
            r is AnnuncioTrovato &&
            (r.annuncio.valuta != 'EUR' ||
                (r.annuncio.valutaSpedizione ?? 'EUR') != 'EUR'),
      );
      final tassi = servonoTassi ? await cambio.tassiVersoEur() : null;
      for (final p in preferite) {
        esiti[(
          fonte: p.fonte,
          id: p.annuncioId,
        )] = switch (riletti[p.annuncioId]) {
          AnnuncioTrovato(:final annuncio, :final disponibile) => EsitoAttivo(
            adesso(),
            Offerta(AnnuncioValutato(annuncio, _corrispondenza(p)), tassi),
            disponibile: disponibile,
          ),
          AnnuncioFinito() => EsitoFinito(adesso()),
          null => EsitoIgnoto(adesso(), guasto: false),
        };
      }
    } on Object catch (e) {
      debugPrint('[Offerte preferite] ${fonte.name}: ${e.runtimeType}');
      for (final p in preferite) {
        esiti[(fonte: p.fonte, id: p.annuncioId)] = EsitoIgnoto(
          adesso(),
          guasto: true,
          errore: e,
        );
      }
    }
    if (giro != _giro) return;
    _inCorso.removeAll(esiti.keys);
    state = {...state, ...esiti};
    await _registra(preferite, esiti);
  }

  /// Il dubbio è quello visto al salvataggio: il titolo può cambiare, il
  /// motivo per cui l'utente l'ha salvata no.
  static Corrispondenza _corrispondenza(OffertaPreferitaData p) {
    final motivi = [
      for (final nome in p.motiviDaVerificare ?? const <String>[])
        ?MotivoCorrispondenza.values.asNameMap()[nome],
    ];
    return Corrispondenza(
      esito: motivi.isEmpty
          ? EsitoCorrispondenza.corrispondente
          : EsitoCorrispondenza.daVerificare,
      motivi: motivi,
    );
  }

  Future<void> _registra(
    List<OffertaPreferitaData> preferite,
    Map<ChiaveAnnuncio, EsitoRicontrollo> esiti,
  ) async {
    if (!ref.read(puoModificarePreferiteProvider)) return;
    final repository = ref.read(offertePreferiteRepositoryProvider);
    for (final p in preferite) {
      final chiave = (fonte: p.fonte, id: p.annuncioId);
      switch (esiti[chiave]) {
        case EsitoFinito(:final quando) when p.scadutaIl == null:
          await repository.impostaScaduta(chiave, quando);
        case EsitoAttivo() when p.scadutaIl != null:
          await repository.impostaScaduta(chiave, null);
        case _:
      }
    }
  }
}

final ricontrolloPreferiteProvider =
    NotifierProvider<
      RicontrolloPreferiteNotifier,
      Map<ChiaveAnnuncio, EsitoRicontrollo>
    >(RicontrolloPreferiteNotifier.new);
