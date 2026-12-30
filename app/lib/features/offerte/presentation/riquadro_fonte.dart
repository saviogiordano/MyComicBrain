import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/dettagli_annuncio.dart';
import 'package:mycomicbrain/features/offerte/presentation/formato_prezzo.dart';
import 'package:mycomicbrain/features/offerte/presentation/stato_fonti.dart';

/// Il riquadro di una fonte (§37.5): chiuso mostra solo la migliore, il
/// resto a richiesta.
class RiquadroFonte extends ConsumerStatefulWidget {
  const RiquadroFonte({
    required this.fonte,
    required this.cercato,
    required this.filtri,
    required this.senzaRete,
    required this.onApri,
    super.key,
  });

  final FonteOfferte fonte;
  final bool senzaRete;
  final FumettoCercato cercato;
  final FiltriOfferte filtri;
  final ValueChanged<Annuncio> onApri;

  @override
  ConsumerState<RiquadroFonte> createState() => _RiquadroFonteState();
}

class _RiquadroFonteState extends ConsumerState<RiquadroFonte> {
  bool _aperto = false;
  bool _scartatiAperti = false;

  @override
  Widget build(BuildContext context) {
    final provider = rispostaFonteProvider((
      cercato: widget.cercato,
      fonte: widget.fonte,
    ));
    final risposta = ref.watch(provider);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.fonte.nome,
            style: AppTypography.titleMedium.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ...risposta.when(
            // Anche "Aggiorna" e "Riprova" mostrano il caricamento: un
            // prezzo vecchio non deve sembrare appena riletto.
            skipLoadingOnRefresh: false,
            loading: () => [_Caricamento(fonte: widget.fonte)],
            error: (errore, _) => [
              _Guasto(
                fonte: widget.fonte,
                chiusa: avvisoChiusa(errore),
                quota: avvisoQuota(
                  widget.fonte,
                  errore,
                  ref.read(orologioOfferteProvider)(),
                ),
                senzaRete: widget.senzaRete,
                onRiprova: () => ref.invalidate(provider),
              ),
            ],
            data: (dati) => _contenuto(
              RisultatiFonte.componi(
                fonte: widget.fonte,
                annunci: dati.annunci,
                tassi: dati.tassi,
                filtri: widget.filtri,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _contenuto(RisultatiFonte risultati) {
    final migliore = risultati.migliore;
    final altre = [
      for (final o in risultati.offerte)
        if (!identical(o, migliore)) o,
    ];
    final dubbie = risultati.daVerificare;
    final nAltre = altre.length + dubbie.length;
    final senzaPaese = [
      ...risultati.offerte,
      ...dubbie,
    ].any((o) => o.inUe == null);

    return [
      if (senzaPaese) ...[
        const AvvisoOfferta(
          'Paese del venditore non indicato: possibili dazi e IVA',
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
      if (risultati.offerte.isEmpty) _vuoto(risultati),
      if (migliore == null && risultati.offerte.isNotEmpty)
        Text(
          'Nessuna ha un totale certo in euro: non indico la migliore.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      if (migliore != null)
        _Migliore(
          offerta: migliore,
          onApri: () => _apri(migliore),
          salvata: _salvata(migliore),
          onSalva: () => _cambiaPreferita(migliore),
        ),
      if (nAltre > 0) ...[
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _aperto = !_aperto),
            child: Text(
              _aperto
                  ? 'Chiudi'
                  : _vediAltre(
                      altre: altre.length,
                      dubbie: dubbie.length,
                      conMigliore: migliore != null,
                    ),
            ),
          ),
        ),
        if (_aperto) ...[
          for (final o in altre) _riga(o),
          if (dubbie.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Da verificare',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            for (final o in dubbie) _riga(o),
          ],
        ],
      ],
      // Senza altre Offerte gli scartati si vedono subito.
      if (risultati.scartati.isNotEmpty && (_aperto || nAltre == 0))
        ..._scartati(risultati.scartati),
    ];
  }

  Widget _riga(Offerta offerta) => _RigaOfferta(
    offerta: offerta,
    onApri: () => _apri(offerta),
    salvata: _salvata(offerta),
    onSalva: () => _cambiaPreferita(offerta),
  );

  void _apri(Offerta offerta) => widget.onApri(offerta.annuncio);

  bool _salvata(Offerta offerta) =>
      ref
          .watch(annunciSalvatiProvider)
          .valueOrNull
          ?.contains(offerta.annuncio.chiave) ??
      false;

  void _cambiaPreferita(Offerta offerta) {
    final preferite = ref.read(offertePreferiteRepositoryProvider);
    final salvate = ref.read(annunciSalvatiProvider).valueOrNull;
    // Finché non si sa se è già salvata, un tocco potrebbe fare il contrario.
    if (salvate == null) return;
    unawaited(
      salvate.contains(offerta.annuncio.chiave)
          ? preferite.elimina(offerta.annuncio.chiave)
          : preferite.salva(widget.cercato, offerta.valutato),
    );
  }

  String _vediAltre({
    required int altre,
    required int dubbie,
    required bool conMigliore,
  }) {
    if (altre == 0) return 'Vedi $dubbie da verificare';
    final inizio = conMigliore
        ? 'Vedi altre $altre'
        : altre == 1
        ? 'Vedi 1 Offerta'
        : 'Vedi $altre Offerte';
    return dubbie == 0 ? inizio : '$inizio, $dubbie da verificare';
  }

  Widget _vuoto(RisultatiFonte risultati) {
    final nascoste = risultati.nascoste;
    final String testo;
    if (nascoste > 0) {
      final conteggio = nascoste == 1 ? '1 Offerta' : '$nascoste Offerte';
      final perche =
          widget.filtri.soloUe && widget.fonte == FonteOfferte.shopify
          ? ': Shopify non indica il paese del venditore'
          : '';
      testo = 'I filtri nascondono $conteggio$perche.';
    } else if (risultati.scartati.isEmpty && risultati.daVerificare.isEmpty) {
      // "Nessuna Offerta trovata" lo dice la pagina, se vale per tutte.
      testo = 'Nessuna Offerta su ${widget.fonte.nome}.';
    } else {
      testo = 'Nessuna Offerta corrisponde a ${widget.cercato.testoEbay}.';
    }
    return Text(
      testo,
      style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary),
    );
  }

  List<Widget> _scartati(List<AnnuncioValutato> scartati) {
    final n = scartati.length;
    final quali = n == 1 ? '1 annuncio scartato' : '$n annunci scartati';
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _scartatiAperti = !_scartatiAperti),
          child: Text('${_scartatiAperti ? 'Nascondi' : 'Mostra'} $quali'),
        ),
      ),
      if (_scartatiAperti)
        for (final s in scartati)
          _RigaScartato(
            valutato: s,
            onApri: () => widget.onApri(s.annuncio),
          ),
    ];
  }
}

class _Caricamento extends StatelessWidget {
  const _Caricamento({required this.fonte});

  final FonteOfferte fonte;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Cerco su ${fonte.nome}…',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _Guasto extends StatelessWidget {
  const _Guasto({
    required this.fonte,
    required this.chiusa,
    required this.quota,
    required this.senzaRete,
    required this.onRiprova,
  });

  final FonteOfferte fonte;

  /// L'avviso di fonte chiusa, `null` se il guasto è un altro.
  final String? chiusa;

  /// L'avviso di quota esaurita, `null` se il guasto è un altro.
  final String? quota;
  final bool senzaRete;
  final VoidCallback onRiprova;

  @override
  Widget build(BuildContext context) {
    if (chiusa case final chiusa?) return AvvisoOfferta(chiusa);
    if (quota case final quota?) {
      return AvvisoOfferta('Limite giornaliero raggiunto: $quota');
    }
    if (senzaRete) return const AvvisoOfferta('Connessione assente.');
    return Row(
      children: [
        Expanded(
          child: AvvisoOfferta(
            '${fonte.nome} non ha risposto: potrebbero esserci altre Offerte.',
          ),
        ),
        TextButton(onPressed: onRiprova, child: const Text('Riprova')),
      ],
    );
  }
}

/// La migliore della fonte, con i pulsanti scritti per esteso.
class _Migliore extends StatelessWidget {
  const _Migliore({
    required this.offerta,
    required this.onApri,
    required this.salvata,
    required this.onSalva,
  });

  final Offerta offerta;
  final VoidCallback onApri;
  final bool salvata;
  final VoidCallback onSalva;

  @override
  Widget build(BuildContext context) {
    final annuncio = offerta.annuncio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ImmagineAnnuncio(url: annuncio.immagine, larghezza: 84),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'La migliore',
                    style: AppTypography.labelMedium.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                  Text(
                    importoPrincipale(offerta),
                    style: AppTypography.titleLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SpedizioneOfferta(offerta: offerta),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    annuncio.titolo,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  VenditoreAnnuncio(annuncio: annuncio),
                  EtichetteOfferta(offerta: offerta),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          onPressed: onApri,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text('Apri su ${annuncio.fonte.nome}'),
        ),
        const SizedBox(height: AppSpacing.xs),
        OutlinedButton.icon(
          onPressed: onSalva,
          icon: Icon(
            salvata ? Icons.favorite : Icons.favorite_border,
            size: 18,
            color: salvata ? AppColors.accent : null,
          ),
          label: Text(salvata ? 'Salvata' : 'Salva'),
        ),
      ],
    );
  }
}

class _RigaOfferta extends StatelessWidget {
  const _RigaOfferta({
    required this.offerta,
    required this.onApri,
    required this.salvata,
    required this.onSalva,
  });

  final Offerta offerta;
  final VoidCallback onApri;
  final bool salvata;
  final VoidCallback onSalva;

  @override
  Widget build(BuildContext context) {
    final annuncio = offerta.annuncio;
    return InkWell(
      onTap: onApri,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ImmagineAnnuncio(url: annuncio.immagine, larghezza: 44),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    importoPrincipale(offerta),
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SpedizioneOfferta(offerta: offerta),
                  Text(
                    annuncio.titolo,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  VenditoreAnnuncio(annuncio: annuncio),
                  EtichetteOfferta(offerta: offerta),
                ],
              ),
            ),
            IconButton(
              onPressed: onSalva,
              tooltip: salvata ? 'Togli dalle preferite' : 'Salva',
              icon: Icon(
                salvata ? Icons.favorite : Icons.favorite_border,
                color: salvata ? AppColors.accent : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RigaScartato extends StatelessWidget {
  const _RigaScartato({required this.valutato, required this.onApri});

  final AnnuncioValutato valutato;
  final VoidCallback onApri;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onApri,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              valutato.annuncio.titolo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            Text(
              [
                for (final m in valutato.corrispondenza.motivi) m.testo,
              ].join(' · '),
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
