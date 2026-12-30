import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/offerte/offerte_preferite_repository.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/testo_annuncio.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/application/preferite_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/condizioni_offerte_sheet.dart';
import 'package:mycomicbrain/features/offerte/presentation/dettagli_annuncio.dart';
import 'package:mycomicbrain/features/offerte/presentation/formato_prezzo.dart';
import 'package:mycomicbrain/features/offerte/presentation/stato_fonti.dart';

/// L'elenco delle Offerte preferite (§37.7): un blocco per Serie, dentro un
/// riquadro per fonte. Ogni riga chiede il proprio ricontrollo quando
/// compare, quindi l'elenco costruisce solo quelle visibili.
class OffertePreferitePage extends ConsumerStatefulWidget {
  const OffertePreferitePage({super.key});

  @override
  ConsumerState<OffertePreferitePage> createState() =>
      _OffertePreferitePageState();
}

class _OffertePreferitePageState extends ConsumerState<OffertePreferitePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(ricontrolloPreferiteProvider.notifier).scordaIgnoti();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final elenco = ref.watch(elencoPreferiteProvider).valueOrNull;
    // Finché non si sa, non si annuncia un'assenza di rete.
    final senzaRete = ref.watch(telefonoSenzaReteProvider).valueOrNull ?? false;
    final accettate = ref.watch(condizioniOfferteProvider) != null;
    final rileggibili = !senzaRete && accettate;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offerte preferite'),
        actions: [
          if (rileggibili && (elenco?.isNotEmpty ?? false))
            TextButton(
              onPressed: ref
                  .read(ricontrolloPreferiteProvider.notifier)
                  .aggiorna,
              child: const Text('Aggiorna'),
            ),
        ],
      ),
      body: SafeArea(
        child: switch (elenco) {
          null => const Center(child: CircularProgressIndicator()),
          [] => const _Vuoto(),
          _ => _Elenco(
            preferite: elenco,
            senzaRete: senzaRete,
            accettate: accettate,
          ),
        },
      ),
    );
  }
}

class _Elenco extends ConsumerWidget {
  const _Elenco({
    required this.preferite,
    required this.senzaRete,
    required this.accettate,
  });

  final List<PreferitaInElenco> preferite;
  final bool senzaRete;
  final bool accettate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rileggibili = !senzaRete && accettate;
    final adesso = ref.read(orologioOfferteProvider)();
    final guaste = !rileggibili
        ? const <FonteOfferte, DateTime?>{}
        : ref
              .watch(
                ricontrolloPreferiteProvider.select(
                  (esiti) => _Guaste({
                    for (final MapEntry(:key, :value) in esiti.entries)
                      if (value case EsitoIgnoto(guasto: true, :final errore))
                        key.fonte: quotaEsauritaFino(errore, adesso),
                  }),
                ),
              )
              .valori;

    final voci = <Widget Function()>[
      if (senzaRete)
        () => const _Riquadro(
          titolo: 'Connessione assente',
          testo: 'Prezzi e disponibilità si vedono quando torna la rete.',
        )
      else if (!accettate)
        () => _Riquadro(
          testo:
              'Per vedere prezzi e disponibilità serve accettare le '
              'condizioni.',
          azione: 'Rivedi le condizioni',
          onAzione: () =>
              unawaited(mostraCondizioniOfferte(context, perCercare: true)),
        ),
      for (final MapEntry(key: fonte, value: riprende) in guaste.entries)
        () => riprende != null
            ? _Riquadro(
                testo:
                    '${fonte.nome} torna disponibile '
                    '${quandoRiprende(riprende, adesso)}. Gli annunci si '
                    'aprono lo stesso.',
              )
            : _Riquadro(
                testo:
                    '${fonte.nome} non ha risposto. Gli annunci si aprono lo '
                    'stesso.',
                azione: 'Riprova',
                onAzione: ref
                    .read(ricontrolloPreferiteProvider.notifier)
                    .scordaIgnoti,
              ),
      if (rileggibili &&
          preferite.any(
            (p) =>
                p.dati.fonte == FonteOfferte.shopify &&
                p.dati.scadutaIl == null,
          ))
        () => const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.xs),
          child: AvvisoOfferta(
            'Shopify non indica il paese del venditore: possibili dazi e IVA',
          ),
        ),
      for (final (i, p) in preferite.indexed) ...[
        if (i == 0 || !_stessoTitolo(p, preferite[i - 1]))
          () => _Titolo(p.titolo),
        () {
          final prima = i == 0 || !_stessaFonte(p, preferite[i - 1]);
          final ultima =
              i == preferite.length - 1 || !_stessaFonte(p, preferite[i + 1]);
          return _PezzoRiquadro(
            key: ValueKey(p.dati.id),
            fonte: prima ? p.dati.fonte : null,
            ultimo: ultima,
            child: _Riga(preferita: p, rileggibile: rileggibili),
          );
        },
      ],
      if (rileggibili)
        () => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Text(
            'Prezzi letti ora dai siti, spedizione inclusa quando è nota.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textMuted,
            ),
          ),
        ),
    ];

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: voci.length,
      itemBuilder: (context, i) => voci[i](),
    );
  }

  static bool _stessoTitolo(PreferitaInElenco a, PreferitaInElenco b) =>
      normalizzaTesto(a.titolo) == normalizzaTesto(b.titolo);

  static bool _stessaFonte(PreferitaInElenco a, PreferitaInElenco b) =>
      _stessoTitolo(a, b) && a.dati.fonte == b.dati.fonte;
}

/// Le fonti che non hanno risposto, con l'ora in cui tornano se la quota è
/// esaurita. Confrontate per contenuto, per `select`.
@immutable
class _Guaste {
  const _Guaste(this.valori);

  final Map<FonteOfferte, DateTime?> valori;

  @override
  bool operator ==(Object other) =>
      other is _Guaste && mapEquals(other.valori, valori);

  @override
  int get hashCode => Object.hashAllUnordered(valori.keys);
}

class _Titolo extends StatelessWidget {
  const _Titolo(this.testo);

  final String testo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Semantics(
      header: true,
      child: Text(
        testo,
        style: AppTypography.titleMedium.copyWith(
          color: AppColors.textPrimary,
        ),
      ),
    ),
  );
}

class _Riquadro extends StatelessWidget {
  const _Riquadro({
    required this.testo,
    this.titolo,
    this.azione,
    this.onAzione,
  });

  final String? titolo;
  final String testo;
  final String? azione;
  final VoidCallback? onAzione;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (titolo case final titolo?)
              Text(
                titolo,
                style: AppTypography.labelLarge.copyWith(
                  color: AppColors.amber,
                ),
              ),
            Text(
              testo,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (azione case final azione?)
              TextButton(onPressed: onAzione, child: Text(azione)),
          ],
        ),
      ),
    );
  }
}

/// Una riga con il suo pezzo del riquadro della fonte: disegnato a pezzi, il
/// riquadro non obbliga a costruire tutte le sue righe insieme.
class _PezzoRiquadro extends StatelessWidget {
  const _PezzoRiquadro({
    required this.fonte,
    required this.ultimo,
    required this.child,
    super.key,
  });

  /// Solo sul primo pezzo.
  final FonteOfferte? fonte;
  final bool ultimo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const raggio = Radius.circular(AppRadii.lg);
    return Container(
      margin: EdgeInsets.only(top: fonte == null ? 0 : AppSpacing.xs),
      padding: const EdgeInsets.only(left: AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.overlayCardHover,
        borderRadius: BorderRadius.vertical(
          top: fonte == null ? Radius.zero : raggio,
          bottom: ultimo ? raggio : Radius.zero,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fonte case final fonte?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                fonte.nome,
                style: AppTypography.labelMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// Come appare una preferita, dall'esito in memoria e da quello conservato.
enum _Stato { inCorso, disponibile, esaurita, scaduta, ignota }

class _Riga extends ConsumerWidget {
  const _Riga({required this.preferita, required this.rileggibile});

  final PreferitaInElenco preferita;
  final bool rileggibile;

  OffertaPreferitaData get _dati => preferita.dati;
  ChiaveAnnuncio get _chiave => (fonte: _dati.fonte, id: _dati.annuncioId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(ricontrolloPreferiteProvider.notifier);
    final letto = ref.watch(
      ricontrolloPreferiteProvider.select((esiti) => esiti[_chiave]),
    );
    final esito = rileggibile && notifier.valido(letto) ? letto : null;
    if (rileggibile && esito == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) notifier.richiedi(_dati);
      });
    }

    final inCollezione = ref.watch(
      preferiteInCollezioneProvider.select((ids) => ids.contains(_dati.id)),
    );

    final stato = switch (esito) {
      EsitoAttivo(disponibile: true) => _Stato.disponibile,
      EsitoAttivo() => _Stato.esaurita,
      EsitoFinito() => _Stato.scaduta,
      // Non verificabile, o non ancora verificata: vale l'ultimo esito noto.
      _ when _dati.scadutaIl != null => _Stato.scaduta,
      EsitoIgnoto() => _Stato.ignota,
      null => rileggibile ? _Stato.inCorso : _Stato.ignota,
    };
    final offerta = esito is EsitoAttivo ? esito.offerta : null;
    final vistaFinita = _dati.scadutaIl ?? esito?.quando;
    final piccolo = AppTypography.bodySmall.copyWith(
      color: AppColors.textMuted,
    );

    final contenuto = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ImmagineAnnuncio(url: offerta?.annuncio.immagine, larghezza: 44),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  text: _dati.numeroCercato == null
                      ? 'Senza numero'
                      : 'N. ${_dati.numeroCercato}',
                  style: AppTypography.labelLarge.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  children: [
                    if (_dati.linguaCercata case final lingua?)
                      TextSpan(text: '  ${lingua.etichetta}', style: piccolo),
                  ],
                ),
              ),
              if (inCollezione)
                Text(
                  'Ora in collezione',
                  style: AppTypography.labelMedium.copyWith(
                    color: AppColors.accent,
                  ),
                ),
              switch (stato) {
                _Stato.inCorso => Text('Ricontrollo…', style: piccolo),
                _Stato.ignota => Text('—', style: piccolo),
                _Stato.scaduta => Text(
                  'Scaduta: annuncio finito, visto il ${_data(vistaFinita!)}',
                  style: piccolo,
                ),
                _Stato.disponibile || _Stato.esaurita => _Annuncio(
                  esito: esito! as EsitoAttivo,
                ),
              },
              // Con l'annuncio riletto il motivo è già fra le etichette.
              if (offerta == null)
                for (final nome in _dati.motiviDaVerificare ?? const <String>[])
                  if (MotivoCorrispondenza.values.asNameMap()[nome]
                      case final motivo?)
                    AvvisoOfferta(motivo.testo),
              Text('Salvata il ${_data(_dati.createdAt)}', style: piccolo),
            ],
          ),
        ),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Opacity(
            opacity: stato == _Stato.scaduta ? 0.55 : 1,
            child: InkWell(
              onTap: stato == _Stato.scaduta
                  ? null
                  : () => unawaited(_apri(context, ref, offerta?.annuncio)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: contenuto,
              ),
            ),
          ),
        ),
        _Menu(
          fonte: _dati.fonte,
          onApri: stato == _Stato.scaduta
              ? null
              : () => unawaited(_apri(context, ref, offerta?.annuncio)),
          onElimina: ref.watch(puoModificarePreferiteProvider)
              ? () => unawaited(_elimina(context, ref))
              : null,
        ),
      ],
    );
  }

  Future<void> _apri(
    BuildContext context,
    WidgetRef ref,
    Annuncio? riletto,
  ) async {
    final messaggi = ScaffoldMessenger.of(context);
    final link = riletto?.link ?? Uri.tryParse(_dati.link);
    if (link != null && await ref.read(apriSitoProvider)(link)) return;
    messaggi.showSnackBar(
      SnackBar(content: Text('Non riesco ad aprire ${_dati.fonte.nome}.')),
    );
  }

  Future<void> _elimina(BuildContext context, WidgetRef ref) async {
    final messaggi = ScaffoldMessenger.of(context);
    final repository = ref.read(offertePreferiteRepositoryProvider);
    await repository.elimina(_chiave);
    messaggi
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Tolta dalle Offerte preferite'),
          duration: const Duration(seconds: 5),
          persist: false,
          action: SnackBarAction(
            label: 'Annulla',
            onPressed: () => unawaited(repository.ripristina(_dati)),
          ),
        ),
      );
  }
}

class _Annuncio extends StatelessWidget {
  const _Annuncio({required this.esito});

  final EsitoAttivo esito;

  @override
  Widget build(BuildContext context) {
    final offerta = esito.offerta;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!esito.disponibile)
          Text(
            'Esaurita',
            style: AppTypography.labelMedium.copyWith(color: AppColors.amber),
          ),
        Text(
          importoPrincipale(offerta),
          style: AppTypography.titleMedium.copyWith(
            color: esito.disponibile
                ? AppColors.textPrimary
                : AppColors.textDisabled,
          ),
        ),
        SpedizioneOfferta(offerta: offerta),
        Text(
          offerta.annuncio.titolo,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        VenditoreAnnuncio(annuncio: offerta.annuncio),
        EtichetteOfferta(offerta: offerta),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.fonte,
    required this.onApri,
    required this.onElimina,
  });

  final FonteOfferte fonte;

  /// `null` per una Scaduta.
  final VoidCallback? onApri;

  /// `null` per un Visualizzatore.
  final VoidCallback? onElimina;

  @override
  Widget build(BuildContext context) {
    if (onApri == null && onElimina == null) return const SizedBox(width: 48);
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Altre azioni',
      icon: Icon(Icons.more_horiz, color: AppColors.textSecondary),
      onSelected: (azione) => azione(),
      itemBuilder: (context) => [
        if (onApri case final apri?)
          PopupMenuItem(value: apri, child: Text('Apri su ${fonte.nome}')),
        if (onElimina case final elimina?)
          PopupMenuItem(
            value: elimina,
            child: const Text('Elimina dalle preferite'),
          ),
      ],
    );
  }
}

class _Vuoto extends StatelessWidget {
  const _Vuoto();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Icon(
              Icons.favorite_border,
              size: 40,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Nessuna Offerta preferita',
              style: AppTypography.titleMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tocca il cuore su un annuncio per ritrovarlo qui, con prezzo e '
              'disponibilità aggiornati.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // L'elenco si apre solo da lì.
            FilledButton(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/ricerca'),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Text('Cerca Offerte'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _mesi = [
  'gen', 'feb', 'mar', 'apr', 'mag', 'giu', //
  'lug', 'ago', 'set', 'ott', 'nov', 'dic',
];

/// "28 dic", con l'anno se non è quello in corso.
String _data(DateTime data) {
  final locale = data.toLocal();
  final anno = locale.year == DateTime.now().year ? '' : ' ${locale.year}';
  return '${locale.day} ${_mesi[locale.month - 1]}$anno';
}
